import AppKit
import PDFKit

let app = NSApplication.shared
let root = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let file = root.appendingPathComponent("docs/guide.pdf")
let width:CGFloat = 660, height:CGFloat = 880
var media = CGRect(x:0,y:0,width:width,height:height)
let info = [kCGPDFContextTitle:"AI Deck • Grok and TradingView for Stream Deck MK.2",kCGPDFContextAuthor:"AI Deck"] as CFDictionary
let cg = CGContext(file as CFURL,mediaBox:&media,info)!
let canvas = NSColor(hex:0x101620)
let white = NSColor(hex:0xf5f8ff)
let body = NSColor(hex:0xd3dbe9)
let faint = NSColor(hex:0xa3b1c7)
let aqua = Tone.aqua.color
func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ fill:NSColor,_ r:CGFloat=0) {
    fill.setFill()
    NSBezierPath(roundedRect:NSRect(x:x,y:height-y-h,width:w,height:h),xRadius:r,yRadius:r).fill()
}
func line(_ y:CGFloat) { box(36,y,588,0.8,NSColor(hex:0x334052)) }
@discardableResult func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ pts:CGFloat,_ color:NSColor = white,_ weight:NSFont.Weight = .regular,_ spacing:CGFloat = 2) -> CGFloat {
    let p = NSMutableParagraphStyle()
    p.lineSpacing = spacing
    p.lineBreakMode = .byWordWrapping
    let f = weight == .bold ? Keys.font(pts) : NSFont.systemFont(ofSize:pts,weight:weight)
    let attr:NSAttributedString = NSAttributedString(string:text,attributes:[.font:f,.foregroundColor:color,.paragraphStyle:p])
    let sz = attr.boundingRect(with:NSSize(width:w,height:1000),options:[.usesLineFragmentOrigin,.usesFontLeading])
    let h = ceil(sz.height)+2
    attr.draw(with:NSRect(x:x,y:height-y-h,width:w,height:h),options:[.usesLineFragmentOrigin,.usesFontLeading])
    return h
}
func start(_ n:Int,_ title:String,_ subtitle:String) {
    cg.beginPDFPage(nil)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:cg,flipped:false)
    box(0,0,width,height,canvas)
    for i in 0..<9 { box(CGFloat(36+7*(i%3)),CGFloat(29+7*(i/3)),5,5,aqua,1.3) }
    label(n < 4 ? "AI DECK     /     GROK     /     STREAM DECK MK.2" : "AI DECK     /     TRADINGVIEW     /     STREAM DECK MK.2",66,31,400,11.5,aqua,.semibold)
    label("0\(n)   /   05",570,31,65,11.5,faint,.semibold)
    label(title,36,65,590,31,white,.bold)
    label(subtitle,36,108,588,14,body)
}
func finish(_ text:String) {
    line(819)
    label(text,36,836,588,12.5,faint,.medium)
    NSGraphicsContext.restoreGraphicsState()
    cg.endPDFPage()
}
func drawGrid(_ page:Page,_ left:CGFloat,_ top:CGFloat,_ w:CGFloat,_ h:CGFloat,_ unit:CGFloat, _ gap:CGFloat) {
    box(left,top,w,h,NSColor(hex:0x070b11),16)
    let side = (w-unit*5-gap*4)/2, margin = (h-unit*3-gap*2)/2
    for i in 0..<15 {
        let x = left+side+CGFloat(i%5)*(unit+gap), y = top+margin+CGFloat(i/5)*(unit+gap)
        let image = Keys.image(Library.tile(page,i,nil,[:],profile:.grok),pixels:288)
        image.draw(in:NSRect(x:x,y:height-y-unit,width:unit,height:unit))
    }
}

start(1,"Your Grok shortcuts","Blue code badges open Grok Build. Green chat bubbles open your main Grok Bot.")
drawGrid(.home,36,146,588,359,101,12)
func point(_ x:CGFloat,_ y:CGFloat,_ title:String,_ text:String,_ c:NSColor) {
    label(title,x,y,280,17,c,.bold)
    let h = label(text,x,y+29,275,13.6,body,.regular,3)
    if h > 106 { print("Check point",title,h) }
}
point(36,532,"Tap for a draft","Tap Research and confirm the preview in Grok Bot. Add your question and review it before sending. Hold to copy if the chat is busy.",Tone.mint.color)
point(344,532,"Hold to copy","Hold any prompt until it says Copied. Paste with ⌘V into an existing conversation. This replaces your clipboard. No key sends a message.",Tone.violet.color)
point(36,675,"Open either Grok app","Tap the top-left key to open Grok Build. Hold that key for Grok Bot. The bright keys below open pages.",Tone.blue.color)
point(344,675,"Customize a key","Go to Apps → Key map. Right-click a prompt to edit the text or choose Build or Bot. The profile menu switches back to ChatGPT.",Tone.gold.color)
finish("Hold Apps to open TradingView and switch to Trading. Hold the bottom-right key to return Home.")

func panel(_ page:Page,_ y:CGFloat,_ c:NSColor,_ title:String,_ detail:String,_ tip:String) {
    drawGrid(page,36,y,302,193,50,7)
    label(title,359,y+5,264,20,c,.bold)
    let h = label(detail,359,y+38,262,13.3,body,.regular,2.7)
    let hh = label(tip,359,y+50+h,262,12.9,faint,.medium,2.4)
    if h+hh>140 { print("Check section",title,h,hh) }
}
start(2,"Grok Build and your projects","Choose a project first. Check the open workspace before sending a coding request.")
panel(.projects,144,Tone.aqua.color,"Projects","Tap a blank slot to pin a folder. Choose selects a folder for this project without pinning it. Right-click a slot in the key map to replace or unpin it.","General clears the selection. Check the repository in Build before sending.")
line(353)
panel(.agents,370,Tone.blue.color,"Agents","Explore traces a feature. Plan outlines a change. Review checks your diff. Test UI asks for a real user journey. Add the context you need before sending.","The prompt requests an available specialist. Build can also follow the task directly if a named agent is missing.")
line(579)
panel(.skills,596,Tone.violet.color,"Skills","Poteto requests a verified result. Architect sketches a design. Prove it checks behavior and Impact looks for regressions.","Unslop and Sharpen use Bot for writing. Swarm and Arena may run several agents in Build after you send.")
finish("Tap Home at the top left of any Grok collection. Your project stays selected until you change it.")

start(3,"Grok Bot for research and work","Check the draft in Grok Bot. Hold a prompt key to copy it into a conversation instead.")
panel(.sources,144,Tone.mint.color,"Sources","Use Papers to find research, Verify to check a claim, Compare to weigh options and Citations to audit references. Add your sources before sending.","For PDF and Video, attach the material or paste a link. Bot receives the draft when you tap the key.")
line(353)
panel(.work,370,Tone.gold.color,"Work","Today prioritizes email and calendar items. Meeting prepares an agenda. Reply and Follow up draft messages. Mandarin translates in either direction.","Check Connect apps in Grok Bot for Gmail, Calendar and Drive access. Service connections are separate from ChatGPT.")
line(579)
panel(.apps,596,Tone.aqua.color,"Apps","Open Grok Build, Grok Bot, ChatGPT or Claude. Jump to email, meetings, GitHub, Vercel or Supabase. Routine drafts a proposed Grok Bot automation.","If your deck is blank, open AI Deck on your Mac. Choose Reconnect Deck from the grid icon in the menu bar.")
finish("Keep AI Deck running. Its menu bar icon lets you pause, reconnect or set Open at Login.")
func chartGrid(_ page:Page, _ left:CGFloat, _ top:CGFloat) {
    box(left,top,588,383,NSColor(hex:0x060b12),17)
    for i in 0..<15 {
        let key = Library.tile(page,i,nil,[:],profile:.grok)
        let x = left+19+CGFloat(i%5)*114
        let y = top+12+CGFloat(i/5)*124
        Keys.image(key,pixels:288).draw(in:NSRect(x:x,y:height-y-94,width:94,height:94))
        let attr: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:14,weight:.semibold),
                                                .foregroundColor:key.isTab ? aqua : body]
        let name = (key.chartAction?.label ?? (page == .trading ? "Next page" : "Previous page")) as NSString
        let size = name.size(withAttributes:attr)
        name.draw(at:NSPoint(x:x+47-size.width/2,y:height-y-107-size.height/2),withAttributes:attr)
    }
}
func tradingNote(_ x:CGFloat, _ y:CGFloat, _ title:String, _ detail:String, _ c:NSColor) {
    label(title,x,y,282,16.5,c,.bold)
    let h = label(detail,x,y+25,279,13.3,body,.regular,2.2)
    if h > 98 { print("Check note",title,h) }
}
func link(_ text:String,_ x:CGFloat,_ url:String) {
    let h = label(text + " ↗",x,836,270,12.5,aqua,.semibold)
    cg.setURL(URL(string:url)! as CFURL,for:NSRect(x:x,y:height-837-h,width:258,height:h+3))
}
start(4,"Trading, orders & timeframes","Hold Apps to open TradingView on your Mac and switch the deck to Trading.")
chartGrid(.trading,36,142)
tradingNote(36,546,"Open the chart","From Home, hold Apps for about a second. AI Deck reuses a focused chart or opens one in your default browser. Click inside the chart before using the keys. Tap Drawings for page two.",Tone.aqua.color)
tradingNote(345,546,"Check one-click trading is off","In TradingView’s Trading settings, switch off one-click trading. Try Paper Trading first. The four buy and sell keys send the shortcut on release after a 0.7-second hold.",Tone.rose.color)
line(673)
tradingNote(36,688,"Save and select your bracket","In the order ticket, set order type, quantity, stop loss and take profit. Save an order preset. Select it next to Buy/Sell and check its name, levels and type on each ticket.",Tone.mint.color)
tradingNote(345,688,"Check before confirming","One-click can execute orders immediately. AI Deck does not check broker settings or guarantee attached brackets. DOM only toggles the panel. Flatten is manual.",Tone.gold.color)
link("TradingView guide to order presets",36,"https://www.tradingview.com/support/solutions/43000742712-how-to-apply-a-created-preset/")
link("TradingView guide to one-click trading",345,"https://www.tradingview.com/support/solutions/43000480920-i-d-like-to-place-orders-without-having-to-confirm-them-every-time/")
finish("")
start(5,"Drawings, cleanup & navigation","Tap Trading to go back. Hold the bottom-right key to return to AI Home.")
chartGrid(.drawings,36,142)
tradingNote(36,546,"Draw and edit","Tap a tool, then place the drawing on your chart. Delete uses Backspace on the selection. Reset View restores the chart scale. Screenshot copies the chart image.",Tone.blue.color)
tradingNote(345,546,"Switch timeframes","The deck types a chart interval. It checks that the English Interval field has the expected value before Return. If it stops, press Escape, click the chart and try again.",Tone.aqua.color)
line(673)
tradingNote(36,688,"When a key says Chart?","Click the chart on tradingview.com/chart/ in Chrome or Safari. Close dialogs and release all keyboard modifiers. The Mac key map previews shortcuts. Use the physical keys to send them.",Tone.gold.color)
tradingNote(345,688,"Recognize the key labels","Access means AI Deck needs Accessibility permission. Hold 0.7s means the order shortcut was withheld. Sent refers only to a keystroke. Check the result on the chart.",Tone.mint.color)
finish("⇧ Shift      ⌥ Option      ⌘ Command      ⌫ Backspace      ↩ Return      ⌘/ Shortcuts")
cg.closePDF()
let doc = PDFDocument(url:file)!
precondition(doc.pageCount == 5)
for n in 0..<doc.pageCount { print("Page",n+1,"characters:",doc.page(at:n)?.string?.count ?? 0) }

let preview = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1176,pixelsHigh:718,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
let context = NSGraphicsContext(bitmapImageRep:preview)!
NSGraphicsContext.current = context
context.cgContext.scaleBy(x:2,y:2)
context.cgContext.translateBy(x:0,y:359-height)
drawGrid(.home,0,0,588,359,101,12)
context.flushGraphics()
try preview.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("docs/home.png"))

let map = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1320,pixelsHigh:1996,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
let mapContext = NSGraphicsContext(bitmapImageRep:map)!
NSGraphicsContext.current = mapContext
mapContext.cgContext.scaleBy(x:2,y:2)
mapContext.cgContext.translateBy(x:0,y:998-height)
box(0,0,660,998,canvas)
label("TRADINGVIEW      /      STREAM DECK MK.2",36,26,430,12,aqua,.semibold)
label("Hold Apps to open TradingView",434,26,205,12,faint,.medium)
label("01    Trading & timeframes",36,55,588,23,white,.bold)
chartGrid(.trading,36,95)
label("02    Drawings & navigation",36,507,588,23,white,.bold)
chartGrid(.drawings,36,547)
label("Hold buy or sell for 0.7s, then release. Keep one-click trading off. Flatten is manual.",36,944,588,13.1,Tone.gold.color,.semibold)
label("Click inside the chart first. Tap an arrow to flip pages. Hold it for AI Home.",36,966,588,13,body,.medium)
mapContext.flushGraphics()
try map.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("docs/tradingview.png"))
