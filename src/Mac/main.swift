import Cocoa
import Carbon.HIToolbox
import ScreenCaptureKit
import ImageIO

let app = NSApplication.shared
let ink = Ink()
let keys = [kVK_ANSI_D,kVK_ANSI_C,kVK_ANSI_Z,kVK_ANSI_X,kVK_ANSI_S,kVK_ANSI_M,kVK_ANSI_W,kVK_Escape]
let hotkeyHandler: EventHandlerUPP = { _, event, _ in
    guard let event = event else { return OSStatus(eventNotHandledErr) }
    var key = EventHotKeyID()
    GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&key)
    guard key.signature == 0x494e4b53 else { return OSStatus(eventNotHandledErr) }
    ink.performKey(Int(key.id)); return noErr
}

struct Frame {
    let data:Data
    let stamp:Date
    let info:String
    let revision:Int
    var note:String { "采集于 \(ISO8601DateFormatter().string(from:stamp))，\(Int(-stamp.timeIntervalSinceNow)) 秒前。\(info)" }
}
func render(_ raw:CGImage, _ strokes:[Stroke], _ size:NSSize) -> Data? {
    let w = raw.width, h = raw.height
    guard let context = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    context.draw(raw,in:CGRect(x:0,y:0,width:w,height:h))
    context.scaleBy(x:CGFloat(w)/size.width,y:CGFloat(h)/size.height)
    strokes.forEach { $0.render(in:context) }
    let data = NSMutableData()
    guard let image = context.makeImage(), let dest = CGImageDestinationCreateWithData(data,"public.jpeg" as CFString,1,nil) else {return nil}
    CGImageDestinationAddImage(dest,image,[kCGImageDestinationLossyCompressionQuality:0.86] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {return nil}
    return data as Data
}
final class Ink:NSObject,NSApplicationDelegate {
    let prefs = UserDefaults.standard
    var status:NSStatusItem!
    var menu = NSMenu()
    var intro:NSPanel?
    var message:NSTextField?
    var hotkeys:[Int:EventHotKeyRef] = [:]
    var canvas:Canvas!
    var shield:Glass?
    var tools:Glass?
    var strip:Strip!
    var active = false, pen = true, busy = false, copying = false, next = false
    var screen:NSScreen?
    var index = min(7,max(0,UserDefaults.standard.integer(forKey:"palette")))
    var weight = max(0,min(2,UserDefaults.standard.object(forKey:"weight") as? Int ?? 1))
    var filter:SCContentFilter?
    var timer:Timer?
    var latest:Frame?, marked:Frame?
    var flashUntil = Date.distantPast
    var revision = 0, epoch = 0, failures = 0
    var strokeID = 0
    var session = UUID().uuidString
    var server = Publisher()
    var connected = false
    var requestPending = false
    var lock:Int32 = -1
    func applicationDidFinishLaunching(_ notification:Notification) {
        try? FileManager.default.createDirectory(at:base,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        lock = open(base.appendingPathComponent(isTest ? "test.lock":"app.lock").path,O_RDWR|O_CREAT,0o600)
        if lock < 0 || flock(lock,LOCK_EX|LOCK_NB) != 0 {exit(0)}
        connected = server.start { [weak self] cmd in self?.readFrame(cmd) ?? (offline,nil) }
        #if QA
        if isTest { runTest(); return }
        #endif
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.menu = menu
        var spec = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),hotkeyHandler,1,&spec,nil,nil)
        register(0)
        linkOnFirstOpen()
        updateMenu()
        NotificationCenter.default.addObserver(self,selector:#selector(screenChange),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(screenChange),name:name,object:nil)
        }
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(screenChange),name:NSNotification.Name("com.apple.screenIsLocked"),object:nil)
        if !CGPreflightScreenCaptureAccess() || !prefs.bool(forKey:"seen") || CommandLine.arguments.contains("--welcome") || hotkeys[0] == nil { welcome() }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        if !active {welcome()}; return true
    }
    func applicationWillTerminate(_ n:Notification) { stop(); server.stop() }
    @objc func screenChange(_ n:Notification) { if active || requestPending {stop()} }
    func register(_ i:Int) {
        guard !isTest,hotkeys[i] == nil else {return}
        var ref:EventHotKeyRef?
        let id = EventHotKeyID(signature:0x494e4b53,id:UInt32(i))
        if RegisterEventHotKey(UInt32(keys[i]),i == 7 ? 0 : UInt32(controlKey|optionKey),id,GetApplicationEventTarget(),0,&ref) == noErr {hotkeys[i] = ref}
    }
    func performKey(_ i:Int) {
        if i == 0 {toggle(); return}
        guard active else {return}
        switch i {
        case 1: pick((index+1)%palette.count)
        case 2: undo()
        case 3: clearInk()
        case 4: copyFrame()
        case 5: switchMode()
        case 6: thickness()
        case 7: stop()
        default:break
        }
    }
    func item(_ name:String,_ action:Selector?) {
        let it = NSMenuItem(title:name,action:action,keyEquivalent:""); it.target = self; menu.addItem(it)
    }
    func updateMenu() {
        guard !isTest else {return}
        let image = NSImage(systemSymbolName:active ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle",accessibilityDescription:"InkScreen")
        status.button?.image = image; status.button?.contentTintColor = active ? accent:nil
        status.button?.toolTip = "InkScreen · " + (active ? "正在共享":"屏幕画笔")
        menu.removeAllItems()
        item(active ? "InkScreen   ·   共享中" : "InkScreen   ·   未共享",nil)
        item((active ? "停止共享" : "开启画笔与共享") + (hotkeys[0] == nil ? "   快捷键被占用" : "      ⌃⌥D"),#selector(toggle))
        if active {
            item(pen ? "切换到鼠标      ⌃⌥M":"切换到画笔      ⌃⌥M",#selector(switchMode))
            item("复制截图          ⌃⌥S",#selector(copyFrame))
        } else {
            item("使用指南与权限",#selector(welcome))
            item("连接其他 Codex 配置目录…",#selector(selectCodexHome))
        }
        menu.addItem(.separator())
        item("退出 InkScreen",#selector(quit))
    }
    @objc func quit(){NSApp.terminate(nil)}
    @objc func dismiss() { intro?.orderOut(nil); prefs.set(true,forKey:"seen") }
    @objc func settings() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        if !CGPreflightScreenCaptureAccess() {
            intro?.orderOut(nil)
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            return
        }
        welcome()
    }
    @objc func welcome() {
        if active {return}
        intro?.orderOut(nil)
        let w = NSPanel(contentRect:NSRect(x:0,y:0,width:448,height:438),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        w.isFloatingPanel = true; w.hidesOnDeactivate = false; w.hasShadow = true; w.isReleasedWhenClosed = false
        w.backgroundColor = .clear; w.isOpaque = false; w.isMovableByWindowBackground = true
        let v = w.contentView!
        v.wantsLayer = true; v.layer?.backgroundColor = dark.cgColor; v.layer?.cornerRadius = 23
        v.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor; v.layer?.borderWidth = 1
        @discardableResult func text(_ s:String, _ x:Int,_ y:Int,_ size:CGFloat,_ wt:NSFont.Weight,_ c:NSColor) -> NSTextField {
            let l = label(s,size,wt,c); l.setFrameOrigin(NSPoint(x:x,y:y)); v.addSubview(l); return l
        }
        let icon = NSImageView(frame:NSRect(x:25,y:378,width:34,height:34))
        icon.image = symbol("pencil.tip.crop.circle.fill",27,accent); v.addSubview(icon)
        text("InkScreen",66,383,19,.bold,.white)
        text("FOR  CODEX",176,386,10,.bold,accent)
        let close = Control(NSRect(x:394,y:377,width:33,height:33),"收起到菜单栏"){ [weak self] in self?.dismiss() }
        close.image = symbol("xmark",13,fog); v.addSubview(close)
        text("边说，边圈出要改的地方",27,324,26,.semibold,.white)
        text("开启 Codex 语音，把鼠标移到目标屏幕，按 ⌃⌥D。",28,294,14,.regular,fog)
        text("画好后说「看我圈的这里」，等它看完再退出。",28,271,14,.regular,fog)
        let shortcuts = [("⌃ ⌥ D","开关共享"),("⌃ ⌥ C","轮换颜色"),("⌃ ⌥ M","鼠标 / 笔"),("⌃ ⌥ Z","撤销一笔"),("⌃ ⌥ X","清空笔迹"),("⌃ ⌥ S","复制截图")]
        for (i,p) in shortcuts.enumerated(){
            let x = 28+(i%2)*202, y = 223-(i/2)*35
            text(p.0,x,y,14,.medium,accent); text(p.1,x+67,y,14,.medium,.white)
        }
        text("Esc 停止并清空  ·  右键撤销  ·  ⌃⌥W 调粗细",28,115,13,.regular,fog)
        let allowed = CGPreflightScreenCaptureAccess()
        message = text(!connected ? "读图连接失败，请退出应用后重新打开" : hotkeys[0] == nil && !isTest ? "⌃⌥D 已被占用，可从菜单栏启动" : allowed ? "共享期间，Codex 可按需读取当前屏幕与笔迹" : "首次使用需授予「屏幕与系统音频录制」权限",28,87,13,.regular,allowed ? accent:color(0xFFBE75))
        message?.frame.size.width = 399; message?.alignment = .left
        let b = NSButton(title:allowed ? "开始标注    ⌃⌥D" : "授权屏幕录制",target:self,action:allowed ? #selector(toggle):#selector(settings))
        b.isBordered = false; b.wantsLayer = true; b.layer?.backgroundColor = accent.cgColor; b.layer?.cornerRadius = 11
        b.attributedTitle = NSAttributedString(string:b.title,attributes:[.font:NSFont.systemFont(ofSize:14,weight:.semibold),.foregroundColor:dark])
        b.frame = NSRect(x:28,y:24,width:255,height:43); v.addSubview(b)
        let later = NSButton(title:"收起到菜单栏",target:self,action:#selector(dismiss))
        later.isBordered = false; later.attributedTitle = NSAttributedString(string:later.title,attributes:[.foregroundColor:NSColor.white,.font:NSFont.systemFont(ofSize:14)])
        later.frame = NSRect(x:290,y:24,width:135,height:43); v.addSubview(later)
        intro = w; w.center(); if !isTest {w.orderFrontRegardless()}
    }
    @objc func toggle() {
        if active || requestPending {stop(); return}
        guard let s = NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) ?? NSScreen.main,
              let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { welcome(); return }
        dismiss()
        requestPending = true; epoch += 1
        let serial = epoch
        SCShareableContent.getExcludingDesktopWindows(false,onScreenWindowsOnly:false) { content,error in
            DispatchQueue.main.async {
                guard self.epoch == serial else {return}
                self.requestPending = false
                guard let content, let d = content.displays.first(where:{$0.displayID == id}) else {
                    self.welcome(); self.message?.stringValue = "无法读取屏幕，请检查录屏权限后重开 InkScreen"; return
                }
                let exclude = content.applications.filter{$0.processID == getpid()}
                let f = SCContentFilter(display:d,excludingApplications:exclude,exceptingWindows:[])
                f.includeMenuBar = true
                self.begin(s,f)
            }
        }
    }
    func begin(_ s:NSScreen,_ f:SCContentFilter) {
        screen = s; filter = f; active = true; pen = true; session = UUID().uuidString; strokeID = 0
        let level = Int(CGWindowLevelForKey(.screenSaverWindow))
        let window = Glass(s.frame,level:level)
        canvas = Canvas(self,s.frame.size)
        window.contentView = canvas; window.acceptsMouseMovedEvents = true; shield = window
        strip = Strip(self)
        let size = strip.frame.size
        let panel = Glass(NSRect(x:s.visibleFrame.midX-size.width/2,y:s.visibleFrame.minY+20,width:size.width,height:size.height),level:level+1)
        panel.contentView = strip; panel.hasShadow = true; tools = panel
        window.orderFrontRegardless(); panel.orderFrontRegardless(); canvas.cursor.set()
        for i in 1..<keys.count { register(i) }
        updateMenu()
        let ticker = Timer(timeInterval:0.5,repeats:true) { [weak self] _ in self?.capture() }
        timer = ticker; RunLoop.main.add(ticker,forMode:.common)
        capture()
    }
    @objc func switchMode() {
        guard active else {return}
        pen.toggle(); canvas.drawing = false
        shield?.ignoresMouseEvents = !pen
        if pen { shield?.orderFrontRegardless(); canvas.cursor.set() }
        else {
            shield?.orderOut(nil); NSCursor.arrow.set()

        }
        latest = nil; strip.refresh(); updateMenu(); changed()
    }
    func pick(_ i:Int) {
        index = i; prefs.set(i,forKey:"palette"); strip.refresh(); canvas.updateCursor()
    }
    func thickness() {
        weight = (weight+1)%widths.count; prefs.set(weight,forKey:"weight"); strip.refresh(); canvas.updateCursor()
    }
    var pendingMark = false
    func changed() {
        revision += 1; latest = nil; canvas.needsDisplay = true; capture()
    }
    func undo() {
        guard !canvas.strokes.isEmpty else {return}
        pendingMark = false; canvas.drawing = false; canvas.strokes.removeLast(); marked = nil; changed()
    }
    func clearInk() {
        pendingMark = false; canvas.drawing = false; canvas.strokes.removeAll(); marked = nil; changed()
    }
    func stop() {
        epoch += 1; active = false; requestPending = false
        timer?.invalidate(); timer = nil; latest = nil; marked = nil; filter = nil
        pendingMark = false; next = false; busy = false; copying = false; failures = 0; flashUntil = .distantPast
        for i in 1..<keys.count {
            if let ref = hotkeys.removeValue(forKey:i) {UnregisterEventHotKey(ref)}
        }
        shield?.orderOut(nil); tools?.orderOut(nil); canvas = nil; strip = nil; shield = nil; tools = nil; screen = nil
        NSCursor.arrow.set(); updateMenu()
    }
    func flash(_ caption:String) {
        strip?.caption.stringValue = caption; flashUntil = Date().addingTimeInterval(1.2)
    }
    func readFrame(_ command:UInt8) -> (String,Data?) {
        guard active else {return (offline,nil)}
        if command == 0 {
            let mode = pen ? "画笔" : "鼠标"
            return ("正在共享，\(mode)模式 #\(session) #\(strokeID)",nil)
        }
        guard let f = command == 2 ? marked:latest else {
            return (command == 2 ? "还没有可用的标注。":"画面更新中，请稍后重试。",nil)
        }
        if command == 1 && -f.stamp.timeIntervalSinceNow > 3 {return ("画面暂时不可用，请稍后重试。",nil)}
        flash("已读取")
        return ((command == 2 ? "落笔快照。":"当前屏幕。") + f.note,f.data)
    }
    @objc func copyFrame() {
        guard active else {return}
        copying = true; capture()
    }
    func capture() {
        guard active,let f = filter, let s = screen else {return}
        if busy {next = true;return}
        busy = true
        let cfg = SCStreamConfiguration()
        let size = s.frame.size, ratio = min(s.backingScaleFactor,2048/max(size.width,size.height))
        cfg.width = Int(size.width*ratio); cfg.height = Int(size.height*ratio)
        cfg.showsCursor = false; cfg.capturesAudio = false; cfg.ignoreShadowsDisplay = false
        let serial = epoch, rev = revision, time = Date(), strokes = pen ? canvas.strokes : []
        let down = canvas.drawing
        SCScreenshotManager.captureImage(contentFilter:f,configuration:cfg) { raw, error in
            DispatchQueue.global(qos:.userInitiated).async {
                let data = raw.flatMap {render($0,strokes,size)}
                let info = "屏幕 \(Int(size.width))×\(Int(size.height)) 点。共 \(strokes.count) 笔。最后几笔的边界（左上为原点，左、上、右、下）" + strokes.suffix(6).map{$0.summary(size.height)}.joined(separator:" ")
                DispatchQueue.main.async {
                    guard self.epoch == serial,self.active else {return}
                    self.busy = false
                    if let data, rev == self.revision {
                        self.failures = 0
                        let frame = Frame(data:data,stamp:time,info:info,revision:rev)
                        self.latest = frame
                        if !strokes.isEmpty && !down && self.marked?.revision != rev {
                            self.marked = frame
                            if self.pendingMark {self.strokeID += 1; self.pendingMark = false}
                        }
                        self.strip.lamp.textColor = self.connected ? accent : .systemOrange
                        if Date() > self.flashUntil {self.strip.caption.stringValue = self.connected ? (self.pen ? "共享中":"鼠标中") : "仅复制"}
                        if self.copying {
                            self.copying = false
                            let pb = NSPasteboard.general
                            if let image = NSImage(data:data) {
                                pb.clearContents(); pb.writeObjects([image]); self.flash("已复制")
                            }
                        }
                    } else if data == nil {
                        self.failures += 1
                        self.latest = nil; self.strip.lamp.textColor = .systemRed; self.flash("重试中")
                        if self.failures >= 5 {
                            self.stop(); self.welcome(); self.message?.stringValue = "共享已停止，请检查录屏权限并重开 InkScreen"; return
                        }
                    }
                    if self.next {self.next = false; self.capture()}
                }
            }
        }
    }
}
app.setActivationPolicy(.accessory)
app.delegate = ink
app.run()
