import Cocoa
import CoreGraphics

// We only need geometry and stacking order. No screen capture, event taps,
// window titles or accessibility permissions.
enum Desktop {
    static func ledges() -> [Ledge] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID)
            as? [[String:Any]] else { return [] }
        return list.compactMap { item in
            guard let layer = item[kCGWindowLayer as String] as? Int, layer == 0,
                  let id = item[kCGWindowNumber as String] as? Int,
                  let box = item[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation:box as CFDictionary),
                  frame.width >= 124, frame.height >= 66,
                  (item[kCGWindowAlpha as String] as? Double ?? 1) > 0.05
            else { return nil }
            return Ledge(id:id,frame:frame)
        }
    }
}
private class PassThrough: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    init(screen: NSScreen, level: NSWindow.Level, content: NSView) {
        super.init(contentRect:screen.frame, styleMask:.borderless, backing:.buffered, defer:false)
        self.level = level
        isOpaque = false
        hasShadow = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        backgroundColor = .clear
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        contentView = content
        setFrame(screen.frame,display:false)
    }
}

private final class WeatherView: NSView {
    var weather: Weather!
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(bounds)
        weather.drawSky(c)
        weather.drawDetails(c)
    }
}
private final class NightView: NSView {
    var asset: CGImage!
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.cover(asset,in:bounds)
    }
}

final class ScreenScene {
    let weather: Weather
    let frame: CGRect
    private let sky: PassThrough
    private let wallpaper: PassThrough
    private let canvas: WeatherView
    private var localWindows: [Ledge] = []

    init(screen:NSScreen, primaryHeight:CGFloat, art:WinterArt) {
        frame = CGRect(x:screen.frame.minX,y:primaryHeight-screen.frame.maxY,
                       width:screen.frame.width,height:screen.frame.height)
        weather = Weather(art:art,seed:UInt64.random(in:1...UInt64.max))
        let rect = CGRect(origin:.zero,size:frame.size)
        canvas = WeatherView(frame:rect)
        canvas.weather = weather
        canvas.wantsLayer = true
        canvas.layerContentsRedrawPolicy = .onSetNeedsDisplay
        sky = PassThrough(screen:screen,level:.init(rawValue:NSWindow.Level.floating.rawValue+1),content:canvas)
        let night = NightView(frame:rect)
        night.asset = art.wallpaper
        wallpaper = PassThrough(screen:screen,level:.init(rawValue:Int(CGWindowLevelForKey(.desktopWindow))+1),content:night)
    }
    func display(active:Bool,night:Bool) {
        if active && night { wallpaper.orderFrontRegardless() }
        else { wallpaper.orderOut(nil) }
        if active { sky.orderFrontRegardless() }
        else { sky.orderOut(nil) }
    }
    func sync(_ windows: [Ledge]) {
        localWindows = windows.filter { $0.frame.intersects(frame) }.map {
            Ledge(id:$0.id,frame:$0.frame.offsetBy(dx:-frame.minX,dy:-frame.minY))
        }
    }
    func advance(_ dt: CGFloat, mouse: CGPoint) {
        let pointer = frame.contains(mouse) ? CGPoint(x:mouse.x-frame.minX,y:mouse.y-frame.minY) : nil
        weather.tick(dt:dt,bounds:CGRect(origin:.zero,size:frame.size),ledges:localWindows,pointer:pointer)
        canvas.needsDisplay = true
    }
    var transparentAndVisible:Bool {
        sky.ignoresMouseEvents && sky.isVisible && wallpaper.ignoresMouseEvents && !sky.canBecomeKey
    }
    func close() {
        sky.orderOut(nil)
        wallpaper.orderOut(nil)
    }
}

// A draggable clock gives the snow a place to land even on an empty desktop.
private final class ClockFace: NSView {
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with:event)
    }
    private func text(_ value:String,_ box:NSRect,_ font:NSFont,_ color:NSColor) {
        let attrs:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
        let s = value as NSString, size = s.size(withAttributes:attrs)
        s.draw(at:NSPoint(x:box.midX-size.width/2,y:box.midY-size.height/2),withAttributes:attrs)
    }
    override func draw(_ dirtyRect: NSRect) {
        let now = Date()
        let cal = Calendar.current
        let date = cal.dateComponents([.hour,.minute,.month,.day,.weekday],from:now)
        let base = NSBezierPath(roundedRect:bounds,xRadius:16,yRadius:16)
        NSGradient(starting:NSColor(srgbRed:0.125,green:0.135,blue:0.17,alpha:1),
                   ending:NSColor(srgbRed:0.066,green:0.07,blue:0.094,alpha:1))?.draw(in:base,angle:90)
        text("Frostlet",NSRect(x:0,y:7,width:bounds.width,height:26),.systemFont(ofSize:13,weight:.semibold),NSColor(white:0.74,alpha:1))
        let font = NSFont.monospacedDigitSystemFont(ofSize:98,weight:.semibold)
        for (i,number) in [date.hour ?? 0, date.minute ?? 0].enumerated() {
            let box = NSRect(x:22+CGFloat(i)*186,y:47,width:156,height:133)
            let bg = NSBezierPath(roundedRect:box,xRadius:13,yRadius:13)
            NSGradient(starting:NSColor(white:0.24,alpha:1),ending:NSColor(white:0.16,alpha:1))?.draw(in:bg,angle:90)
            text(String(format:"%02d",number),box,font,.white)
            NSColor(white:0.02,alpha:0.37).setFill()
            NSRect(x:box.minX,y:box.midY,width:box.width,height:1.5).fill()
        }
        NSColor(white:0.94,alpha:1).setFill()
        for y in [96.0,123.0] { NSBezierPath(ovalIn:NSRect(x:189,y:y,width:8,height:8)).fill() }
        let weekdays = ["日","一","二","三","四","五","六"]
        let line = "\(date.month ?? 1)月\(date.day ?? 1)日    星期\(weekdays[(date.weekday ?? 1)-1])"
        text(line,NSRect(x:0,y:184,width:bounds.width,height:45),.systemFont(ofSize:15,weight:.medium),NSColor(white:0.87,alpha:1))
    }
}
final class ClockWindow: NSPanel {
    init(on screen:NSScreen) {
        let f = screen.visibleFrame
        let rect = NSRect(x:f.midX-193,y:f.midY-114,width:386,height:230)
        super.init(contentRect:rect,styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView,.nonactivatingPanel],backing:.buffered,defer:false)
        title = "Frostlet"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isFloatingPanel = false
        isMovableByWindowBackground = true
        level = .normal
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        contentView = ClockFace(frame:NSRect(origin:.zero,size:rect.size))
        appearance = NSAppearance(named:.darkAqua)
        collectionBehavior = [.moveToActiveSpace]
        animationBehavior = .none
    }
    func reveal() {
        if isMiniaturized { deminiaturize(nil) }
        orderFrontRegardless()
        contentView?.needsDisplay = true
    }
}
