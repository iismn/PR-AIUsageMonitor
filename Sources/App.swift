import AppKit
import WebKit
import ServiceManagement

final class IslandPanel: NSPanel {
    override var canBecomeMain: Bool {false}
    override var canBecomeKey: Bool {true}
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let key = event.charactersIgnoringModifiers,
           let action = ["a":"selectAll:","c":"copy:","x":"cut:","v":"paste:","z":"undo:"][key] {
            if NSApp.sendAction(Selector(action),to:nil,from:self) {return true}
        }
        return super.performKeyEquivalent(with:event)
    }
}
@MainActor final class Island: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var window: IslandPanel!
    var web: WKWebView!
    var ready = false
    var jsErrors = [String]()
    #if TESTING
    let testing = CommandLine.arguments.contains("--ui-test")
    #else
    let testing = false
    #endif
    let defaults = UserDefaults.standard
    let recent = Recent()
    var ko: Bool { defaults.object(forKey:"Korean") as? Bool ?? true }
    var local: Any?
    var global: Any?
    var menuOpen = false
    var mode = "dot"
    var row = -1
    var inside = false
    private var hoverRow = -1
    private(set) var rings = [CGRect]()
    var dragging = false
    private var capturedPress = false
    private var lastDragX: CGFloat?
    private var cameraFrame: NSRect = .zero
    private var notchWidth: CGFloat = 185
    private var headerHeight: CGFloat = 32
    private var notchInfo: [String:Double] {
        ["width":Double(notchWidth), "height":cameraFrame.isEmpty && !testing ? 0 : Double(headerHeight)]
    }
    private var displayFrame: NSRect = .zero
    var scale: CGFloat = 1
    var timer: Timer?
    var currencyTimer: Timer?
    let queue = DispatchQueue(label:"TokenDot.usage",qos:.utility)
    private let reader = UsageReader()
    var watching = false
    var collecting = false
    var checking = false
    var asked = false
    var checked = Date.distantPast
    var askingClaude = false
    var claudeChecked = Date.distantPast
    var lastScan = Date.distantPast
    private var poll: Timer?
    private var targetScreen: NSScreen {
        if let n = defaults.object(forKey:"TopScreen") as? NSNumber, let s = NSScreen.screens.first(where:{$0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber == n}) {return s}
        return NSScreen.screens.first(where: { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {return false}
            return CGDisplayIsBuiltin(number.uint32Value) != 0 && screen.safeAreaInsets.top > 0
        }) ?? NSScreen.screens[0]
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let config = WKWebViewConfiguration()
        // A floating nonactivating panel often stays outside the foreground app.
        config.preferences.inactiveSchedulingPolicy = .none
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.userContentController.add(self,name:"dot")
        web = WKWebView(frame:NSRect(x:0,y:0,width:400,height:592),configuration:config)
        web.setValue(false,forKey:"drawsBackground")
        web.underPageBackgroundColor = .clear
        web.navigationDelegate = self
        web.allowsMagnification = false
        window = IslandPanel(contentRect:web.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.contentView = web
        window.title = "TokenDot"
        window.isOpaque = false
        window.hasShadow = false
        window.backgroundColor = .clear
        window.isFloatingPanel = true
        window.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        window.hidesOnDeactivate = false
        window.isMovable = false
        window.acceptsMouseMovedEvents = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        window.ignoresMouseEvents = true
        if testing {
            // Leave a small, nearly invisible strip on screen so WebKit advances its display link.
            let frame = NSScreen.screens[0].frame
            window.setFrameOrigin(NSPoint(x:frame.maxX-3,y:frame.minY+20))
            window.alphaValue = 0.02
            window.orderFrontRegardless()
        }else{
            place()
            let mask:NSEvent.EventTypeMask = [.mouseMoved,.leftMouseDown,.rightMouseDown,.leftMouseUp,.rightMouseUp,.otherMouseDown,.scrollWheel,.leftMouseDragged]
            global = NSEvent.addGlobalMonitorForEvents(matching:mask){[weak self] event in self?.track(event)}
            local = NSEvent.addLocalMonitorForEvents(matching:mask.union(.keyDown)){[weak self] event in
                guard let self,!self.menuOpen else {return event}
                if event.type == .keyDown && event.keyCode == 53 {
                    if self.capturedPress {self.cancelPress()} else {self.run("TokenDot.fold()")}
                    return nil
                }
                if event.type == .rightMouseDown && event.window === self.window {
                    self.menu()
                    return nil
                }
                if self.capturedPress && (event.type == .leftMouseUp || event.type == .leftMouseDragged) {
                    self.track(event)
                    return nil
                }
                if event.type == .leftMouseDown,event.window === self.window {
                    let x=(event.locationInWindow.x-self.window.frame.width/2)/self.scale
                    let y=(self.window.frame.height-event.locationInWindow.y)/self.scale-self.contentOffset
                    // Handle the first click in the menu bar even when WebKit is inactive.
                    if self.mode == "rail",Self.headerControl(x:x,y:y,height:self.headerHeight,
                            notchWidth:self.notchWidth,hasCamera:!self.cameraFrame.isEmpty) {
                        if x<0 {self.fold()} else {self.settings()}
                        return nil
                    }
                    if let index=Self.button(x:x,y:y,mode:self.mode,notchWidth:self.notchWidth){
                        self.capturedPress=true
                        self.dragging=true
                        self.lastDragX=index<0 ? nil:x
                        self.run("TokenDot.beginPress(\(index),\(x))")
                        return nil
                    }
                }
                self.track(event)
                return event
            }
            // Handle screen or space changes even if the mouse is stationary.
            poll = Timer.scheduledTimer(withTimeInterval:0.09,repeats:true){[weak self] _ in
                MainActor.assumeIsolated {self?.track(nil)}
            }
            poll?.tolerance = 0.015
            currencyTimer=Timer.scheduledTimer(withTimeInterval:21600,repeats:true){[weak self] _ in
                MainActor.assumeIsolated {self?.currency()}
            }
        }
        load()
        #if TESTING
        if testing {UITests.run(self)}
        #endif
    }
    func currency(){
        Task { @MainActor in
            if let rate=await ReferenceRate.refresh() {
                self.call("updateRate",["day":rate.day,"won":rate.won])
            }
        }
    }
    func load(){
        ready = false
        let root = Bundle.main.resourceURL!.appendingPathComponent("Web")
        web.loadFileURL(root.appendingPathComponent("index.html"),allowingReadAccessTo:root)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        capturedPress=false;dragging=false;lastDragX=nil
        mode = "dot";row = -1;inside = false;hoverRow = -1;window.ignoresMouseEvents = true
        load()
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy)->Void) {
        let url = navigationAction.request.url
        let index = Bundle.main.resourceURL?.appendingPathComponent("Web/index.html")
        decisionHandler(url?.standardizedFileURL==index?.standardizedFileURL ? .allow:.cancel)
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if !testing,window != nil,!NSScreen.screens.isEmpty {place()}
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if ready && !testing {run("TokenDot.openRail()")}
        return false
    }
    static func camera(on frame:CGRect, left:CGRect?, right:CGRect?, inset:CGFloat) -> CGRect {
        guard let left, let right, inset > 0, right.minX > left.maxX else {return .zero}
        return CGRect(x:left.maxX, y:frame.maxY-inset, width:right.minX-left.maxX, height:inset)
    }
    // The pointer can reach the exact top edge (excluded by CGRect.contains).
    static func overCamera(_ p:CGPoint, _ camera:CGRect) -> Bool {
        !camera.isEmpty && p.x >= camera.minX && p.x < camera.maxX &&
        p.y >= camera.minY && p.y <= camera.maxY
    }
    func place(){
        let screen = targetScreen
        displayFrame = screen.frame
        cameraFrame = Self.camera(on:displayFrame, left:screen.auxiliaryTopLeftArea,
                                  right:screen.auxiliaryTopRightArea, inset:screen.safeAreaInsets.top)
        let top = cameraFrame.isEmpty ? screen.visibleFrame.maxY : displayFrame.maxY
        let center = cameraFrame.isEmpty ? displayFrame.midX : cameraFrame.midX
        scale = min(1,(top-displayFrame.minY-8)/592,(displayFrame.width-12)/400)
        let width = 400*scale, height = 592*scale
        notchWidth = cameraFrame.isEmpty ? 110 : cameraFrame.width/scale
        headerHeight = cameraFrame.isEmpty ? 28 : cameraFrame.height/scale
        window.setFrame(NSRect(x:center-width/2,y:top-height,width:width,height:height),display:true)
        if ready {call("notch",notchInfo)}
        track(nil)
    }
    // y=0 is the bottom of the physical cutout. A screen without a camera
    // shows a small handle instead, aligned just below its menu bar.
    private var contentOffset: CGFloat { mode == "dot" && cameraFrame.isEmpty ? 0 : headerHeight }
    private static let railHeight: CGFloat = 84
    private static let slot: CGFloat = 76
    private static let railStart: CGFloat = -1.5 * slot
    private static let cardHeight: CGFloat = 112
    static func halfWidth(_ notchWidth:CGFloat) -> CGFloat {
        max(132,notchWidth/2+36)
    }
    static func hits(x:CGFloat,y:CGFloat,mode:String,row:Int,notchWidth:CGFloat) -> Bool {
        guard y >= 0 else {return false}
        if mode == "dot" {return abs(x) <= notchWidth/2 && y <= 7}
        let settings = mode == "settings"
        let half:CGFloat = settings ? 171 : halfWidth(notchWidth)
        let height:CGFloat = settings ? 448 : railHeight + (row >= 0 ? cardHeight : 0)
        let radius:CGFloat = settings ? 24:20
        let dx = abs(x)-half
        guard y <= height, dx <= 0 else {return false}
        if dx > -radius && y > height-radius {return hypot(radius+dx,y-height+radius) <= radius}
        return true
    }
    static func headerHit(x:CGFloat,y:CGFloat,height:CGFloat,mode:String,notchWidth:CGFloat) -> Bool {
        guard mode != "dot", y < 0, y >= -height else {return false}
        let dx=abs(x)-(mode == "settings" ? 171:halfWidth(notchWidth))
        let top=y+height
        return dx<=0 || (dx<=8 && top<=8 && hypot(8-dx,8-top)>=8)
    }
    static func headerControl(x:CGFloat,y:CGFloat,height:CGFloat,notchWidth:CGFloat,hasCamera:Bool) -> Bool {
        let half = halfWidth(notchWidth)
        let start = hasCamera ? notchWidth/2 : half-40
        return y >= -height && y < 0 && abs(x) >= start && abs(x) <= half
    }
    static func keepsOpen(x:CGFloat,y:CGFloat,mode:String,row:Int,notchWidth:CGFloat) -> Bool {
        guard mode == "rail", y >= 0 else {return false}
        return abs(x) <= halfWidth(notchWidth)+12 && y <= railHeight+(row >= 0 ? cardHeight : 0)+12
    }
    static func hover(x:CGFloat,y:CGFloat,mode:String,rings:[CGRect]) -> Int {
        guard mode=="rail" else {return -1}
        return rings.firstIndex { ring in
            hypot(x-ring.midX,y-ring.midY) <= ring.width/2
        } ?? -1
    }
    static func button(x:CGFloat,y:CGFloat,mode:String,notchWidth:CGFloat)->Int? {
        guard hits(x:x,y:y,mode:mode,row:-1,notchWidth:notchWidth) else {return nil}
        if mode == "dot" {return -1}
        guard mode == "rail",x >= railStart,x < railStart+3*slot,y < railHeight else{return nil}
        return Int((x-railStart)/slot)
    }
    private func cancelPress(){
        guard capturedPress else {return}
        capturedPress=false
        dragging=false
        lastDragX=nil
        run("TokenDot.endPress(0,true)")
    }
    func track(_ event:NSEvent?) {
        guard ready,!testing,!menuOpen else {return}
        // Local events, global events and the fallback timer sample the same
        // position. Ignore stale move coordinates queued during a window change.
        let p = NSEvent.mouseLocation
        let inCamera = Self.overCamera(p,cameraFrame)
        let onDisplay = p.x >= displayFrame.minX && p.x < displayFrame.maxX &&
                        p.y >= displayFrame.minY && p.y <= displayFrame.maxY
        let x = (p.x-window.frame.midX)/scale
        let y = (window.frame.maxY-p.y)/scale-contentOffset
        // Route a captured press through release even when the cursor moves
        // outside the non-activating panel. The timer covers a missed mouse-up.
        if capturedPress {
            let released = event?.type == .leftMouseUp || (event==nil && NSEvent.pressedMouseButtons & 1 == 0)
            if !released {
                if let lastDragX,abs(x-lastDragX)>0.1 {
                    self.lastDragX=x
                    run("TokenDot.movePress(\(x))")
                }
                return
            }
            capturedPress=false
            dragging=false
            if lastDragX != nil {
                let cancel = !onDisplay || abs(x)>Self.halfWidth(notchWidth)+32 || y<0 || y>Self.railHeight+50
                run("TokenDot.endPress(\(x),\(cancel))")
                lastDragX=nil
                hoverRow = -1
            }
        }
        let body = Self.hits(x:x,y:y,mode:mode,row:row,notchWidth:notchWidth)
        let header = Self.headerHit(x:x,y:y,height:headerHeight,mode:mode,notchWidth:notchWidth)
        // The hidden state on a MacBook is fully click-through. Keep a narrow
        // approach zone beneath the camera for a pointer moving up to the lens.
        let approach = mode == "dot" && !cameraFrame.isEmpty && body
        let hit = onDisplay && !inCamera && !approach && (body || header)
        if event?.type == .leftMouseDown && hit && event?.window === window {dragging = true}
        if event?.type == .leftMouseUp || NSEvent.pressedMouseButtons & 1 == 0 {dragging = false}
        if event?.type == .leftMouseDown || event?.type == .rightMouseDown || event?.type == .otherMouseDown {
            if !hit && !inCamera && mode != "dot" {run("TokenDot.fold()")}
        }
        let capture = hit || dragging
        if window.ignoresMouseEvents == capture { window.ignoresMouseEvents = !capture }
        let active = onDisplay && (inCamera || approach || capture || (inside && Self.keepsOpen(x:x,y:y,mode:mode,row:row,notchWidth:notchWidth)))
        let index = !active || dragging ? -1 : Self.hover(x:x,y:y,mode:mode,rings:rings)
        if inside != active || hoverRow != index {
            inside = active
            hoverRow = index
            run("TokenDot.pointer(\(active),\(index))")
        }
    }
    func applicationWillTerminate(_ notification:Notification){
        if let local {NSEvent.removeMonitor(local)}
        if let global {NSEvent.removeMonitor(global)}
        poll?.invalidate()
        timer?.invalidate()
    }
    func run(_ js:String) {
        web.evaluateJavaScript(js){[weak self] _,err in
            if let err, self?.testing == true {self?.jsErrors.append(err.localizedDescription)}
        }
    }
    func call(_ function:String, _ object:Any, completion:(()->Void)? = nil) {
        web.callAsyncJavaScript("TokenDot."+function+"(value)",arguments:["value":object],in:nil,in:.page){[weak self] outcome in
            if case .failure(let err) = outcome {
                if self?.testing == true { self?.jsErrors.append(err.localizedDescription) }
                return
            }
            completion?()
        }
    }
    func userContentController(_ userContentController: WKUserContentController,didReceive message:WKScriptMessage) {
        guard message.frameInfo.isMainFrame,let data = message.body as? [String:Any],let op = data["op"] as? String else {return}
        switch op {
        case "ready":
            let prefs:Any = testing ? [:] : (defaults.dictionary(forKey:"Preferences") ?? [:])
            let rate=testing ? ReferenceRate.seed : ReferenceRate.current
            var info:[String:Any] = ["reference":["day":rate.day,"won":rate.won] as [String:Any],"ko":!testing && ko,"prefs":prefs,"reduce":!testing && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,"preview":testing,"notch":notchInfo]
            if !testing, (defaults.dictionary(forKey:"Preferences")?["source"] as? Int ?? 2)==2 {
                info.merge(recent.load()){ existing,_ in existing }
            }
            call("start",info){ [weak self] in
                guard let self else {return}
                self.ready = true
                if !self.testing { self.window.orderFrontRegardless();self.track(nil);self.currency() }
            }
        case "rings":
            guard let circles=data["rings"] as? [[NSNumber]], circles.count==3,
                  circles.allSatisfy({ $0.count==3 }) else {return}
            rings=circles.map {
                let x=CGFloat($0[0].doubleValue), y=CGFloat($0[1].doubleValue), r=CGFloat($0[2].doubleValue)
                return CGRect(x:x-r,y:y-r,width:r*2,height:r*2)
            }
            track(nil)
        case "layout":
            let last = mode
            mode = data["mode"] as? String ?? "dot"
            row = data["row"] as? Int ?? -1
            guard !testing else {return}
            if last=="rail" && mode != "rail" {cancelPress()}
            if last == "dot" && mode != last && watching && -lastScan.timeIntervalSinceNow>3 {refresh()}
            if mode == "settings" && last != mode {
                window.makeKeyAndOrderFront(nil)
                window.makeFirstResponder(web)
            } else if last=="settings" && mode != last {
                window.resignKey()
            }
            track(nil)
        case "save":
            if !testing,let p = data["prefs"] as? [String:Any], PropertyListSerialization.propertyList(p,isValidFor:.binary) {
                defaults.set(p,forKey:"Preferences")
                if p["source"] as? Int != 2 {recent.clearAll()}
            }
        case "menu": if !testing { menu() }

        case "watch": if !testing {watch(data["enabled"] as? Bool ?? false)}
        case "refresh": if !testing && watching {refresh();checkAGY(force:true);checkClaude(force:true)}
        case "error": if testing {jsErrors.append((data["error"] as? String ?? "Error")+" @ "+String(describing:data["line"]))}
        default:break
        }
    }
    func watch(_ enabled:Bool){
        guard watching != enabled else {return}
        watching = enabled
        timer?.invalidate()
        timer = nil
        if enabled {
            refresh()
            timer = Timer.scheduledTimer(withTimeInterval:10,repeats:true){[weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else {return}
                    if self.mode != "dot" || -self.lastScan.timeIntervalSinceNow>=25 {self.refresh()}
                }
            }
            timer?.tolerance = 1
        }
    }
    func refresh(){
        guard !collecting,watching else {return}
        checkAGY()
        checkClaude()
        collecting = true
        lastScan=Date()
        let source = reader
        queue.async { [weak self] in
            let report = source.collect()
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.collecting = false
                if self.watching,self.reader === source,
                   let data = try? JSONEncoder().encode(report),let obj = try? JSONSerialization.jsonObject(with:data) {
                    if (self.defaults.dictionary(forKey:"Preferences")?["source"] as? Int ?? 2)==2 {
                        self.recent.save(feed:report)
                    }
                    self.call("receive",obj)
                } else if self.watching { self.refresh() }
            }
        }
    }
    func checkClaude(force:Bool=false){
        // Each run costs a few CPU seconds. Ask about once a minute while the
        // widget is open, and every five minutes while it is folded.
        let pause:TimeInterval = mode == "dot" ? 290:50
        guard !askingClaude,watching,force || -claudeChecked.timeIntervalSinceNow>pause else {return}
        askingClaude=true
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let limits=Quota.fetchClaude()
            if !limits.isEmpty {try? Quota.storeClaude(limits)}
            DispatchQueue.main.async { [weak self] in
                guard let self else{return}
                self.askingClaude=false
                self.claudeChecked=Date()
                if !limits.isEmpty {self.refresh()}
            }
        }
    }
    func checkAGY(force:Bool=false){
        // `checked` is set when the fetch ends and scans come every ~30 s, so a
        // 50 s threshold lands the next fetch on the scan about 60 s later.
        guard !checking,watching,force || -checked.timeIntervalSinceNow>50 else {return}
        checking=true
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let limits=Quota.fetchAGY()
            DispatchQueue.main.async { [weak self] in
                guard let self else{return}
                self.checking=false
                if self.watching,let data=try? JSONEncoder().encode(limits),let obj=try? JSONSerialization.jsonObject(with:data) {
                    if (self.defaults.dictionary(forKey:"Preferences")?["source"] as? Int ?? 2)==2 {
                        self.recent.save(quotas:limits)
                    }
                    self.checked=Date()
                    self.call("agy",obj)
                }
            }
        }
    }
    @objc func claude(){
        guard !asked else{return}
        asked=true
        defer {asked=false}
        let link=ClaudeLink()
        let enabled = !link.installed
        let alert=NSAlert()
        alert.messageText=ko ? (enabled ? "Claude Code 한도 연동":"Claude Code 연동 해제") : (enabled ? "Connect Claude Code":"Disconnect Claude Code")
        alert.informativeText=ko ? (enabled ? "Claude Code의 상태 표시줄에 TokenDot을 연결하고 5시간·주간 잔여 한도를 표시합니다. 다음 세션부터 적용됩니다. 기존 상태 표시줄은 덮어쓰지 않습니다." : "Claude Code 설정에서 TokenDot 상태 표시줄만 제거합니다.") : (enabled ? "Use TokenDot as the Claude Code status line for 5-hour and weekly quotas starting next session. Existing status lines will be preserved." : "Remove the TokenDot status line from Claude Code settings.")
        alert.addButton(withTitle:ko ? (enabled ? "연동":"연동 해제"):(enabled ? "Connect":"Disconnect"))
        alert.addButton(withTitle:ko ? "취소":"Cancel")
        alert.window.level = .popUpMenu
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        do {try link.set(enabled)}
        catch {
            let issue=NSAlert()
            issue.messageText=ko ? "Claude Code 설정을 변경하지 못했습니다":"Claude Code settings were not changed"
            issue.informativeText=ko ? "기존 상태 표시줄이나 설정 파일의 권한을 확인하세요.":"Check your existing status line and file permissions."
            issue.window.level = .popUpMenu
            issue.runModal()
        }
    }
    func menu(){
        guard !menuOpen else {return}
        cancelPress()
        menuOpen = true
        let menu = NSMenu()
        func add(_ label:String, _ action:Selector) -> NSMenuItem {
            let item = NSMenuItem(title:label,action:action,keyEquivalent:"")
            item.target = self;menu.addItem(item);return item
        }
        _ = add(ko ? "TokenDot 설정…":"TokenDot Settings…",#selector(settings))
        _ = add(ko ? "접기":"Collapse",#selector(fold))
        menu.addItem(.separator())
        _ = add(ko ? "English":"한국어",#selector(language))
        if NSScreen.screens.count>1 {
            let item = NSMenuItem(title:ko ? "디스플레이":"Display",action:nil,keyEquivalent:"")
            let submenu = NSMenu()
            for (i,screen) in NSScreen.screens.enumerated(){
                let child = NSMenuItem(title:"\(i+1) · \(screen.localizedName)",action:#selector(changeScreen(_:)),keyEquivalent:"")
                child.target = self;child.tag = i;child.state = screen == targetScreen ? .on:.off
                submenu.addItem(child)
            }
            item.submenu = submenu;menu.addItem(item)
        }
        _ = add(ClaudeLink().installed ? (ko ? "Claude Code 연동 해제…":"Disconnect Claude Code…"):(ko ? "Claude Code 한도 연동…":"Connect Claude Code…"),#selector(claude))
        let login = add(ko ? "로그인 시 열기":"Open at Login",#selector(login))
        login.state = SMAppService.mainApp.status == .enabled ? .on:.off
        menu.addItem(.separator())
        _ = add(ko ? "TokenDot 종료":"Quit TokenDot",#selector(quit))
        menu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
        menuOpen = false
        track(nil)
    }
    @objc func login(){
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled {try service.unregister()}
            else {
                if service.status != .requiresApproval {try service.register()}
                if service.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
            }
        }catch{NSAlert(error:error).runModal()}
    }
    @objc func settings(){if mode != "settings" {run("TokenDot.settings()")}}
    @objc func fold(){run("TokenDot.fold()")}
    @objc func language(){defaults.set(!ko,forKey:"Korean");call("language",ko)}
    @objc func changeScreen(_ item:NSMenuItem){
        guard NSScreen.screens.indices.contains(item.tag) else {return}
        defaults.set(NSScreen.screens[item.tag].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")],forKey:"TopScreen")
        place();fold()
    }
    @objc func quit(){NSApp.terminate(nil)}
}

@main enum Launch {
    @MainActor static func main(){
        if CommandLine.arguments.contains("--claude-status"){
            if let label=try? Quota.saveClaude(FileHandle.standardInput.readDataToEndOfFile(),home:FileManager.default.homeDirectoryForCurrentUser){print(label)}
            return
        }
        let app = NSApplication.shared
        let delegate = Island()
        if !delegate.testing,let id = Bundle.main.bundleIdentifier,
           let running = NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{$0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated}){
            NSWorkspace.shared.openApplication(at:running.bundleURL!,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
            return
        }
        app.delegate = delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
