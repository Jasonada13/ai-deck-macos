import AppKit
import ApplicationServices

enum ChartFocus: Equatable {
    case chart, interval(String)

    static func accepts(_ address: String) -> Bool {
        guard let url = URLComponents(string:address), url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), host == "tradingview.com" || host.hasSuffix(".tradingview.com"),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        return url.percentEncodedPath.range(of:"^/chart(?:/[a-zA-Z0-9_-]+)?/?$",options:.regularExpression) != nil
    }
    static func resolve(role: String, labels: [String], editable: Bool, value: () -> String?) -> ChartFocus? {
        if role == "AXTextField" || role == "AXComboBox" || role == "AXSearchField" {
            // Read a value only from TradingView's own identified interval input.
            guard labels.contains(where:{ $0 == "Interval" || $0 == "Change interval" || $0.hasPrefix("Search or add: 5m, 2h, 1D") }),
                  let text = value() else { return nil }
            return .interval(text.uppercased())
        }
        guard !editable else { return nil }
        if role == "AXWebArea" { return .chart }
        if ["AXGroup","AXCanvas","AXImage"].contains(role),
           labels.contains(where: { $0.hasPrefix("Chart for ") }) { return .chart }
        return nil
    }
}

struct ChartLocation: Equatable {
    let pid: pid_t
    let address: String
    let window: AXUIElement
    let web: AXUIElement
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pid == rhs.pid && lhs.address == rhs.address &&
        CFEqual(lhs.window,rhs.window) && CFEqual(lhs.web,rhs.web)
    }
}

struct FocusedChart {
    let location: ChartLocation
    let focus: ChartFocus
}

private extension AXUIElement {
    func get(_ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self,attribute as CFString,&result) == .success else { return nil }
        return result
    }
    func child(_ attribute: String) -> AXUIElement? {
        guard let item = get(attribute), CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
        return (item as! AXUIElement)
    }
    func address(_ attribute: String) -> String? {
        let item = get(attribute)
        return (item as? URL)?.absoluteString ?? item as? String
    }
}

enum MacChart {
    static let chartURL = URL(string:"https://www.tradingview.com/chart/")!
    static let supported = Set(["com.google.Chrome","com.apple.Safari","com.microsoft.edgemac","com.brave.Browser",
                                "com.tradingview.tradingviewapp.desktop"])
    static var authorized: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }
    // Reuse the selected chart when possible. Never click into a chart, type,
    // or change the symbol, broker, or order settings as part of launching.
    static func open(_ url: URL) -> Bool {
        let workspace = NSWorkspace.shared
        if authorized {
            if read() != nil { return true }
            if let browser = workspace.urlForApplication(toOpen:url),
               let id = Bundle(url:browser)?.bundleIdentifier, supported.contains(id),
               let running = NSRunningApplication.runningApplications(withBundleIdentifier:id).first {
                let app = AXUIElementCreateApplication(running.processIdentifier)
                AXUIElementSetMessagingTimeout(app,0.15)
                if let window = app.child("AXFocusedWindow"),
                   window.get("AXMinimized") as? Bool != true,
                   let document = window.address("AXDocument"), ChartFocus.accepts(document),
                   running.isActive || running.activate(options:[]) { return true }
            }
        }
        return workspace.open(url)
    }
    static func requestAccess() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if AXIsProcessTrustedWithOptions([key:true] as CFDictionary) {
            if !CGPreflightPostEventAccess() { _ = CGRequestPostEventAccess() }
        } else if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static var modifiersClear: Bool {
        CGEventSource.flagsState(.combinedSessionState)
            .intersection([.maskShift,.maskAlternate,.maskControl,.maskCommand,.maskSecondaryFn]).isEmpty
    }
    static func read() -> FocusedChart? {
        guard authorized, modifiersClear, let front = NSWorkspace.shared.frontmostApplication,
              supported.contains(front.bundleIdentifier ?? "") else { return nil }
        let pid = front.processIdentifier
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.15)
        // Chromium publishes web content on demand for assistive clients.
        if front.bundleIdentifier != "com.apple.Safari", app.get("AXManualAccessibility") as? Bool != true {
            _ = AXUIElementSetAttributeValue(app,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        }
        guard let window = app.child("AXFocusedWindow"), let node = app.child("AXFocusedUIElement"),
              let role = node.get("AXRole") as? String else { return nil }
        var parent: AXUIElement? = node
        var document: AXUIElement?
        for _ in 0..<32 {
            guard let item = parent, let kind = item.get("AXRole") as? String else { return nil }
            if CFEqual(item,window) { break }
            if ["AXWindow","AXSheet","AXPopover","AXMenu","AXToolbar"].contains(kind) { return nil }
            if let sub = item.get("AXSubrole") as? String, sub.contains("Dialog") || sub.contains("Secure") { return nil }
            if kind == "AXWebArea" {
                guard document == nil else { return nil } // Embedded frames are not top-level charts.
                document = item
            }
            parent = item.child("AXParent")
        }
        guard let root = parent, CFEqual(root,window), let web = document,
              let address = web.address("AXURL") ?? window.address("AXDocument"),
              ChartFocus.accepts(address), web.get("AXLoaded") as? Bool != false else { return nil }
        let labels = ["AXDescription","AXTitle","AXPlaceholderValue","AXLabel"].compactMap { node.get($0) as? String }
        guard let focus = ChartFocus.resolve(role:role,labels:labels,editable:node.get("AXEditable") as? Bool == true,
                                             value:{ node.get("AXValue") as? String }),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return nil }
        return FocusedChart(location:ChartLocation(pid:pid,address:address,window:window,web:web),focus:focus)
    }

    static func post(_ stroke: MacStroke, to pid: pid_t) -> Bool {
        guard authorized, modifiersClear, let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == pid, supported.contains(app.bundleIdentifier ?? ""),
              let source = CGEventSource(stateID:.privateState),
              let down = CGEvent(keyboardEventSource:source,virtualKey:stroke.code,keyDown:true),
              let up = CGEvent(keyboardEventSource:source,virtualKey:stroke.code,keyDown:false) else { return false }
        down.flags = stroke.flags
        up.flags = stroke.flags
        down.postToPid(pid)
        up.postToPid(pid)
        return true
    }
}

// A hardware press owns one shortcut. Switching pages or losing the device cancels
// the press and every remaining interval keystroke. No screen control calls post().
final class ChartDispatcher {
    static let orderHold = 0.7
    var allowed: () -> Bool = { MacChart.authorized }
    var read: () -> FocusedChart? = MacChart.read
    var post: (MacStroke,pid_t) -> Bool = MacChart.post
    var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    enum Outcome: Equatable {
        case sent, access, focus, hold, cancelled, interval, failed
    }
    private struct Press {
        let slot: Int
        let start: TimeInterval
        let action: ChartAction
        let location: ChartLocation
    }
    private var press: Press?
    private var session = UUID()
    private(set) var running = false
    func cancel() {
        session = UUID()
        press = nil
        running = false
    }
    func begin(_ slot: Int, _ action: ChartAction, stamp: TimeInterval?) -> Outcome? {
        if press != nil || running { cancel(); return .cancelled }
        guard allowed() else { return .access }
        guard let chart = read(), chart.focus == .chart else { return .focus }
        press = Press(slot:slot,start:stamp ?? now(),action:action,location:chart.location)
        return nil
    }
    func release(_ slot: Int, stamp: TimeInterval?, _ complete: @escaping (Outcome) -> Void) {
        guard let p = press, slot == p.slot else { return }
        press = nil
        let elapsed = (stamp ?? now()) - p.start
        if p.action.isOrder && elapsed < Self.orderHold { complete(.hold); return }
        guard elapsed < 4 else { complete(.cancelled); return }
        guard let current = read(), current.location == p.location, current.focus == .chart else { complete(.focus); return }
        let keys = p.action.strokes
        guard post(keys[0],p.location.pid) else { complete(.failed); return }
        guard case .interval(let text) = p.action else { complete(.sent); return }
        running = true
        let token = session
        func next(_ n: Int, _ until: TimeInterval) {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.065) { [weak self] in
                guard let self, self.session == token else { return }
                func stop(_ result: Outcome) { self.running = false; complete(result) }
                guard self.now() < until, let current = self.read(), current.location == p.location else {
                    stop(.interval); return
                }
                let expected = ChartFocus.interval(String(text.prefix(n)))
                if current.focus != expected {
                    // Wait for the field to appear or the previous digit to register. Never resend a key.
                    if (n == 1 && current.focus == .chart) || current.focus == .interval(String(text.prefix(n-1))) {
                        next(n,until)
                    } else { stop(.interval) }
                    return
                }
                guard self.post(keys[n],p.location.pid) else { stop(.failed); return }
                if n == keys.count-1 { stop(.sent) }
                else { next(n+1,self.now()+0.6) }
            }
        }
        next(1,now()+0.85)
    }
}
