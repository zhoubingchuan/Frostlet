import Cocoa

final class Frostlet: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var art: WinterArt!
    private var scenes: [ScreenScene] = []
    private var status: NSStatusItem!
    private var clock: ClockWindow?
    private var timer: Timer?
    private var lastTick: TimeInterval = 0
    private var nextCheck: TimeInterval = 0
    private var lastMinute = -1
    private var primaryHeight: CGFloat = 0
    private var paused = false
    private let preferences = UserDefaults.standard
    private var smoke = CommandLine.arguments.contains("--smoke")
    private var liveFrames = 0
    private var foundOwnClock = false
    private var confirmsMotion = false
    private var verifiesRemoval = false
    private var ghostVisible = false
    private var baseline: CGFloat?
    private var clockID = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        preferences.register(defaults:["night":true,"lights":true,"ghost":true,"over":false,"density":1.0])
        art = WinterArt(folder:Bundle.main.resourceURL!)
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName:"snowflake",accessibilityDescription:"Frostlet") {
            icon.isTemplate = true
            status.button?.image = icon
        } else { status.button?.title = "❄" }
        status.button?.toolTip = "Frostlet · 桌面飘雪"
        status.menu = makeMenu()
        NotificationCenter.default.addObserver(self,selector:#selector(rebuild),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self,selector:#selector(rebuild),name:NSWorkspace.screensDidWakeNotification,object:nil)
        nc.addObserver(self,selector:#selector(reset),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        rebuild()
        if smoke || !preferences.bool(forKey:"hasLaunched") {
            showClock()
            if !smoke { preferences.set(true,forKey:"hasLaunched") }
        }
        runTimer()
        if smoke { runProbe() }
    }
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        func add(_ title: String, _ command: Selector, _ key:String = "", _ id:String = "") {
            let item = NSMenuItem(title:title,action:command,keyEquivalent:key)
            item.target = self
            item.representedObject = id
            menu.addItem(item)
        }
        menu.addItem(withTitle:"Frostlet  ·  窗台上的雪",action:nil,keyEquivalent:"")
        add("暂停飘雪",#selector(toggle),"p","pause")
        add("显示桌面时钟",#selector(showClock),"t")
        add("召唤小幽灵",#selector(summon),"g")
        add("重新铺雪",#selector(reset),"r")
        menu.addItem(.separator())
        for (name,n) in [("小雪",0.45),("大雪",1.0),("暴雪",1.85)] {
            add(name,#selector(change(_:)),"","density-\(n)")
        }
        menu.addItem(.separator())
        for (name,key) in [("雪夜背景","night"),("窗沿彩灯","lights"),("举牌小幽灵","ghost"),("雪花飘过窗口前方","over")] {
            add(name,#selector(change(_:)),"",key)
        }
        menu.addItem(.separator())
        add("退出 Frostlet",#selector(quit),"q")
        return menu
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            guard let id = item.representedObject as? String, !id.isEmpty else { continue }
            if id == "pause" { item.title = paused ? "继续飘雪" : "暂停飘雪"; continue }
            let on: Bool
            if id.hasPrefix("density-") { on = id == "density-\(preferences.double(forKey:"density"))" }
            else { on = preferences.bool(forKey:id) }
            item.state = on ? .on : .off
        }
    }
    @objc private func change(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        if id.hasPrefix("density-") {
            preferences.set(Double(id.dropFirst(8)) ?? 1,forKey:"density")
        } else { preferences.set(!preferences.bool(forKey:id),forKey:id) }
        paused = false
        refresh()
        runTimer()
    }
    @objc private func showClock() {
        guard let screen = NSScreen.main else { return }
        if clock == nil || clock?.screen == nil { clock = ClockWindow(on:screen) }
        clock?.reveal()
        clockID = clock?.windowNumber ?? -1
        nextCheck = 0
    }
    @objc private func summon() {
        if paused { toggle() }
        preferences.set(true,forKey:"ghost")
        if scenes.allSatisfy({ $0.weather.mascotAnchor == nil }) { showClock() }
        scenes.forEach { $0.weather.recall() }
        nextCheck = 0
    }
    @objc private func toggle() {
        paused.toggle()
        refresh()
        runTimer()
    }
    @objc private func reset() {
        nextCheck = 0
        scenes.forEach { $0.weather.freshSnow() }
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func rebuild() {
        scenes.forEach { $0.close() }
        let screens = NSScreen.screens
        primaryHeight = screens.first?.frame.height ?? 0
        scenes = screens.map { ScreenScene(screen:$0,primaryHeight:primaryHeight,art:art) }
        refresh()
        nextCheck = 0
    }
    private func refresh() {
        for scene in scenes {
            scene.weather.density = preferences.double(forKey:"density")
            scene.weather.lights = preferences.bool(forKey:"lights")
            scene.weather.enabledGhost = preferences.bool(forKey:"ghost")
            scene.weather.snowOnWindows = preferences.bool(forKey:"over")
            scene.display(active:!paused,night:preferences.bool(forKey:"night"))
        }
    }
    private func runTimer() {
        timer?.invalidate()
        let interval = paused ? 1 : 1.0/30
        lastTick = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval:interval,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        t.tolerance = min(0.003,interval*0.1)
        RunLoop.main.add(t,forMode:.common)
        timer = t
    }
    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let minute = Int(Date().timeIntervalSince1970/60)
        if lastMinute != minute { clock?.contentView?.needsDisplay = true; lastMinute = minute }
        if paused { return }
        let dt = now-lastTick
        lastTick = now
        if now >= nextCheck {
            let ledges = Desktop.ledges()
            for scene in scenes { scene.sync(ledges) }
            if smoke {
                if let win = ledges.first(where:{ $0.id == clockID }) {
                    foundOwnClock = true
                    if let start = baseline { confirmsMotion = confirmsMotion || abs(win.frame.minX-start) > 30 }
                    else { baseline = win.frame.minX }
                } else if foundOwnClock { verifiesRemoval = true }
            }
            nextCheck = now + (NSEvent.pressedMouseButtons == 0 ? 0.095 : 0.023)
        }
        let p = NSEvent.mouseLocation
        for scene in scenes {
            scene.advance(dt,mouse:CGPoint(x:p.x,y:primaryHeight-p.y))
        }
        if smoke {
            liveFrames += 1
            ghostVisible = ghostVisible || scenes.contains { $0.weather.mascotAnchor != nil }
        }
    }
    private func runProbe() {
        DispatchQueue.main.asyncAfter(deadline:.now()+1.0) { [self] in
            guard let w = clock else { return }
            w.setFrameOrigin(NSPoint(x:w.frame.minX+60,y:w.frame.minY-15))
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+1.6) { [self] in clock?.orderOut(nil) }
        DispatchQueue.main.asyncAfter(deadline:.now()+2.2) { [self] in
            let pass = !scenes.isEmpty && scenes.allSatisfy { $0.transparentAndVisible }
            print("frames=\(liveFrames) transparent=\(pass) ownClock=\(foundOwnClock) tracked=\(confirmsMotion) removal=\(verifiesRemoval) ghost=\(ghostVisible)")
            fflush(stdout)
            quit()
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        scenes.forEach { $0.close() }
        clock?.orderOut(nil)
    }
}
let app = NSApplication.shared
let delegate = Frostlet()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
