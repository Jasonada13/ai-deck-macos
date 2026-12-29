import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let controller = Controller()
    var statusBar: NSStatusItem!
    var panel: NSWindow?
    let menu = NSMenu()
    let stateItem = NSMenuItem(title:"Connecting",action:nil,keyEquivalent:"")
    let loginItem = NSMenuItem(title:"Open at Login",action:#selector(toggleLogin),keyEquivalent:"")
    let pauseItem = NSMenuItem(title:"Pause Deck",action:#selector(togglePause),keyEquivalent:"")
    let profiles = NSMenuItem(title:"Profile",action:nil,keyEquivalent:"")
    let selection = NSMenuItem(title:"Page",action:nil,keyEquivalent:"")
    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:"Quit AI Deck",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.addItem(withTitle:"AI Deck",action:nil,keyEquivalent:"").submenu = appMenu
        let edit = NSMenu(title:"Edit")
        for (title,selector,key) in [("Undo","undo:","z"),("Redo","redo:","Z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:title,action:NSSelectorFromString(selector),keyEquivalent:key)
        }
        main.addItem(withTitle:"Edit",action:nil,keyEquivalent:"").submenu = edit
        NSApp.mainMenu = main
        statusBar = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        statusBar.button?.image = NSImage(systemSymbolName:"square.grid.3x3.fill",accessibilityDescription:"AI Deck")
        statusBar.button?.toolTip = "AI Deck"
        statusBar.menu = menu
        menu.delegate = self
        menu.addItem(stateItem)
        menu.addItem(.separator())
        func add(_ title:String,_ selector:Selector,_ key:String = "") {
            menu.addItem(withTitle:title,action:selector,keyEquivalent:key).target = self
        }
        add("Show Key Map…",#selector(show),"k")
        add("TradingView Keys…",#selector(showTrading))
        let targets = NSMenu()
        for (i,p) in Profile.allCases.enumerated() {
            let item = targets.addItem(withTitle:p == .grok ? "Grok Build + Grok Bot" : p.rawValue,action:#selector(changeProfile(_:)),keyEquivalent:"")
            item.tag = i
            item.target = self
        }
        profiles.submenu = targets
        menu.addItem(profiles)
        let pages = NSMenu()
        for (i,p) in Page.allCases.enumerated() {
            let item = pages.addItem(withTitle:p.rawValue,action:#selector(changePage(_:)),keyEquivalent:"")
            item.tag = i
            item.target = self
        }
        selection.submenu = pages
        menu.addItem(selection)
        add("Edit Prompts…",#selector(editPrompts))
        if Bundle.main.url(forResource:"AI Deck Guide",withExtension:"pdf") != nil { add("Quick Guide",#selector(guide)) }
        menu.addItem(.separator())
        loginItem.target = self
        pauseItem.target = self
        menu.addItem(loginItem)
        menu.addItem(pauseItem)
        add("Reconnect Deck",#selector(reconnect))
        menu.addItem(.separator())
        add("Quit AI Deck",#selector(quit),"q")
        controller.showWindow = { [weak self] in self?.show() }
        controller.refreshMenu = { [weak self] in self?.refresh() }
        controller.diagnostics = { [weak self] in self?.diagnose() }
        controller.start()
        if CommandLine.arguments.contains("--enable-login") && (SMAppService.mainApp.status == .notRegistered || SMAppService.mainApp.status == .notFound) { setLogin(true) }
        if CommandLine.arguments.contains("--map") { show() }
        refresh()
        diagnose()
    }
    func diagnose() {
        guard CommandLine.arguments.contains("--check-device") else { return }
        // Readiness counters only. No text, prompt history, project names or key IDs.
        let summary = ["online":controller.connected ? 1 : 0,"frames":controller.deck.completeFrames,
                       "grok":controller.profile == .grok ? 1 : 0,"errors":controller.deck.failedWrites,"reports":controller.deck.inputReports,
                       "presses":controller.pressCount,"login":SMAppService.mainApp.status.rawValue,
                       "access":controller.chartAccess ? 1 : 0, "chart":controller.page.isChart ? 1 : 0]
        UserDefaults.standard.set(summary,forKey:"DeviceCheck")
    }
    func refresh() {
        guard statusBar != nil else { return }
        stateItem.title = controller.connection + "  •  " + (controller.folder?.name ?? "General")
        profiles.title = "Profile   " + controller.profile.rawValue
        profiles.submenu?.items.forEach { item in item.state = Profile.allCases[item.tag] == controller.profile ? .on : .off }
        selection.title = "Page   " + controller.page.rawValue
        selection.submenu?.items.forEach { item in item.state = Page.allCases[item.tag] == controller.page ? .on : .off }
        switch SMAppService.mainApp.status {
        case .enabled: loginItem.state = .on; loginItem.title = "Open at Login"
        case .requiresApproval: loginItem.state = .mixed; loginItem.title = "Approve Open at Login…"
        default: loginItem.state = .off; loginItem.title = "Open at Login"
        }
        pauseItem.title = controller.paused ? "Resume Deck" : "Pause Deck"
        statusBar.button?.toolTip = "AI Deck • " + controller.connection + " • " + controller.page.rawValue
    }
    func menuWillOpen(_ menu: NSMenu) { refresh() }
    @objc func changeProfile(_ sender: NSMenuItem) { controller.switchTo(Profile.allCases[sender.tag]) }
    @objc func changePage(_ sender: NSMenuItem) { controller.go(Page.allCases[sender.tag]) }
    @objc func showTrading() { controller.go(.trading); show() }
    @objc func editPrompts() {
        if controller.page.isChart { controller.go(.home) }
        controller.editMode = true
        show()
    }
    @objc func guide() {
        if let url = Bundle.main.url(forResource:"AI Deck Guide",withExtension:"pdf") { NSWorkspace.shared.open(url) }
    }
    @objc func show() {
        if panel == nil {
            let root = NSHostingController(rootView:DeckPanel(control:controller))
            let window = NSWindow(contentViewController:root)
            window.title = "AI Deck"
            window.appearance = NSAppearance(named:.darkAqua)
            window.styleMask = [.titled,.closable,.miniaturizable]
            window.setContentSize(root.view.fittingSize)
            window.isReleasedWhenClosed = false
            window.center()
            panel = window
        }
        NSApp.activate(ignoringOtherApps:true)
        panel?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication,hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { false }
    @objc func togglePause() { controller.paused.toggle(); controller.sync() }
    @objc func reconnect() { controller.reconnect() }
    @objc func toggleLogin() {
        if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        else { setLogin(SMAppService.mainApp.status != .enabled) }
    }
    private func setLogin(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { controller.error("Login setting unchanged • " + error.localizedDescription) }
        refresh()
        diagnose()
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification:Notification) { controller.stop() }
}
