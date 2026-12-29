import AppKit

extension NSColor {
    convenience init(hex: Int) {
        self.init(srgbRed: CGFloat((hex>>16)&255)/255, green: CGFloat((hex>>8)&255)/255, blue: CGFloat(hex&255)/255, alpha: 1)
    }
}
extension Tone {
    var color: NSColor {
        switch self {
        case .blue: return NSColor(hex:0x77c6ff)
        case .violet: return NSColor(hex:0xc5a4ff)
        case .mint: return NSColor(hex:0x5dedbd)
        case .gold: return NSColor(hex:0xffbf68)
        case .aqua: return NSColor(hex:0x69e8f0)
        case .rose: return NSColor(hex:0xff8493)
        case .neutral: return NSColor(hex:0xd9e5f6)
        }
    }
}

enum Keys {
    static let ink = NSColor(hex:0x090f1a)
    static func render(_ pixels: Int, rotate: Bool = false, block: () -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:pixels, pixelsHigh:pixels, bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let nc = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = nc
        let g = nc.cgContext
        g.interpolationQuality = .high
        g.setAllowsFontSmoothing(false)
        if rotate { g.translateBy(x:CGFloat(pixels),y:CGFloat(pixels)); g.scaleBy(x:-1,y:-1) }
        g.scaleBy(x:CGFloat(pixels)/72,y:CGFloat(pixels)/72)
        block()
        nc.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
    static func font(_ size: CGFloat, weight: NSFont.Weight = .bold) -> NSFont {
        let f = NSFont.systemFont(ofSize:size, weight:weight)
        return f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor:$0,size:size) } ?? f
    }
    static func symbol(_ name: String, box: NSRect, color: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize:32,weight:.semibold).applying(.init(paletteColors:[color]))
        guard let source = NSImage(systemSymbolName:name, accessibilityDescription:nil) ?? NSImage(systemSymbolName:"sparkle",accessibilityDescription:nil),
              let glyph = source.withSymbolConfiguration(config) else { return }
        let scale = min(box.width/glyph.size.width,box.height/glyph.size.height)
        let size = NSSize(width:glyph.size.width*scale,height:glyph.size.height*scale)
        let rect = NSRect(x:box.midX-size.width/2,y:box.midY-size.height/2,width:size.width,height:size.height)
        glyph.draw(in:rect)
    }
    private static func caption(_ text: String, at y: CGFloat, size: CGFloat, color: NSColor, width: CGFloat = 65) {
        let name = text as NSString
        var pts = size
        var attr: [NSAttributedString.Key:Any] = [.foregroundColor:color,.font:font(pts)]
        while name.size(withAttributes:attr).width > width && pts > 7 {
            pts -= 0.25
            attr[.font] = font(pts)
        }
        let s = name.size(withAttributes:attr)
        name.draw(at:NSPoint(x:36-s.width/2,y:y-s.height/2),withAttributes:attr)
    }
    private static func chartKey(_ tile: Tile) {
        let color = tile.isTab ? ink : tile.tone.color
        if tile.isTab {
            symbol(tile.icon,box:NSRect(x:16,y:28,width:40,height:34),color:color)
            let label = tile.name.replacingOccurrences(of:" →",with:"").replacingOccurrences(of:"← ",with:"")
            caption(label,at:15,size:12,color:color)
            symbol("house.fill",box:NSRect(x:55,y:54,width:11,height:11),color:ink.withAlphaComponent(0.7))
            return
        }
        if case .interval = tile.chartAction {
            caption(tile.name,at:42,size:30,color:color)
            let unit = tile.name.hasSuffix("m") ? "MIN" : tile.name.hasSuffix("H") ? "HOUR" : "DAY"
            caption(unit,at:15,size:11,color:.white)
            return
        }
        let words = tile.name.replacingOccurrences(of:" / ",with:" ").components(separatedBy:" ")
        let two = words.count == 2
        if tile.name == "V-LINE" || tile.name == "H-LINE" || tile.name == "CROSSLINE" || tile.name == "TRENDLINE" || tile.name == "H-RAY" {
            func stroke(_ x:CGFloat,_ y:CGFloat,_ endX:CGFloat,_ endY:CGFloat,_ ray:Bool = false) {
                let line = NSBezierPath()
                line.move(to:NSPoint(x:x,y:y))
                line.line(to:NSPoint(x:endX,y:endY))
                line.lineCapStyle = .round
                line.lineWidth = 3
                color.setStroke()
                line.stroke()
                color.setFill()
                NSBezierPath(ovalIn:NSRect(x:x-3.5,y:y-3.5,width:7,height:7)).fill()
                if !ray { NSBezierPath(ovalIn:NSRect(x:endX-3.5,y:endY-3.5,width:7,height:7)).fill() }
            }
            if tile.name == "TRENDLINE" { stroke(19,33,53,60) }
            if ["CROSSLINE","H-RAY","H-LINE"].contains(tile.name) { stroke(16,46,56,46,tile.name == "H-RAY") }
            if ["CROSSLINE","V-LINE"].contains(tile.name) { stroke(36,30,36,62) }
        } else {
            symbol(tile.icon,box:two ? NSRect(x:18,y:36,width:36,height:29) : NSRect(x:14,y:28,width:44,height:35),color:color)
        }
        if tile.chartAction?.isOrder == true {
            symbol("hand.tap.fill",box:NSRect(x:5,y:54,width:12,height:12),color:color)
        }
        if two {
            caption(words[0],at:25,size:13,color:.white)
            caption(words[1],at:11,size:13,color:.white)
        } else { caption(tile.name,at:15,size:13,color:.white) }
    }
    static func paint(_ tile: Tile, marked: Bool = false) {
        let bright = tile.tone.color
        let solid = tile.isTab
        let base = NSColor(hex:0x0c1220)
        let edge = bright.blended(withFraction:solid ? 0.15 : 0.78,of:base)!
        let foot = bright.blended(withFraction:solid ? 0.02 : 0.94,of:base)!
        NSColor.black.setFill()
        NSRect(x:0,y:0,width:72,height:72).fill()
        let face = NSBezierPath(roundedRect:NSRect(x:0.5,y:0.5,width:71,height:71),xRadius:10,yRadius:10)
        NSGradient(starting:foot,ending:edge)!.draw(in:face,angle:90)
        bright.withAlphaComponent(solid ? 0.8 : 0.35).setStroke()
        face.lineWidth = 1
        face.stroke()
        if tile.id.hasPrefix("tv.") { chartKey(tile); return }
        if tile.kind == .page(.apps) {
            symbol("chart.xyaxis.line",box:NSRect(x:5,y:54,width:13,height:12),color:ink.withAlphaComponent(0.8))
        }
        symbol(tile.icon,box:NSRect(x:14,y:26,width:44,height:35),color:solid ? ink : bright)
        if tile.prompt != nil, let whereTo = tile.destination, whereTo != .chatGPT {
            let build = whereTo == .build
            symbol(build ? "chevron.left.forwardslash.chevron.right" : "bubble.left.fill",box:NSRect(x:5,y:55,width:14,height:11),color:build ? Tone.blue.color : Tone.mint.color)
        }
        if solid {
            symbol("chevron.right",box:NSRect(x:58,y:54,width:7,height:10),color:ink.withAlphaComponent(0.65))
        } else if marked && tile.scoped {
            symbol("folder.fill",box:NSRect(x:56,y:55,width:10,height:9),color:Tone.aqua.color)
        }
        var size: CGFloat = 13.7
        let title = tile.name as NSString
        func attributes() -> [NSAttributedString.Key:Any] { [.font:font(size),.foregroundColor:solid ? ink : NSColor.white] }
        while title.size(withAttributes:attributes()).width > 65 && size > 8 { size -= 0.25 }
        let attr = attributes()
        let textSize = title.size(withAttributes:attr)
        title.draw(at:NSPoint(x:36-textSize.width/2,y:14.7-textSize.height/2),withAttributes:attr)
    }
    static func image(_ tile: Tile, marked: Bool = false, pixels: Int = 216) -> NSImage {
        let image = NSImage(size:NSSize(width:72,height:72))
        let bitmap = render(pixels) { paint(tile,marked:marked) }
        bitmap.size = image.size
        image.addRepresentation(bitmap)
        return image
    }
    static func jpeg(_ tile: Tile, marked: Bool = false) -> Data {
        let rep = render(72,rotate:true) { paint(tile,marked:marked) }
        return rep.representation(using:.jpeg,properties:[.compressionFactor:0.97])!
    }
    static func appIcon(_ pixels: Int) -> NSBitmapImageRep {
        render(pixels) {
            let path = NSBezierPath(roundedRect:NSRect(x:5,y:5,width:62,height:62),xRadius:14,yRadius:14)
            NSGradient(starting:NSColor(hex:0x0a1020),ending:NSColor(hex:0x202b40))!.draw(in:path,angle:90)
            let tones: [Tone] = [.blue,.violet,.aqua,.blue,.mint,.gold,.neutral,.neutral,.neutral]
            for i in 0..<9 {
                let x = 15+15*(i%3), y = 45-15*(i/3)
                let r = NSRect(x:x,y:y,width:12,height:12)
                tones[i].color.withAlphaComponent(i<6 ? 1:0.45).setFill()
                NSBezierPath(roundedRect:r,xRadius:3,yRadius:3).fill()
            }
        }
    }
}
