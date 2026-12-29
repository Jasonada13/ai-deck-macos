import AppKit

enum Checks {
    static func run() {
        // All project paths and prompt edits in this suite are disposable.
        let fixtures = FileManager.default.temporaryDirectory.appendingPathComponent("AI Deck "+UUID().uuidString)
        try! FileManager.default.createDirectory(at:fixtures,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:fixtures) }
        let folders = (0..<Library.pinCount).map { n -> Folder in
            let path = fixtures.appendingPathComponent("Demo \(n+1)")
            try! FileManager.default.createDirectory(at:path,withIntermediateDirectories:false)
            return Folder(name:path.lastPathComponent,path:path.path,repository:n == 0 ? "sample-project" : nil)
        }
        var originals = [String:Tile]()
        var cells = 0
        var checks = 0
        var appCount = 0
        for page in Page.allCases {
            let layout = Library.pages[page]!
            precondition(layout.count == 15)
            if page != .home && !page.isChart { precondition(layout[0].kind == .page(.home)) }
            for (index,tile) in layout.enumerated() {
                if let t = originals[tile.id] { precondition(t == tile,"Duplicate ID "+tile.name) }
                originals[tile.id] = tile
                if NSImage(systemSymbolName:tile.icon,accessibilityDescription:nil) == nil {
                    print("Using fallback SF Symbol for",tile.icon)
                }
                let image = Keys.jpeg(tile)
                let bitmap = NSBitmapImageRep(data:image)!
                precondition(bitmap.pixelsWide == 72 && bitmap.pixelsHigh == 72)
                let parts = ProtocolMK2.chunks(image,index:index)
                var assembled = Data()
                for (n,packet) in parts.enumerated() {
                    precondition(packet.count == 1024 && packet[0] == 2 && packet[1] == 7 && packet[2] == index)
                    precondition(packet[3] == (n == parts.count-1 ? 1 : 0))
                    precondition(Int(packet[6]) + (Int(packet[7])<<8) == n)
                    let length = Int(packet[4]) + (Int(packet[5])<<8)
                    assembled.append(contentsOf:packet[8..<(8+length)])
                }
                precondition(image == assembled)
                if case .app(let path) = tile.kind {
                    precondition(path.hasPrefix("/Applications/") && path.hasSuffix(".app"))
                    appCount += 1
                }
                if case .site(let address) = tile.kind {
                    guard let url = URL(string:address), let scheme = url.scheme,
                          ["https","codex"].contains(scheme), url.host != nil else { fatalError("Invalid site") }
                }
                if let text = tile.prompt {
                    for folder in [nil] + folders.map({Optional($0)}) {
                        let test = text + " +#% & C++ 中文 🎯"
                        let url = Routes.chat(test,folder:tile.scoped ? folder : nil)!
                        let components = URLComponents(url:url,resolvingAgainstBaseURL:false)!
                        let items = components.queryItems!
                        precondition(components.scheme == "codex" && components.host == "threads" && components.path == "/new")
                        precondition(items.first(where:{$0.name == "prompt"})?.value == test)
                        precondition(items.first(where:{$0.name == "path"})?.value == (tile.scoped ? folder?.url.path : nil))
                        checks += 1
                    }
                }
                cells += 1
            }
        }
        let idle = [UInt8](repeating:0,count:15)
        let head: [UInt8] = [1,0,15,0]
        var buttons = Buttons()
        for i in 0..<15 {
            var active = idle
            active[i] = 1
            let input = ProtocolMK2.states(head + active,reportID:1)!
            precondition(ProtocolMK2.states([1,0,0,0] + active,reportID:1) == input)
            precondition(buttons.handle(input) == [.down(i)])
            precondition(buttons.handle(input).isEmpty)
            precondition(buttons.handle(ProtocolMK2.states(Array(head.dropFirst()) + idle,reportID:1)!) == [.up(i)])
        }
        precondition(ProtocolMK2.states([1,0,15],reportID:1) == nil)
        precondition(ProtocolMK2.states(head+idle,reportID:3) == nil)
        precondition(ProtocolMK2.states([1,2,15,0]+idle,reportID:1) == nil)
        precondition(Routes.chat(nil,folder:nil)?.absoluteString == "codex://threads/new")
        precondition(Routes.chat("test",folder:Folder(name:"Missing",path:"/not-a-project-"+UUID().uuidString)) == nil)
        let suite = "local.aideck.check."+UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let control = Controller(prefs:prefs)
        for i in [4,10,11,12,13,14] {
            control.input(.down(i))
            precondition(control.page == .home)
            control.input(.up(i))
            precondition(control.page != .home)
            control.input(.down(0))
            control.input(.up(0))
            precondition(control.page == .home)
        }
        precondition(control.pins.isEmpty)
        for (i,folder) in folders.enumerated() {
            precondition(folder.exists)
            control.go(.projects)
            precondition(control.key(i+5).kind == .projectSlot(i))
            control.pin(folder,slot:i)
            precondition(control.key(i+5).name == folder.name)
            control.activate(i+5)
            precondition(control.page == .home && control.folder == folder && control.key(4).name == folder.name)
        }
        let reloaded = Controller(prefs:prefs)
        precondition(reloaded.pins == control.pins && reloaded.pins.count == folders.count)
        control.pin(nil,slot:folders.count-1)
        precondition(control.folder == nil && Controller(prefs:prefs).pins.count == folders.count-1)
        control.go(.projects)
        precondition(control.key(14).name == "Slot 10")
        control.activate(5)
        precondition(control.folder == folders[0])
        control.go(.projects)
        control.activate(1)
        precondition(control.folder == nil)
        precondition(control.profile == .grok)
        var buildPrompts = Set<String>(), botPrompts = Set<String>()
        var grokCases = 0
        var drafts = [URL](), copies = [String]()
        control.testDraft = { drafts.append($0) }
        control.testCopy = { copies.append($0) }
        for page in Page.allCases {
            control.go(page)
            for i in 0..<15 {
                let tile = control.key(i)
                if case .site(let address) = tile.kind { precondition(!address.hasPrefix("codex:")) }
                if page == .home && i == 0 { precondition(tile.name == "Grok Build") }
                guard let text = tile.prompt, let target = tile.destination else { continue }
                precondition(control.original(tile.id) == tile)
                let onBuild = target == .build
                precondition([.bot,.build].contains(target))
                if page == .agents || (page == .home && i < 4) { precondition(onBuild) }
                if page == .work || page == .sources || (page == .home && i >= 5 && i <= 9) { precondition(!onBuild) }
                if onBuild { buildPrompts.insert(tile.id) }
                else {
                    botPrompts.insert(tile.id)
                    precondition(!text.contains("pstack:") && !text.contains(" skill") && !text.contains("chief-of-staff agent"))
                }
                let url = try! Routes.draft(tile,folder:nil)
                precondition(url.scheme == (onBuild ? "cursor" : "grokbot"))
                control.activate(i)
                precondition(drafts.last == url)
                for f in [nil] + folders.map({Optional($0)}) {
                    let link = try! Routes.draft(tile,folder:f)
                    let parts = URLComponents(url:link,resolvingAgainstBaseURL:false)!
                    let expected = onBuild ? "cursor://anysphere.cursor-deeplink/prompt?" : "grokbot://app/v1/prompt?"
                    precondition(link.absoluteString.hasPrefix(expected))
                    let items = parts.queryItems!
                    precondition(items.map(\.name) == ["text"])
                    let message = items.first(where:{$0.name == "text"})!.value!
                    precondition(!message.isEmpty && !link.absoluteString.contains("codex:"))
                    if onBuild {
                        precondition(message.hasSuffix(text))
                        if let f {
                            precondition(message.contains(f.url.lastPathComponent))
                            if let repo = f.repository { precondition(message.contains(repo)) }
                        } else { precondition(message == text) }
                    } else {
                        precondition(link == url && message.utf16.count <= 1000 && !message.contains("\n"))
                    }
                    grokCases += 1
                }
            }
        }
        control.go(.home)
        precondition(control.key(1).destination == .build && control.key(7).destination == .bot)
        precondition(control.key(0).destination == .build)
        var special = control.key(5)
        let sample = "C++ #123 & ? spaces 100% 中文 🎯"
        special.kind = .prompt(sample,project:false)
        let link = try! Routes.draft(special,folder:folders[1])
        precondition(URLComponents(url:link,resolvingAgainstBaseURL:false)!.queryItems![0].value == sample)
        special.kind = .prompt(String(repeating:"T",count:1001),project:false)
        precondition((try? Routes.draft(special,folder:nil)) == nil)
        special.kind = .prompt(String(repeating:"T",count:1000),project:false)
        precondition((try? Routes.draft(special,folder:nil)) != nil)
        let original = control.key(1)
        control.change(original.id,to:Edit(name:"Custom",text:"my test",project:false))
        precondition(Controller(prefs:prefs).key(1).destination == .bot)
        control.switchTo(.chatGPT)
        precondition(control.key(1).prompt == Library.poteto.prompt)
        precondition(Controller(prefs:prefs).profile == .chatGPT)
        control.switchTo(.grok)
        precondition(control.key(1).name == "Custom")
        control.change(original.id,to:nil)
        precondition(control.key(1) == original)
        drafts.removeAll()
        control.input(.down(1))
        control.input(.up(1))
        control.input(.down(5))
        RunLoop.current.run(until:Date().addingTimeInterval(Controller.holdDelay + 0.15))
        control.input(.up(5))
        precondition(drafts.map(\.scheme) == ["cursor"] && copies == [Library.research.prompt!])
        control.input(.down(2))
        control.go(.work)
        control.input(.up(2))
        precondition(drafts.count == 1 && copies.count == 1)
        control.go(.home)
        control.select(folders[0])
        control.activate(2)
        control.activate(5)
        precondition(drafts[1].scheme == "cursor" && drafts[1].absoluteString.contains("sample-project"))
        precondition(drafts[2].scheme == "grokbot" && !drafts[2].absoluteString.contains("workspace"))
        control.switchTo(.chatGPT)
        control.activate(2)
        control.activate(5)
        precondition(drafts[3] == Routes.chat(Library.review.prompt,folder:folders[0]))
        precondition(drafts[4] == Routes.chat(Library.research.prompt,folder:nil))
        print("Grok Build",buildPrompts.count,"Grok Bot",botPrompts.count,"total Grok cases",grokCases)
        print("Tap, hold, profile switching, provider override, project isolation, draft limits and URL formats passed.")
        print("Verified",cells,"key images and packet sequences,",checks,"draft URLs,",appCount,"app shortcuts,",folders.count,"temporary projects.")
        print("Verified 15 press/release pairs, duplicate presses, invalid packets, page navigation, project selection, edit, reload and reset.")
        print("Unique ChatGPT prompts",originals.values.filter{$0.prompt != nil}.count)
        charts(control)
    }
}

extension Checks {
    static func charts(_ control: Controller) {
        for url in ["https://www.tradingview.com/chart/","https://tradingview.com/chart/A7tg/?symbol=ABC",
                    "https://uk.tradingview.com/chart/xy12"] { precondition(ChartFocus.accepts(url)) }
        for url in ["http://www.tradingview.com/chart/","https://tradingview.com.evil.example/chart/",
                    "https://faketradingview.com/chart/","https://tradingview.com@evil.example/chart/",
                    "file:///chart/","https://www.tradingview.com/symbols/SPY/","https://www.tradingview.com/chart/id/article",
                    "https://www.tradingview.com/charting","https://www.tradingview.com:444/chart/"] {
            precondition(!ChartFocus.accepts(url))
        }
        for role in ["AXTextField","AXTextArea","AXButton","AXWindow","AXDialog","AXGroup","AXSearchField"] {
            precondition(ChartFocus.resolve(role:role,labels:["Price"],editable:true,value:{fatalError()}) == nil)
        }
        precondition(ChartFocus.resolve(role:"AXWebArea",labels:[],editable:false,value:{nil}) == .chart)
        precondition(ChartFocus.resolve(role:"AXGroup",labels:["Chart for TEST"],editable:false,value:{nil}) == .chart)
        precondition(ChartFocus.resolve(role:"AXTextField",labels:["Interval"],editable:true,value:{"1d"}) == .interval("1D"))
        precondition(ChartFocus.resolve(role:"AXWebArea",labels:[],editable:true,value:{nil}) == nil)
        // These handles only provide local object identity. No AX read, keyboard or clipboard I/O.
        let dummy = AXUIElementCreateApplication(getpid())
        let base = ChartLocation(pid:getpid(),address:"https://www.tradingview.com/chart/A/",window:dummy,web:dummy)
        let other = ChartLocation(pid:getpid(),address:"https://www.tradingview.com/chart/B/",window:dummy,web:dummy)
        let chart = control.chart
        var focus: FocusedChart? = FocusedChart(location:base,focus:.chart)
        var time = 100.0, events = [MacStroke](), typed = ""
        var echo = true
        chart.allowed = { true }
        chart.read = { focus }
        chart.now = { time }
        chart.post = { key,pid in
            precondition(pid == base.pid)
            events.append(key)
            if echo && ("012456".contains(key.label) || key.label == "⇧D") {
                typed += key.label == "⇧D" ? "D" : key.label
                focus = FocusedChart(location:base,focus:.interval(typed))
            }
            return true
        }
        func reset() {
            events.removeAll()
            typed = ""
            focus = FocusedChart(location:base,focus:.chart)
        }
        func tap(_ i: Int,_ elapsed: Double = 0.12) {
            control.input(.down(i))
            time += elapsed
            control.input(.up(i))
        }
        func corner() {
            control.input(.down(14))
            RunLoop.current.run(until:Date().addingTimeInterval(Controller.holdDelay+0.10))
            control.input(.up(14))
        }
        let f = control.folder, p = control.profile
        var launched = [URL]()
        let expectedChart = URL(string:"https://www.tradingview.com/chart/")!
        control.launchChart = { url in
            precondition(control.page == .trading && url == expectedChart)
            launched.append(url)
            return true
        }
        control.go(.home)
        tap(14)
        precondition(control.page == .apps && launched.isEmpty)
        control.go(.home)
        control.input(.down(14))
        control.go(.work)
        RunLoop.current.run(until:Date().addingTimeInterval(Controller.holdDelay+0.1))
        control.input(.up(14))
        precondition(control.page == .work && launched.isEmpty)
        control.go(.home)
        corner()
        precondition(control.page == .trading && launched == [expectedChart] && events.isEmpty)
        control.input(.up(14))
        precondition(control.page == .trading && launched.count == 1)
        tap(14)
        precondition(control.page == .drawings)
        tap(14)
        precondition(control.page == .trading)
        for page in [Page.trading,Page.drawings] {
            control.go(page)
            corner()
            precondition(control.page == .home && control.folder == f && control.profile == p)
        }
        precondition(launched.count == 1 && events.isEmpty)
        control.switchTo(.grok)
        chart.allowed = { false }
        corner()
        precondition(control.page == .trading && launched.count == 2 && events.isEmpty)
        control.go(.home)
        control.launchChart = { _ in false }
        control.openTradingView()
        precondition(control.page == .trading && control.message.contains("Could not open TradingView"))
        chart.allowed = { true }
        control.switchTo(p)
        control.go(.home)
        precondition(control.folder == f && events.isEmpty)
        print("Apps verified: tap, cancelled hold, one chart launch per hold, no keystrokes, both profiles, no Accessibility, launch failure and return to Home.")
        let sets: [(Page,[String],[[Int]])] = [
            (.trading,["⇧B","⇧S","⇧⌥B","⇧⌥S","⇧T","⇧D","⇧⌥R","⌥H","/","⌥A","5↩","15↩","60↩","1⇧D↩"],
             [[11],[1],[11],[1],[17],[2],[15],[4],[44],[0],[23,36],[18,23,36],[22,29,36],[18,2,36]]),
            (.drawings,["⌥T","⌥J","⌥V","⌥C","⌥F","⌥⌘H","⌘Z","⌫","⌥R","⌘K","1↩","240↩","⌘S","⇧⌘S"],
             [[17],[38],[9],[8],[3],[4],[6],[51],[15],[40],[18,36],[19,21,29,36],[1],[1]])
        ]
        for (page,labels,codes) in sets {
            control.go(page)
            for i in 0..<14 {
                reset()
                let order = page == .trading && i < 4
                precondition(control.key(i).chartAction?.isOrder == order)
                control.activate(i)
                if order { tap(i) }
                precondition(events.isEmpty)
                tap(i,order ? 0.80 : 0.1)
                control.input(.up(i))
                if codes[i].count > 1 { RunLoop.current.run(until:Date().addingTimeInterval(0.36)) }
                precondition(events.map(\.label).joined() == labels[i], "Unexpected keys for " + control.key(i).name)
                precondition(events.map{Int($0.code)} == codes[i])
            }
        }
        reset()
        control.go(.trading)
        chart.allowed = { false }
        tap(0,0.9)
        chart.allowed = { true }
        control.input(.down(0),stamp:50.00)
        time += 1.0
        control.input(.up(0),stamp:50.08)
        precondition(events.isEmpty)
        focus = nil
        tap(1,0.9)
        focus = FocusedChart(location:base,focus:.chart)
        control.input(.down(0))
        time += 0.9
        focus = FocusedChart(location:other,focus:.chart)
        control.input(.up(0))
        control.input(.down(3))
        time += 0.9
        control.input(.down(1))
        control.input(.up(3))
        control.input(.up(1))
        tap(0,5)
        control.input(.down(1))
        time += 0.9
        control.go(.drawings)
        control.input(.up(1))
        precondition(events.isEmpty)
        for n in 0..<4 {
            reset()
            control.go(.trading)
            tap(11)
            switch n {
            case 0: focus = FocusedChart(location:other,focus:.interval("1"))
            case 1: focus = FocusedChart(location:base,focus:.interval("9"))
            case 2: focus = nil
            default: control.go(.home)
            }
            RunLoop.current.run(until:Date().addingTimeInterval(0.13))
            precondition(events.map(\.label) == ["1"] && !chart.running)
        }
        reset()
        echo = false
        control.go(.trading)
        tap(10)
        time += 1
        RunLoop.current.run(until:Date().addingTimeInterval(0.14))
        precondition(events.map(\.label) == ["5"] && !chart.running)
        control.go(.home)
        print("TradingView verified with simulated output: 28 shortcut sequences, two page keys, hold navigation, preview isolation, permission and focus guards, cancellation, wrong field, tab changes and interval timeout.")
    }
}
