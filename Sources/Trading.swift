import AppKit
import Carbon.HIToolbox

// Use physical Mac key codes for the same shortcuts a keyboard sends.
struct MacStroke: Equatable {
    let code: CGKeyCode
    let flags: CGEventFlags
    init(_ code: Int, _ flags: CGEventFlags = []) {
        self.code = CGKeyCode(code)
        self.flags = flags
    }
    var label: String {
        var text = ""
        if flags.contains(.maskShift) { text += "⇧" }
        if flags.contains(.maskAlternate) { text += "⌥" }
        if flags.contains(.maskCommand) { text += "⌘" }
        return text + Self.names[Int(code)]!
    }
    static let names: [Int:String] = [
        kVK_ANSI_A:"A", kVK_ANSI_B:"B", kVK_ANSI_C:"C", kVK_ANSI_D:"D", kVK_ANSI_F:"F",
        kVK_ANSI_H:"H", kVK_ANSI_J:"J", kVK_ANSI_K:"K", kVK_ANSI_R:"R", kVK_ANSI_S:"S",
        kVK_ANSI_T:"T", kVK_ANSI_V:"V", kVK_ANSI_Z:"Z", kVK_ANSI_Slash:"/", kVK_Delete:"⌫",
        kVK_ANSI_0:"0", kVK_ANSI_1:"1", kVK_ANSI_2:"2", kVK_ANSI_4:"4", kVK_ANSI_5:"5",
        kVK_ANSI_6:"6", kVK_Return:"↩"
    ]
}

enum ChartAction: Equatable {
    case order(MacStroke), hotkey(MacStroke), interval(String)
    var isOrder: Bool { if case .order = self { return true }; return false }
    var strokes: [MacStroke] {
        switch self {
        case .order(let key), .hotkey(let key): return [key]
        case .interval(let input):
            return input.map { char in
                let code = MacStroke.names.first { $0.value == String(char) }!.key
                return MacStroke(code, char == "D" ? .maskShift : [])
            } + [MacStroke(kVK_Return)]
        }
    }
    var label: String {
        if case .interval(let text) = self { return text + "  ↩" }
        return strokes[0].label
    }
}

enum TradingLayout {
    private static func key(_ name: String, _ icon: String, _ tone: Tone, _ tip: String, _ action: ChartAction) -> Tile {
        Tile(id:"tv."+name,name:name,icon:icon,tone:tone,tip:tip,kind:.chart(action))
    }
    private static func time(_ label: String, _ input: String, _ duration: String) -> Tile {
        key(label,"clock",.aqua,"Change the chart to " + duration + ". Return requires the matching Interval field.",.interval(input))
    }
    static let trading: [Tile] = [
        key("BUY MKT","arrow.up.circle",.mint,"Buy shortcut. Check the active preset, order type, size and brackets.",.order(MacStroke(kVK_ANSI_B,.maskShift))),
        key("SELL / SHORT","arrow.down.circle",.rose,"Sell or short shortcut. Check your position and preset before use.",.order(MacStroke(kVK_ANSI_S,.maskShift))),
        key("BUY LIMIT","arrow.up.to.line",.mint,"Buy limit shortcut. Verify the limit price and quantity.",.order(MacStroke(kVK_ANSI_B,[.maskShift,.maskAlternate]))),
        key("SELL LIMIT","arrow.down.to.line",.rose,"Sell limit shortcut. Verify the limit price and quantity.",.order(MacStroke(kVK_ANSI_S,[.maskShift,.maskAlternate]))),
        key("ORDER TICKET","list.clipboard",.gold,"Open or close the order ticket. Check your preset, stop loss and take profit.",.hotkey(MacStroke(kVK_ANSI_T,.maskShift))),
        key("DOM / FLATTEN","chart.bar.xaxis",.gold,"Toggle Depth of Market. Flatten is a separate manual action inside the DOM.",.hotkey(MacStroke(kVK_ANSI_D,.maskShift))),
        key("RECT ZONE","rectangle.dashed",.blue,"Select the rectangle tool to mark a price zone.",.hotkey(MacStroke(kVK_ANSI_R,[.maskShift,.maskAlternate]))),
        key("H-LINE","minus",.blue,"Select the horizontal line tool.",.hotkey(MacStroke(kVK_ANSI_H,.maskAlternate))),
        key("INDICATORS","waveform.path.ecg",.violet,"Open the indicators menu.",.hotkey(MacStroke(kVK_ANSI_Slash))),
        key("ALERT","bell.fill",.gold,"Open the alert editor. Review the condition and save it yourself.",.hotkey(MacStroke(kVK_ANSI_A,.maskAlternate))),
        time("5m","5","5 minutes"), time("15m","15","15 minutes"), time("1H","60","1 hour"), time("1D","1D","1 day"),
        Tile(id:"tv.next",name:"DRAWINGS →",icon:"arrow.right.circle",tone:.aqua,tip:"Tap for Drawings. Hold this corner to return to AI Home.",kind:.page(.drawings))
    ]
    static let drawings: [Tile] = [
        key("TRENDLINE","line.diagonal",.blue,"Select the trend line tool.",.hotkey(MacStroke(kVK_ANSI_T,.maskAlternate))),
        key("H-RAY","arrow.right.to.line",.blue,"Select a horizontal ray.",.hotkey(MacStroke(kVK_ANSI_J,.maskAlternate))),
        key("V-LINE","arrow.up.and.down",.blue,"Select a vertical line.",.hotkey(MacStroke(kVK_ANSI_V,.maskAlternate))),
        key("CROSSLINE","plus",.blue,"Select the cross line tool.",.hotkey(MacStroke(kVK_ANSI_C,.maskAlternate))),
        key("FIB RETRACE","line.3.horizontal.decrease",.violet,"Select Fibonacci retracement.",.hotkey(MacStroke(kVK_ANSI_F,.maskAlternate))),
        key("HIDE DRAWS","eye.slash.fill",.neutral,"Hide or show all drawings.",.hotkey(MacStroke(kVK_ANSI_H,[.maskCommand,.maskAlternate]))),
        key("UNDO","arrow.uturn.backward",.neutral,"Undo your last chart action.",.hotkey(MacStroke(kVK_ANSI_Z,.maskCommand))),
        key("DELETE","delete.left",.rose,"Remove the selected drawing with Backspace.",.hotkey(MacStroke(kVK_Delete))),
        key("RESET VIEW","arrow.counterclockwise",.neutral,"Reset chart scale and zoom.",.hotkey(MacStroke(kVK_ANSI_R,.maskAlternate))),
        key("SEARCH","magnifyingglass",.violet,"Open quick search for symbols and commands.",.hotkey(MacStroke(kVK_ANSI_K,.maskCommand))),
        time("1m","1","1 minute"), time("4H","240","4 hours"),
        key("SAVE LAYOUT","square.and.arrow.down",.mint,"Save your chart layout.",.hotkey(MacStroke(kVK_ANSI_S,.maskCommand))),
        key("SCREENSHOT","camera.fill",.mint,"Copy the chart image to the clipboard.",.hotkey(MacStroke(kVK_ANSI_S,[.maskCommand,.maskShift]))),
        Tile(id:"tv.previous",name:"← TRADING",icon:"arrow.left.circle",tone:.aqua,tip:"Tap for Trading. Hold this corner to return to AI Home.",kind:.page(.trading))
    ]
}
