import Cocoa
import ScreenCaptureKit
import ImageIO
import Carbon.HIToolbox

func color(_ value:Int) -> NSColor {
    NSColor(srgbRed:CGFloat((value >> 16) & 255)/255,green:CGFloat((value >> 8) & 255)/255,blue:CGFloat(value & 255)/255,alpha:1)
}
let palette = [0xFF464D,0xFF942F,0xFFE043,0x29E496,0x31CBFF,0x6574FF,0xC379FF,0xFFFFFF].map(color)
let names = ["红","橙","黄","绿","青","蓝","紫","白"]
let widths: [CGFloat] = [3,5,9]
let accent = color(0x54E1BA)
let fog = color(0xA8ADBC)
let dark = color(0x191C25)
let isTest = CommandLine.arguments.contains("--test")

func label(_ text:String, _ size:CGFloat, _ weight:NSFont.Weight = .regular, _ ink:NSColor = .white) -> NSTextField {
    let l = NSTextField(labelWithString:text)
    l.font = .systemFont(ofSize:size,weight:weight); l.textColor = ink
    l.alignment = .center; l.sizeToFit()
    return l
}
func symbol(_ name:String, _ size:CGFloat, _ tint:NSColor = .white) -> NSImage {
    let img = NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:.medium)) ?? NSImage(size:NSSize(width:size,height:size))
    let out = NSImage(size:img.size)
    out.lockFocus(); img.draw(at:.zero,from:.zero,operation:.sourceOver,fraction:1)
    tint.setFill(); NSRect(origin:.zero,size:img.size).fill(using:.sourceAtop); out.unlockFocus()
    return out
}
struct Stroke {
    let index:Int
    let width:CGFloat
    var points:[CGPoint]
    func render(in ctx:CGContext) {
        guard let first = points.first, let last = points.last else {return}
        let p = CGMutablePath()
        p.move(to:first)
        var prev = first
        for point in points.dropFirst() {
            p.addQuadCurve(to:CGPoint(x:(point.x+prev.x)/2,y:(point.y+prev.y)/2),control:prev)
            prev = point
        }
        p.addLine(to:points.count == 1 ? CGPoint(x:first.x+0.05,y:first.y) : last)
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.addPath(p); ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.36).cgColor)
        ctx.setLineWidth(width+1.7); ctx.strokePath()
        ctx.addPath(p); ctx.setStrokeColor(palette[index].cgColor); ctx.setLineWidth(width); ctx.strokePath()
    }
    func summary(_ height:CGFloat) -> String {
        let xs = points.map(\.x), ys = points.map { height-$0.y }
        return "\(names[index])色[\(Int(xs.min() ?? 0)),\(Int(ys.min() ?? 0)),\(Int(xs.max() ?? 0)),\(Int(ys.max() ?? 0))]"
    }
}
class Glass: NSPanel {
    init(_ frame:NSRect, level:Int) {
        super.init(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false
        isReleasedWhenClosed = false; hidesOnDeactivate = false; becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        self.level = NSWindow.Level(rawValue:level)
        setFrame(frame,display:true)
    }
    override var canBecomeKey:Bool { false }
    override var canBecomeMain:Bool { false }
}
class Canvas:NSView {
    unowned let owner: Ink
    var strokes:[Stroke] = []
    var drawing = false
    var cursor = NSCursor.crosshair
    init(_ app:Ink,_ size:NSSize) {
        owner = app; super.init(frame:NSRect(origin:.zero,size:size))
        updateCursor()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func hitTest(_ p:NSPoint) -> NSView? { self }
    func updateCursor() {
        let img = NSImage(size:NSSize(width:28,height:28))
        img.lockFocus()
        for (r,c) in [(7.5,NSColor.black.withAlphaComponent(0.75)),(6.5,NSColor.white),(5.0,palette[owner.index])] {
            c.setFill(); NSBezierPath(ovalIn:NSRect(x:14-r,y:14-r,width:2*r,height:2*r)).fill()
        }
        img.unlockFocus()
        cursor = NSCursor(image:img,hotSpot:NSPoint(x:14,y:14))
        window?.invalidateCursorRects(for:self)
        if owner.active && owner.pen { cursor.set() }
    }
    override func resetCursorRects() { addCursorRect(bounds,cursor:cursor) }
    override func mouseMoved(with event:NSEvent) { cursor.set() }
    override func mouseDown(with event:NSEvent) {
        guard owner.pen else {return}
        drawing = true
        strokes.append(Stroke(index:owner.index,width:widths[owner.weight],points:[convert(event.locationInWindow,from:nil)]))
        cursor.set(); needsDisplay = true
    }
    override func mouseDragged(with event:NSEvent) {
        guard drawing, !strokes.isEmpty else {return}
        let point = convert(event.locationInWindow,from:nil)
        if point != strokes.last?.points.last { strokes[strokes.count-1].points.append(point) }
        needsDisplay = true
    }
    override func mouseUp(with event:NSEvent) {
        guard drawing else {return}
        mouseDragged(with:event); drawing = false; owner.pendingMark = true; owner.changed()
    }
    override func rightMouseDown(with event:NSEvent) { owner.undo() }
    override func otherMouseDown(with event:NSEvent) {}
    override func scrollWheel(with event:NSEvent) {}
    override func magnify(with event:NSEvent) {}
    override func swipe(with event:NSEvent) {}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.black.withAlphaComponent(0.009).setFill(); dirtyRect.fill()
        guard let ctx = NSGraphicsContext.current?.cgContext else {return}
        for s in strokes { s.render(in:ctx) }
    }
}
class Control:NSButton {
    var actionBlock:(()->Void)?
    var hover = false
    var tracking:NSTrackingArea?
    var dot:Int?
    var chosen = false
    var line:CGFloat?
    init(_ rect:NSRect, _ hint:String, _ callback:@escaping ()->Void) {
        actionBlock = callback
        super.init(frame:rect)
        title = ""; isBordered = false; focusRingType = .none; toolTip = hint
        setAccessibilityLabel(hint); target = self; action = #selector(clickIt)
    }
    required init?(coder:NSCoder) {fatalError()}
    @objc func clickIt() { actionBlock?() }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil); addTrackingArea(tracking!)
    }
    override func mouseEntered(with event:NSEvent) {hover = true; needsDisplay = true; NSCursor.pointingHand.set()}
    override func mouseExited(with event:NSEvent) {hover = false; needsDisplay = true}
    override func resetCursorRects() { addCursorRect(bounds,cursor:.pointingHand) }
    override func draw(_ dirtyRect:NSRect) {
        let x = bounds.midX, y = bounds.midY
        if (hover || isHighlighted) && dot == nil {
            NSColor.white.withAlphaComponent(isHighlighted ? 0.22 : 0.1).setFill()
            NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:0),xRadius:9,yRadius:9).fill()
        }
        if let dot {
            let r:CGFloat = hover ? 9 : (chosen ? 7.5 : 7)
            palette[dot].setFill(); NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:2*r,height:2*r)).fill()
            if chosen {
                let path = NSBezierPath(ovalIn:NSRect(x:x-10.5,y:y-10.5,width:21,height:21))
                palette[dot].setStroke(); path.lineWidth = 1.5; path.stroke()
            }
        } else if let line {
            NSColor.white.setStroke()
            let path = NSBezierPath(); path.move(to:NSPoint(x:x-6,y:y-4)); path.line(to:NSPoint(x:x+6,y:y+4)); path.lineCapStyle = .round; path.lineWidth = line; path.stroke()
        } else if let image { image.draw(in:NSRect(x:x-image.size.width/2,y:y-image.size.height/2,width:image.size.width,height:image.size.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil) }
    }
}
final class Strip:NSView {
    unowned let owner:Ink
    var dots:[Control] = []
    var caption = label("连接中",11,.semibold)
    var lamp = label("●",11,.bold,accent)
    var toggle:Control!, widthBtn:Control!
    var offset = NSPoint.zero
    init(_ a:Ink) {
        owner = a
        super.init(frame:NSRect(x:0,y:0,width:528,height:50))
        wantsLayer = true; layer?.cornerRadius = 17; layer?.backgroundColor = dark.withAlphaComponent(0.98).cgColor
        layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor; layer?.borderWidth = 1
        let grip = NSImageView(frame:NSRect(x:9,y:13,width:14,height:24))
        grip.image = symbol("line.3.horizontal",11,fog); addSubview(grip)
        lamp.frame = NSRect(x:26,y:17,width:14,height:16); addSubview(lamp)
        caption.frame = NSRect(x:39,y:16,width:46,height:18); addSubview(caption)
        func bar(_ x:CGFloat) {
            let v = NSView(frame:NSRect(x:x,y:14,width:1,height:22)); v.wantsLayer = true
            v.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.17).cgColor; addSubview(v)
        }
        func button(_ x:CGFloat,_ icon:String,_ hint:String,_ action:@escaping ()->Void,_ tint:NSColor = .white) -> Control {
            let b = Control(NSRect(x:x,y:8,width:34,height:34),hint,action)
            b.image = symbol(icon,15,tint); addSubview(b); return b
        }
        bar(90)
        toggle = button(96,"pencil.tip","切换画笔 / 鼠标  ⌃⌥M",{[weak a] in a?.switchMode()})
        for i in 0..<palette.count {
            let b = Control(NSRect(x:136+i*25,y:8,width:25,height:34),"\(names[i])色  ·  轮换 ⌃⌥C") { [weak a] in a?.pick(i) }
            b.dot = i; addSubview(b); dots.append(b)
        }
        widthBtn = button(337,"line.diagonal","切换粗细  ⌃⌥W",{[weak a] in a?.thickness()})
        bar(377)
        _ = button(383,"arrow.uturn.backward","撤销  ⌃⌥Z 或右键",{[weak a] in a?.undo()})
        _ = button(417,"trash","清空笔迹  ⌃⌥X",{[weak a] in a?.clearInk()})
        _ = button(451,"doc.on.doc","复制标注截图  ⌃⌥S",{[weak a] in a?.copyFrame()})
        _ = button(486,"xmark","停止共享  Esc",{[weak a] in a?.stop()},color(0xFF948B))
        refresh()
    }
    required init?(coder:NSCoder) {fatalError()}
    func refresh() {
        for (i,b) in dots.enumerated() { b.chosen = owner.index == i; b.needsDisplay = true }
        widthBtn.line = widths[owner.weight]; widthBtn.needsDisplay = true
        toggle.image = symbol(owner.pen ? "pencil.tip" : "cursorarrow",16,accent); toggle.needsDisplay = true
    }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) { offset = event.locationInWindow }
    override func mouseDragged(with event:NSEvent) {
        guard let f = owner.screen?.visibleFrame else {return}
        let m = NSEvent.mouseLocation
        window?.setFrameOrigin(NSPoint(x:min(max(f.minX,m.x-offset.x),f.maxX-bounds.width),y:min(max(f.minY,m.y-offset.y),f.maxY-bounds.height)))
    }
}
