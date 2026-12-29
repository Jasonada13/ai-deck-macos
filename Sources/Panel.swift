import SwiftUI
import AppKit

struct EditPromptView: View {
    @ObservedObject var control: Controller
    let choice: EditorSelection
    @State private var name: String
    @State private var text: String
    @State private var scoped: Bool
    init(_ model: Controller, _ choice: EditorSelection) {
        control = model
        self.choice = choice
        _name = State(initialValue:choice.key.name)
        _text = State(initialValue:choice.key.prompt ?? "")
        _scoped = State(initialValue:choice.key.scoped)
    }
    var trimmed: String { name.trimmingCharacters(in:.whitespacesAndNewlines) }
    var useBot: Bool { control.profile == .grok && !scoped }
    var limit: Int { useBot ? 1000 : 2000 }
    var count: Int { useBot ? text.utf16.count : text.count }
    var valid: Bool { !trimmed.isEmpty && trimmed.count <= 10 && count <= limit && !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Label("Edit prompt",systemImage:choice.key.icon).font(.title2.bold())
            HStack {
                TextField("Key label",text:$name).textFieldStyle(.roundedBorder).frame(width:190)
                Text("Up to 10 characters").font(.caption).foregroundStyle(name.count > 10 ? Color.red : .secondary)
            }
            TextEditor(text:$text).font(.system(size:14)).scrollContentBackground(.hidden)
                .padding(10).frame(height:175)
                .background(.black.opacity(0.32),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(.white.opacity(0.18)))
            HStack {
                if control.profile == .grok {
                    Picker("Open in",selection:$scoped) {
                        Text("Grok Build").tag(true)
                        Text("Grok Bot").tag(false)
                    }.pickerStyle(.segmented).frame(width:275)
                } else { Toggle("Use the project selected on the deck",isOn:$scoped) }
                Spacer()
                Text("\(count) / \(limit)").font(.caption).foregroundStyle(count > limit ? Color.red : .secondary)
            }
            Text("Saved for this profile on this Mac. Leave out passwords and private data.").font(.callout).foregroundStyle(.secondary)
            Divider()
            HStack {
                Button("Restore original") {
                    if let tile = control.original(choice.id) {
                        name = tile.name
                        text = tile.prompt ?? ""
                        scoped = tile.scoped
                    }
                }
                Spacer()
                Button("Cancel") { control.editor = nil }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    let updated = Edit(name:trimmed,text:text,project:scoped)
                    let original = control.original(choice.id)
                    let reset = original?.name == trimmed && original?.prompt == text && original?.scoped == scoped
                    control.change(choice.id,to:reset ? nil : updated)
                    control.editor = nil
                    control.editMode = false
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }.padding(24).frame(width:515).preferredColorScheme(.dark)
    }
}

struct KeyFace: View {
    let control: Controller
    let tile: Tile
    let marked: Bool
    let editing: Bool
    let isActive: Bool
    let callback: () -> Void
    let copy: () -> Void
    let edit: () -> Void
    let openChart: () -> Void
    var body: some View {
        Button(action:callback) {
            Image(nsImage:Keys.image(tile,marked:marked)).resizable().interpolation(.high)
                .frame(width:96,height:96)
                .clipShape(RoundedRectangle(cornerRadius:13))
                .overlay(RoundedRectangle(cornerRadius:13).stroke(isActive ? .white : .clear,lineWidth:2))
                .overlay(alignment:.topTrailing) {
                    if editing && tile.prompt != nil {
                        Image(systemName:"pencil.circle.fill").font(.title2).foregroundStyle(.white,.black).offset(x:3,y:-3)
                    }
                }
        }
        .buttonStyle(.plain).accessibilityLabel(tile.name)
        .contextMenu {
            if tile.prompt != nil {
                Button("Copy prompt",action:copy)
                Button("Edit prompt…",action:edit)
            } else if tile.kind == .page(.apps) {
                Button("Open TradingView",action:openChart)
            } else if case .projectSlot(let slot) = tile.kind {
                Button("Choose folder…") { control.chooseProject(slot:slot) }
                if control.pins[slot] != nil {
                    Button("Unpin folder") { control.pin(nil,slot:slot) }
                }
            }
        }
    }
}
struct DeckPanel: View {
    @ObservedObject var control: Controller
    @State var focus: Int? = nil
    var tile: Tile? { focus.map(control.key) }
    var projectName: String { control.folder?.name ?? "General" }
    var header: some View {
        HStack(spacing:12) {
            Image(systemName:"square.grid.3x3.fill").font(.title).foregroundStyle(Color(nsColor:Tone.aqua.color))
            Text("AI Deck").font(.system(size:25,weight:.bold,design:.rounded))
            Circle().fill(Color(nsColor:(control.connected ? Tone.mint : Tone.gold).color)).frame(width:7,height:7).padding(.leading,6)
            Text(control.connection).font(.system(size:13,weight:.medium)).foregroundStyle(.secondary)
            Spacer()
            if control.page.isChart {
                if control.chartAccess {
                    Label("Keyboard access",systemImage:"checkmark.circle.fill")
                        .foregroundStyle(Color(nsColor:Tone.mint.color))
                } else {
                    Button("Enable Accessibility…") { MacChart.requestAccess() }
                        .buttonStyle(.borderedProminent)
                        .help("Allow AI Deck to check chart focus and send keyboard shortcuts on this Mac.")
                }
                Button("Open chart ↗") { control.openTradingView() }
                Button("AI Home") { control.go(.home) }
            } else {
            Picker("Profile",selection:Binding(get:{control.profile},set:{control.switchTo($0)})) {
                ForEach(Profile.allCases,id:\.self) { profile in Text(profile.rawValue).tag(profile) }
            }.labelsHidden().frame(width:112).help("Switch between Grok and ChatGPT")
            Button { control.go(.projects) } label: {
                Label(projectName,systemImage:"folder.fill").lineLimit(1).frame(maxWidth:145)
            }
            Toggle("Edit prompts",isOn:$control.editMode).toggleStyle(.button)
            }
        }.controlSize(.large)
    }
    var navigation: some View {
        HStack(spacing:4) {
            ForEach(Page.allCases) { p in
                Button { control.go(p) } label: {
                    Text(p.rawValue).font(.system(size:14,weight:.semibold)).lineLimit(1)
                        .frame(maxWidth:.infinity).padding(.vertical,8)
                        .background(control.page == p ? Color.white.opacity(0.16) : .clear,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain).foregroundStyle(control.page == p ? .white : p.isChart ? Color(nsColor:Tone.aqua.color) : Color.white.opacity(0.68))
            }
        }.padding(4).background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:12))
    }
    var grid: some View {
        Grid(horizontalSpacing:11, verticalSpacing:11) {
            ForEach(0..<3,id:\.self) { row in
                GridRow {
                    ForEach(0..<5,id:\.self) { col in
                        let i = row*5+col
                        let k = control.key(i)
                        KeyFace(control:control,tile:k,marked:control.folder != nil,editing:control.editMode,isActive:focus == i,callback:{
                            if control.editMode && k.prompt != nil { control.editor = EditorSelection(k) }
                            else { control.activate(i) }
                        }, copy:{ control.activate(i,copy:true) }, edit:{control.editor = EditorSelection(k)},
                           openChart:{ control.openTradingView() })
                        .onHover { on in if on { focus = i } }
                    }
                }
            }
        }
        .padding(16).background(Color(nsColor:NSColor(hex:0x06090f)),in:RoundedRectangle(cornerRadius:21))
    }
    var details: some View {
        let color = Color(nsColor:(tile?.tone ?? Tone.aqua).color)
        return VStack(alignment:.leading,spacing:12) {
            Image(systemName:tile?.icon ?? "hand.tap.fill").font(.system(size:25,weight:.medium)).foregroundStyle(color).frame(height:32)
            Text(tile?.name ?? control.page.rawValue).font(.system(size:23,weight:.bold,design:.rounded))
            if control.page.isChart {
                if let action = tile?.chartAction {
                    Label(action.label,systemImage:"keyboard").font(.system(size:17,weight:.semibold)).foregroundStyle(color)
                }
                Text(tile?.tip ?? control.page.intro).font(.system(size:14)).lineSpacing(2).foregroundStyle(.white.opacity(0.9))
                Divider()
                if tile?.chartAction?.isOrder == true {
                    Text("Hold 0.7s and release. With one-click on, this can place a live order immediately.")
                        .foregroundStyle(Color(nsColor:Tone.gold.color)).font(.callout)
                } else {
                    Text("Tap the bottom-right key to flip pages. Hold it to return to AI Home.").font(.callout).foregroundStyle(.secondary)
                }
            } else if let tile, let prompt = tile.prompt {
                Label((tile.destination?.rawValue ?? "") + (tile.scoped && control.folder != nil ? " • " + projectName : ""),systemImage:tile.scoped ? "folder" : "bubble.left")
                    .foregroundStyle(color).font(.system(size:12,weight:.semibold)).lineLimit(1)
                ScrollView {
                    Text(prompt).font(.system(size:14)).lineSpacing(3).foregroundStyle(.white.opacity(0.85))
                        .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                }
            } else {
                Text(tile?.tip ?? control.page.intro).font(.system(size:15)).lineSpacing(4).foregroundStyle(.white.opacity(0.85)).textSelection(.enabled)
                if tile == nil {
                    Divider()
                    Text(control.profile == .grok ? (control.folder == nil ? "Code keys open Grok Build. Chat bubbles open your main Grok Bot. Hover to preview a prompt." : "Coding drafts name the target project. Confirm the repository in Build before sending.") : "Point to any key to see what it does. Click to use it.").font(.callout).foregroundStyle(.secondary).lineSpacing(2)
                }
            }
            Spacer(minLength:0)
            if tile?.prompt != nil {
                Text("Right-click to copy or edit.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(18).frame(width:258,height:342,alignment:.topLeading)
            .background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:18))
    }
    var hint: String {
        if !control.message.isEmpty { return control.message }
        if control.page.isChart {
            if !control.chartAccess { return "Enable Accessibility for AI Deck to check focus and send keys. This map is a preview." }
            return "Preview only here. Use the deck on a focused chart. Hold order keys 0.7s and release."
        }
        if control.editMode { return "Click a prompt to change its label, text or project setting." }
        return control.page == .home ? "Hold a prompt to copy. Hold Apps to open TradingView and switch to Trading." : "Tap for a draft. Hold a prompt key to copy, then paste with ⌘V."
    }
    var body: some View {
        VStack(spacing:18) {
            header
            navigation
            HStack(alignment:.top,spacing:16) { grid; details }
            HStack {
                Image(systemName:control.message.isEmpty ? "hand.tap" : "info.circle").foregroundStyle(Color(nsColor:Tone.aqua.color))
                Text(hint)
                    .font(.system(size:13,weight:.medium)).lineLimit(2)
                Spacer()
                if control.connected { Text("\(control.pressCount) key presses").font(.caption).foregroundStyle(.secondary) }
            }.frame(height:26)
        }
        .frame(width:830)
        .padding(.horizontal,24).padding(.vertical,20)
        .background(Color(nsColor:NSColor(hex:0x101620)))
        .preferredColorScheme(.dark)
        .onChange(of:control.page) { _,_ in focus = nil }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in control.checkAccess() }
        .sheet(item:$control.editor) { selection in EditPromptView(control,selection) }
    }
}
