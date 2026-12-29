import AppKit
import Combine
import ServiceManagement

enum Routes {
    static func chat(_ text: String?, folder: Folder?) -> URL? {
        if let folder, !folder.exists { return nil }
        var parts = URLComponents(string:"codex://threads/new")!
        var items = [URLQueryItem]()
        if let folder { items.append(URLQueryItem(name:"path",value:folder.url.path)) }
        if let text { items.append(URLQueryItem(name:"prompt",value:text)) }
        if !items.isEmpty {
            parts.queryItems = items
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        }
        return parts.url
    }
}

final class Controller: ObservableObject {
    static let holdDelay = 0.65
    let deck = DeckDevice()
    let chart = ChartDispatcher()
    @Published private(set) var chartAccess = MacChart.authorized
    @Published private(set) var page: Page = .home
    @Published private(set) var profile: Profile
    private var pendingOpen: UUID?
    var editStore: String { profile == .grok ? "grokPrompts" : "prompts" }
    @Published private(set) var folder: Folder?
    @Published private(set) var pins = [Int:Folder]()
    @Published private(set) var connection = "Waiting for Stream Deck"
    @Published private(set) var connected = false
    @Published var message = ""
    @Published var edits = [String:Edit]()
    @Published var paused = false
    @Published var editMode = false
    @Published var editor: EditorSelection?
    @Published private(set) var pressCount = 0
    var showWindow: ()->Void = {}
    var refreshMenu: ()->Void = {}
    var diagnostics: (() -> Void)?
    // Tests provide isolated destinations so a tap or hold never changes the test user's clipboard or chat.
    var testDraft: ((URL) -> Void)?
    var testCopy: ((String) -> Void)?
    var launchChart: (URL) -> Bool = MacChart.open
    private let prefs: UserDefaults
    private var observers = [NSObjectProtocol]()
    private var down = [Int:UUID]()
    private var flash = [Int:UUID]()
    private var expiry = UUID()
    private var asleep = false
    private var suspended = false
    private var writingFailed = false
    private var generation = 0
    private let ws = NSWorkspace.shared
    init(prefs: UserDefaults = .standard) {
        self.prefs = prefs
        self.profile = prefs.string(forKey:"profile").flatMap(Profile.init(rawValue:)) ?? .grok
        loadEdits()
        if let data = prefs.data(forKey:"projectPins"),
           let saved = try? JSONDecoder().decode([Int:Folder].self,from:data) { pins = saved }
        if let data = prefs.data(forKey:"folder"), let f = try? JSONDecoder().decode(Folder.self,from:data) { folder = f }
    }
    private func loadEdits() {
        edits = prefs.data(forKey:editStore).flatMap { try? JSONDecoder().decode([String:Edit].self,from:$0) } ?? [:]
    }
    func switchTo(_ choice: Profile) {
        guard choice != profile, editor == nil else { return }
        profile = choice
        prefs.set(choice.rawValue,forKey:"profile")
        loadEdits()
        editMode = false
        go(.home)
        feedback(choice == .grok ? "Grok Build for code • Grok Bot for research and work" : "ChatGPT drafts")
    }
    func original(_ id: String) -> Tile? {
        Library.pages.values.lazy.flatMap { $0 }.map { self.profile.tile($0,edits:[:]) }.first(where: { $0.id == id })
    }
    func start() {
        deck.onConnection = { [weak self] status in
            guard let self else { return }
            self.cancelPresses()
            self.connected = self.deck.connected
            if !self.connected && self.page.isChart { self.page = .home }
            self.connection = status
            self.refreshMenu()
            if self.connected { self.redraw(force:true) }
            self.diagnostics?()
        }
        deck.onButton = { [weak self] edge,stamp in self?.input(edge,stamp:stamp) }
        deck.onReport = { [weak self] in self?.diagnostics?() }
        let center = ws.notificationCenter
        func observe(_ name: Notification.Name, _ action: @escaping (Controller)->Void) {
            observers.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in
                if let self { action(self) }
            })
        }
        observe(NSWorkspace.willSleepNotification) { $0.asleep = true; $0.sync() }
        observe(NSWorkspace.didWakeNotification) { $0.asleep = false; $0.sync() }
        observe(NSWorkspace.sessionDidResignActiveNotification) { $0.suspended = true; $0.sync() }
        observe(NSWorkspace.sessionDidBecomeActiveNotification) { $0.suspended = false; $0.sync() }
        for name in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName:name,object:nil,queue:.main) { [weak self] note in
                if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, Self.elgato(app) {
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { self?.sync() }
                }
            })
        }
        sync()
    }
    static func elgato(_ app: NSRunningApplication) -> Bool {
        app.bundleIdentifier?.lowercased() == "com.elgato.streamdeck" || app.bundleURL?.lastPathComponent == "Elgato Stream Deck.app" || app.bundleURL?.lastPathComponent == "Stream Deck.app"
    }
    func sync() {
        let conflict = ws.runningApplications.contains(where:Self.elgato)
        if paused || conflict || asleep || suspended {
            cancelPresses()
            if page.isChart { page = .home }
            deck.stop(restore:!conflict)
            connection = conflict ? "Elgato has control" : "Deck paused"
            connected = false
        } else if !connected {
            connection = "Waiting for Stream Deck"
            deck.start()
        }
        refreshMenu()
        diagnostics?()
    }
    func stop() {
        observers.forEach { ws.notificationCenter.removeObserver($0) }
        observers = []
        cancelPresses()
        deck.stop()
    }
    func reconnect() {
        cancelPresses()
        if page.isChart { page = .home }
        deck.stop(restore:false)
        connected = false
        paused = false
        sync()
    }
    func key(_ i: Int) -> Tile { Library.tile(page,i,folder,edits,profile:profile,pins:pins) }
    func go(_ target: Page) {
        cancelPresses()
        if target.isChart {
            editMode = false
            chartAccess = chart.allowed()
        }
        page = target
        message = ""
        redraw()
        refreshMenu()
    }
    func openTradingView() {
        if !page.isChart { go(.trading) }
        if !launchChart(MacChart.chartURL) {
            error("Could not open TradingView. Check your default browser and choose Open chart to retry.")
        }
    }
    func select(_ f: Folder?) {
        if let f, !f.exists { error("Folder unavailable. Choose a different project."); return }
        folder = f
        if let f { prefs.set(try? JSONEncoder().encode(f),forKey:"folder") }
        else { prefs.removeObject(forKey:"folder") }
        go(.home)
        feedback(f.map { "Project selected • " + $0.name } ?? "Project cleared")
    }
    func chooseProject(slot: Int? = nil) {
        NSApp.activate(ignoringOtherApps:true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = slot == nil ? "Use Project" : "Pin Project"
        panel.directoryURL = folder?.url
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let project = Folder(name:url.lastPathComponent,path:url.path)
        if let slot { pin(project,slot:slot) }
        select(project)
    }
    func pin(_ project: Folder?, slot: Int) {
        guard (0..<Library.pinCount).contains(slot) else { return }
        let old = pins[slot]
        pins[slot] = project
        prefs.set(try? JSONEncoder().encode(pins),forKey:"projectPins")
        if project == nil, old != nil, old == folder { select(nil) }
        else { redraw() }
    }
    func change(_ id: String, to edit: Edit?) {
        edits[id] = edit
        prefs.set(try? JSONEncoder().encode(edits),forKey:editStore)
        redraw()
        feedback(edit == nil ? "Original prompt restored" : "Saved on this Mac")
    }
    func cancelPresses() {
        pendingOpen = nil
        chart.cancel()
        down.removeAll()
        flash.removeAll()
        generation += 1
    }
    func input(_ edge: Buttons.Edge, stamp: TimeInterval? = nil) {
        switch edge {
        case .down(let i):
            guard (0..<15).contains(i), !writingFailed, down[i] == nil else { return }
            if page.isChart && (!down.isEmpty || chart.running) {
                cancelPresses()
                chartResult(.cancelled,i)
                return
            }
            let id = UUID()
            pressCount += 1
            down[i] = id
            if let action = key(i).chartAction {
                if let issue = chart.begin(i,action,stamp:stamp) { chartResult(issue,i) }
                return
            }
            if i == 14 && (page == .home || page.isChart) {
                DispatchQueue.main.asyncAfter(deadline:.now()+Self.holdDelay) { [weak self] in
                    guard let self, self.down[i] == id else { return }
                    if self.page == .home { self.openTradingView() }
                    else { self.go(.home) }
                }
                return
            }
            guard key(i).prompt != nil || (key(i).kind == .newChat && profile == .grok) else { return }
            DispatchQueue.main.asyncAfter(deadline:.now()+Self.holdDelay) { [weak self] in
                guard let self, self.down[i] == id else { return }
                self.down[i] = nil
                self.activate(i,copy:true)
            }
        case .up(let i):
            guard down.removeValue(forKey:i) != nil else { return }
            if key(i).chartAction != nil {
                chart.release(i,stamp:stamp) { [weak self] state in self?.chartResult(state,i) }
                return
            }
            activate(i)
        }
    }
    func checkAccess() {
        chartAccess = chart.allowed()
        diagnostics?()
    }
    func chartResult(_ result: ChartDispatcher.Outcome, _ i: Int) {
        switch result {
        case .sent:
            feedback("Shortcut sent  •  " + key(i).name)
            if key(i).chartAction?.isOrder != true { blink(i,"Sent","keyboard",.aqua) }
        case .access:
            checkAccess()
            blink(i,"Access","lock.fill",.gold)
            feedback("Enable AI Deck in System Settings → Privacy & Security → Accessibility.")
            showWindow()
        case .focus:
            blink(i,"Chart?","scope",.gold)
            feedback("Click inside a TradingView chart and release any keyboard modifiers first.")
        case .hold:
            blink(i,"Hold 0.7s","hand.tap.fill",.gold)
            feedback("Hold an order key for 0.7 seconds, then release. Keep one-click trading off.")
        case .cancelled:
            blink(i,"Stopped","pause.fill",.gold)
            feedback("Shortcut stopped. Press one key at a time.")
        case .interval:
            blink(i,"Interval?","clock",.gold)
            feedback("Interval entry stopped. Check the field or press Escape to cancel it.")
        case .failed:
            blink(i,"Check","exclamationmark.triangle.fill",.rose)
            feedback("Check chart focus and Accessibility access.")
            checkAccess()
        }
    }
    func activate(_ i: Int, copy: Bool = false) {
        let tile = key(i)
        pendingOpen = nil
        if copy, tile.kind == .newChat, profile == .grok {
            launch(.bot,slot:i)
            return
        }
        if copy, let text = tile.prompt {
            if let testCopy { testCopy(text); return }
            let pb = NSPasteboard.general
            pb.clearContents()
            guard pb.setString(text,forType:.string) else { error("Could not copy the prompt.",i); return }
            feedback(tile.name + " copied • Paste with ⌘V")
            blink(i,"Copied","doc.on.doc",.mint)
            return
        }
        switch tile.kind {
        case .chart(let action):
            feedback("Preview  •  " + tile.name + "    " + action.label + "     Use the physical deck with the chart in focus.")
        case .page(let target): go(target)
        case .general: select(nil)
        case .projectSlot(let index):
            if let pin = pins[index], pin.exists { select(pin) }
            else { chooseProject(slot:index) }
        case .newChat:
            if let folder, !folder.exists { error(LinkFailure.missingFolder.rawValue,i); return }
            if profile == .grok { launch(.build,slot:i,project:folder) }
            else if let url = Routes.chat(nil,folder:folder) { deliver(url,to:.chatGPT,slot:i) }
        case .prompt:
            guard let target = tile.destination else { error(LinkFailure.invalid.rawValue,i); return }
            do {
                let url = try Routes.draft(tile,folder:folder)
                deliver(url,to:target,slot:i)
            } catch let issue as LinkFailure { error(issue.rawValue,i) }
            catch { self.error(LinkFailure.invalid.rawValue,i) }
        case .app(let path):
            let systemApp = URL(fileURLWithPath:path)
            let userApp = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Applications").appendingPathComponent(systemApp.lastPathComponent)
            let candidate = Destination(rawValue:tile.name)?.app
                ?? [systemApp,userApp].first(where: { FileManager.default.fileExists(atPath:$0.path) })
            guard let url = candidate else { error("Could not find " + tile.name,i); return }
            let cfg = NSWorkspace.OpenConfiguration()
            ws.openApplication(at:url,configuration:cfg) { [weak self] app,err in
                DispatchQueue.main.async {
                    if app == nil || err != nil { self?.error("Could not open " + tile.name) }
                }
            }
            blink(i,"Open","arrow.up.forward.app.fill",.mint)
        case .site(let address):
            guard let url = URL(string:address) else { error("Invalid link.",i); return }
            if url.scheme == "codex" { deliver(url,to:.chatGPT,slot:i) }
            else if ws.open(url) { blink(i,"Open","arrow.up.forward.app.fill",.mint) }
            else { error("Could not open " + tile.name,i) }
        case .choose: chooseProject()
        case .reveal:
            guard let folder,folder.exists else { error("Select a project first.",i); return }
            if !ws.open(folder.url) { error("Could not open the folder.",i) }
        case .instructions: showWindow()
        }
    }
    private func launch(_ target: Destination, slot: Int, project: Folder? = nil) {
        guard let app = target.app else { error("Could not find " + target.rawValue,slot); return }
        let cfg = NSWorkspace.OpenConfiguration()
        let n = generation
        let done: (NSRunningApplication?, Error?) -> Void = { [weak self] instance,err in
            DispatchQueue.main.async {
                guard let self, n == self.generation else { return }
                if err != nil || instance == nil { self.error("Could not open " + target.rawValue,slot) }
                else { self.blink(slot,target.rawValue,"checkmark.circle",.mint) }
            }
        }
        if let project, target == .build { ws.open([project.url],withApplicationAt:app,configuration:cfg,completionHandler:done) }
        else { ws.openApplication(at:app,configuration:cfg,completionHandler:done) }
    }
    private func deliver(_ url: URL, to target: Destination, slot: Int) {
        if let testDraft { testDraft(url); return }
        guard let app = target.app else { error("Could not find " + target.rawValue + ". Hold the key to copy.",slot); return }
        let token = UUID()
        pendingOpen = token
        let cfg = NSWorkspace.OpenConfiguration()
        ws.open([url],withApplicationAt:app,configuration:cfg) { [weak self] instance,err in
            DispatchQueue.main.async {
                guard let self, self.pendingOpen == token else { return }
                self.pendingOpen = nil
                guard err == nil, instance != nil else { self.error("Could not open " + target.rawValue + ". Hold the key to copy.",slot); return }
                switch target {
                case .bot: self.feedback("Grok Bot • Confirm the draft. If the box is busy, hold to copy.")
                case .build: self.feedback("Grok Build • Check the project before sending.")
                case .chatGPT: self.feedback("Opened ChatGPT")
                }
                self.blink(slot,target.rawValue,"arrow.up.forward",.mint)
                self.diagnostics?()
            }
        }
    }
    func feedback(_ text:String) {
        message = text
        let token = UUID()
        expiry = token
        DispatchQueue.main.asyncAfter(deadline:.now()+4) { [weak self] in
            if self?.expiry == token { self?.message = "" }
        }
    }
    func error(_ text: String,_ slot: Int? = nil) {
        feedback(text)
        if let slot { blink(slot,"Check","exclamationmark.triangle.fill",.rose) }
        showWindow()
    }
    private func blink(_ i:Int,_ title:String,_ icon:String,_ tone:Tone) {
        guard connected else { return }
        let token = UUID()
        flash[i] = token
        let confirmation = Tile(id:"feedback",name:title,icon:icon,tone:tone,tip:"",kind:.instructions)
        deck.send(Keys.jpeg(confirmation),index:i)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.85) { [weak self] in
            guard let self, self.flash[i] == token else { return }
            self.flash[i] = nil
            if !self.deck.send(Keys.jpeg(self.key(i),marked:self.folder != nil),index:i) { self.redraw() }
        }
    }
    func redraw(force: Bool = false, retry: Int = 0) {
        guard connected else { return }
        flash.removeAll()
        var complete = 0
        for index in 0..<15 {
            if deck.send(Keys.jpeg(key(index),marked:folder != nil),index:index,force:force) { complete += 1 }
        }
        writingFailed = complete != 15
        connection = writingFailed ? "Display error • Reconnect" : "Stream Deck MK.2"
        if writingFailed && retry < 2 {
            let n = generation
            DispatchQueue.main.asyncAfter(deadline:.now()+0.75) { [weak self] in
                if let self, self.connected && self.generation == n { self.redraw(force:true,retry:retry+1) }
            }
        }
        diagnostics?()
    }
}
struct EditorSelection: Identifiable {
    let id: String
    let key: Tile
    init(_ tile: Tile) { self.id = tile.id; self.key = tile }
}
