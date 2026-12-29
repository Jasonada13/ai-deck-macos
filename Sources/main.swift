import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--test") {
    Checks.run()
} else if CommandLine.arguments.contains("--icon") {
    let dir = URL(fileURLWithPath:CommandLine.arguments.last!)
    for size in [16,32,128,256,512] {
        for scale in [1,2] {
            let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
            try Keys.appIcon(size*scale).representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name))
        }
    }
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
