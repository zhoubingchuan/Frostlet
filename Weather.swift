import Cocoa
import ImageIO

// The simulation uses screen points, with the origin at the upper left.
struct Ledge {
    let id: Int
    var frame: CGRect
}
struct WinterArt {
    let ghost, sign, wallpaper: CGImage
    init(folder: URL) {
        func read(_ name: String) -> CGImage {
            let file = folder.appendingPathComponent(name)
            guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
            else { fatalError("Missing asset: \(name)") }
            return img
        }
        ghost = read("ghost.png")
        sign = read("sign.png")
        wallpaper = read("winter.jpg")
    }
}
extension CGContext {
    func picture(_ image: CGImage, in rect: CGRect) {
        saveGState()
        translateBy(x: rect.minX, y: rect.maxY)
        scaleBy(x: 1, y: -1)
        draw(image, in: CGRect(origin: .zero, size: rect.size))
        restoreGState()
    }
    func cover(_ image: CGImage, in rect: CGRect, position: CGFloat = 0.5) {
        let scale = max(rect.width / CGFloat(image.width), rect.height / CGFloat(image.height))
        let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
        saveGState()
        clip(to: rect)
        picture(image, in: CGRect(x: rect.minX + (rect.width - w) * position, y: rect.midY - h/2, width: w, height: h))
        restoreGState()
    }
}
private struct Dice {
    var value: UInt64
    mutating func next() -> CGFloat {
        value = value &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(value >> 40) / 16777216
    }
    mutating func between(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low + (high - low) * next()
    }
}

private let step: CGFloat = 3
private final class Drift {
    var frame: CGRect
    var thickness: [CGFloat] = []
    private var limit: [CGFloat] = []
    private var seed: CGFloat
    private var refillAt: [CGFloat] = []
    init(_ ledge: Ledge) {
        frame = ledge.frame
        seed = CGFloat((ledge.id &* 41) % 10007)
        resize(frame.width)
    }
    private func wave(_ x: CGFloat, _ period: CGFloat) -> CGFloat {
        let t = x / period
        let i = floor(t), f = t - i
        func noise(_ n: CGFloat) -> CGFloat {
            let v = sin((n + seed) * 73.1567 + period) * 32146.132
            return v - floor(v)
        }
        return noise(i) * (1 - f) + noise(i + 1) * f
    }
    func resize(_ width: CGFloat) {
        let count = min(6000, max(4, Int(width / step) + 1))
        if count > limit.count {
            for i in limit.count..<count {
                let x = CGFloat(i)*step
                let big = wave(x, 37)
                let h = 3 + 8 * wave(x, 18) + 15 * big * big * big + 2.5 * wave(x, 7)
                limit.append(h)
                thickness.append(h)
                refillAt.append(0)
            }
        } else if count < limit.count {
            thickness.removeLast(limit.count-count)
            refillAt.removeLast(limit.count-count)
            limit.removeLast(limit.count-count)
        }
    }
    func height(_ i: Int) -> CGFloat {
        let end = min(i, thickness.count - i - 1)
        return thickness[i] * min(1, CGFloat(end) / 5)
    }
    func refill(_ dt: CGFloat, _ now: CGFloat) {
        for i in thickness.indices where thickness[i] < limit[i] && now > refillAt[i] {
            thickness[i] = min(limit[i], thickness[i] + dt * (1.75 + 0.06 * limit[i]))
        }
    }
    func remove(_ i: Int, amount: CGFloat, at now: CGFloat) {
        thickness[i] = max(0, thickness[i] - amount)
        refillAt[i] = now + 0.8
    }
}
private struct Flake {
    var x, y, phase, size, speed, alpha: CGFloat
    var crystal: Bool
}
private struct Particle {
    var x, y, vx, vy, radius, life: CGFloat
}
private struct FallingSign {
    var x, y, vx, vy, angle, spin: CGFloat
}
private struct Friend {
    var id: Int
    var anchor: CGPoint
    var scale: CGFloat
    var born: CGFloat
}

final class Weather {
    let art: WinterArt
    var density: CGFloat = 1
    var lights = true
    var enabledGhost = true
    var snowOnWindows = false
    private(set) var time: CGFloat = 0
    private var random: Dice
    private var area = CGRect.zero
    private var windows = [Ledge]()
    private var drifts = [Int: Drift]()
    private var flakes = [Flake]()
    private var chips = [Particle]()
    private var boards = [FallingSign]()
    private var lastPointer: CGPoint?
    private var friend: Friend?
    private var nextVisit: CGFloat = 0.32
    private var visit = 0
    var mascotAnchor: CGPoint? { friend?.anchor }
    var particles: Int { chips.count }
    var signCount: Int { boards.count }
    var snowMass: CGFloat { drifts.values.reduce(0) { $0 + $1.thickness.reduce(0,+) } }
    init(art: WinterArt, seed: UInt64 = 4291) {
        self.art = art
        random = Dice(value:seed)
    }
    func recall() {
        friend = nil
        nextVisit = time
        enabledGhost = true
    }
    func freshSnow() {
        drifts.removeAll()
        chips.removeAll()
        boards.removeAll()
        friend = nil
        nextVisit = time + 0.2
    }
    private func scatter(_ p: CGPoint, _ count: Int, push: CGFloat = 0, intensity: CGFloat = 1) {
        guard chips.count < 1450 else { return }
        for _ in 0..<count {
            chips.append(Particle(x:p.x+random.between(-2,2), y:p.y+random.between(-3,1),
                                  vx:random.between(-85,85)*intensity+push,
                                  vy:random.between(-145,12)*intensity,
                                  radius:random.between(0.48,2.35), life:random.between(0.48,1.15)))
        }
    }
    private func pop(_ g: Friend, _ dx: CGFloat) {
        let center = g.anchor
        let s = g.scale
        for _ in 0..<90 {
            let point = CGPoint(x:center.x+random.between(-23,23)*s, y:center.y-random.between(2,62)*s)
            scatter(point, 2, push:dx*0.12, intensity:1.32)
        }
        boards.append(FallingSign(x:center.x + 37*s, y:center.y-45*s, vx:-68 + dx*0.18,
                                  vy:-110, angle:-0.12, spin: -4.6))
        friend = nil
        nextVisit = time + 5
        visit += 1
    }
    private func covered(_ point: CGPoint, before index: Int) -> Bool {
        for i in 0..<index where windows[i].frame.contains(point) { return true }
        return false
    }
    private func chooseFriend(_ pointer: CGPoint?) {
        guard enabledGhost else { friend = nil; return }
        if let g = friend, let index = windows.firstIndex(where: { $0.id == g.id }),
           let f = adjustedFriend(at: index, born:g.born) {
            friend = f
        } else {
            friend = nil
        }
        if friend == nil && time >= nextVisit {
            for index in windows.indices {
                if let f = adjustedFriend(at:index, born:time) {
                    friend = f
                    break
                }
            }
        }
        if let g = friend, let p = pointer, time-g.born > 0.55 {
            let x = (p.x - g.anchor.x) / g.scale
            let y = (p.y - g.anchor.y) / g.scale
            if (abs(x) < 31 && y > -78 && y < 1) || (x > -37 && x < 95 && y > -132 && y < -83) {
                pop(g, min(550,max(-550, (p.x - (lastPointer?.x ?? p.x))*28)))
            }
        }
    }
    private func adjustedFriend(at index: Int, born: CGFloat) -> Friend? {
        let win = windows[index], rect = win.frame
        let scale = min(1,(rect.minY-7)/147)
        guard scale >= 0.65, rect.width >= 205 else { return nil }
        let options: [CGFloat] = [0.58,0.29,0.76,0.43,0.14]
        for n in 0..<options.count {
            let x = min(rect.maxX-99*scale, max(rect.minX+39*scale,rect.minX+rect.width*options[(visit+n)%options.count]))
            let y = rect.minY - 3 + sin(time*2.8)*1.4
            let box = CGRect(x:x-31*scale, y:y-137*scale, width:124*scale, height:134*scale)
            if !area.contains(box) || windows.prefix(index).contains(where: { $0.frame.intersects(box) }) { continue }
            return Friend(id:win.id, anchor:CGPoint(x:x,y:y), scale:scale, born:born)
        }
        return nil
    }
    func tick(dt rawDT: CGFloat, bounds: CGRect, ledges: [Ledge], pointer: CGPoint?) {
        let dt = min(0.08,max(0.001,rawDT))
        area = bounds
        time += dt
        let previous = windows
        windows = ledges.filter { $0.frame.intersects(bounds) && $0.frame.width > 100 }
        for (i,win) in previous.enumerated() where !windows.contains(where: { $0.id == win.id }) {
            if let drift = drifts.removeValue(forKey:win.id) {
                for j in drift.thickness.indices where drift.height(j) > 1 {
                    let p = CGPoint(x:win.frame.minX+CGFloat(j)*step, y:win.frame.minY-drift.height(j)*0.42)
                    if area.contains(p) && !previous.prefix(i).contains(where: { $0.frame.contains(p) }) {
                        scatter(p, min(5,1+Int(drift.height(j)/4)), intensity:0.66)
                    }
                }
            }
        }
        for (i,win) in windows.enumerated() {
            let f = win.frame
            let d = drifts[win.id] ?? Drift(win)
            drifts[win.id] = d
            let dx = f.minX - d.frame.minX, dy = f.minY - d.frame.minY
            if f.width != d.frame.width { d.resize(f.width) }
            d.frame = f
            d.refill(dt,time)
            if f.minY < 1 { continue }
            if abs(dx)+abs(dy) > 2 && abs(dx)+abs(dy) < 320 {
                let side = dx > 0 ? 1 : -1
                let idx = side > 0 ? 4 : d.thickness.count-5
                let p = CGPoint(x:f.minX + CGFloat(idx)*step,y:f.minY-4)
                if !covered(p,before:i) {
                    scatter(p, min(16,Int((abs(dx)+abs(dy))/3)+1), push:max(-190,min(190,-dx*7)), intensity:0.62)
                }
            }
            if let p = pointer {
                let prev = lastPointer ?? p
                let deltaX = p.x - prev.x, deltaY = p.y - prev.y
                let left = max(0,Int((min(p.x,prev.x)-f.minX-26)/step))
                let right = min(d.thickness.count-1,Int((max(p.x,prev.x)-f.minX+26)/step))
                if left <= right && min(p.y,prev.y) < f.minY+8 && max(p.y,prev.y) > f.minY-44 {
                    for j in left...right {
                        let h = d.height(j)
                        if h < 0.65 { continue }
                        let point = CGPoint(x:f.minX + CGFloat(j)*step, y:f.minY-h*0.5)
                        let m = max(0,min(1,((point.x-prev.x)*deltaX + (point.y-prev.y)*deltaY) / max(1,deltaX*deltaX+deltaY*deltaY)))
                        let dist = hypot(point.x-prev.x-deltaX*m,point.y-prev.y-deltaY*m)
                        if dist < 19 && !covered(point,before:i) {
                            let amount = min(h,(19-dist)*1.6)
                            if amount > 0.9 { scatter(point,1+Int(amount/3),push:max(-150,min(150,deltaX*4))) }
                            d.remove(j,amount:amount,at:time)
                        }
                    }
                }
            }
        }
        chooseFriend(pointer)
        lastPointer = pointer
        let total = min(3000,Int(bounds.width*bounds.height*density/1810))
        if total < flakes.count { flakes.removeLast(flakes.count-total) }
        while flakes.count < total {
            let z = random.next()
            flakes.append(Flake(x:random.between(0,bounds.width), y:random.between(-4,bounds.height),
                                phase:random.between(0,6.28),size:0.55+z*z*1.83,
                                speed:24+72*z, alpha:0.34+0.61*z,crystal:random.next()<0.052))
        }
        let wind = 9*sin(time*0.49)+3
        for i in flakes.indices {
            let f = flakes[i]
            var x = f.x + dt*(wind + sin(time*1.86+f.phase)*(f.speed*0.26))
            var y = f.y + dt*f.speed
            if let p = pointer, abs(p.x-x)<63 && abs(p.y-y)<63 {
                let dist = hypot(p.x-x,p.y-y)
                let force = max(0,1-dist/63)*dt*4
                x += (x-p.x)*force
                y += (y-p.y)*force
            }
            if y > bounds.maxY+6 { y = -6; x = random.next()*bounds.width }
            if x < -6 { x = bounds.maxX+5 }
            if x > bounds.maxX+6 { x = -5 }
            flakes[i].x = x; flakes[i].y = y
        }
        for i in chips.indices {
            chips[i].vy += 580*dt
            chips[i].x += chips[i].vx*dt
            chips[i].y += chips[i].vy*dt
            chips[i].life -= dt
        }
        chips.removeAll { $0.life <= 0 || $0.y > bounds.maxY + 12 }
        for i in boards.indices {
            boards[i].vy += 950*dt
            boards[i].x += boards[i].vx*dt
            boards[i].y += boards[i].vy*dt
            boards[i].angle += boards[i].spin*dt
        }
        boards.removeAll { $0.y > bounds.maxY+145 }
    }

    func drawSky(_ c: CGContext) {
        c.saveGState()
        for f in flakes {
            if !snowOnWindows && windows.contains(where: { $0.frame.contains(CGPoint(x:f.x,y:f.y)) }) { continue }
            let alpha = f.alpha * (0.92 + 0.08 * sin(time * 3 + f.phase))
            c.setFillColor(red:0.93,green:0.97,blue:1,alpha:alpha)
            let r = f.size
            if f.crystal {
                let s = max(1,r)
                for (x,y): (CGFloat,CGFloat) in [(0,0),(-1,-1),(1,-1),(-1,1),(1,1)] {
                    c.fill(CGRect(x:f.x + (x-0.5)*s, y:f.y + (y-0.5)*s, width:s,height:s))
                }
            } else {
                c.fillEllipse(in:CGRect(x:f.x-r,y:f.y-r,width:2*r,height:r*2.1))
            }
        }
        c.restoreGState()
    }
    private static let palette: [(CGFloat,CGFloat,CGFloat)] =
        [(1,0.29,0.29),(1,0.81,0.26),(0.3,1,0.63),(0.39,0.75,1),(1,0.5,0.77)]
    private static let snow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors:[CGColor(gray:1,alpha:1),CGColor(red:0.94,green:0.97,blue:1,alpha:1),
                                                 CGColor(red:0.73,green:0.81,blue:0.91,alpha:1)] as CFArray,
                                         locations:[0,0.68,1])!
    private func drawBank(_ c: CGContext, _ d: Drift) {
        let f = d.frame, floorY = f.minY+0.8
        let path = CGMutablePath()
        path.move(to:CGPoint(x:f.minX, y:floorY))
        var last = CGPoint(x:f.minX,y:floorY)
        for j in d.thickness.indices {
            let p = CGPoint(x:f.minX+CGFloat(j)*step,y:floorY-d.height(j))
            path.addQuadCurve(to:CGPoint(x:(p.x+last.x)/2, y:(p.y+last.y)/2),control:last)
            last = p
        }
        path.addLine(to:CGPoint(x:f.maxX,y:floorY))
        path.closeSubpath()
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:1.5),blur:3,color:CGColor(gray:0,alpha:0.35))
        c.addPath(path)
        c.setFillColor(CGColor(gray:1,alpha:1))
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(path)
        c.clip()
        c.drawLinearGradient(Self.snow,start:CGPoint(x:0,y:floorY-19),end:CGPoint(x:0,y:floorY),options:.drawsBeforeStartLocation)
        c.addPath(path)
        c.setLineWidth(2.6)
        c.setStrokeColor(CGColor(gray:1,alpha:0.9))
        c.strokePath()
        c.restoreGState()
        if !lights { return }
        c.saveGState()
        c.setLineWidth(0.65)
        let spacing: CGFloat = 19
        let n = min(1000,Int((f.width-20)/spacing))
        let x0 = f.midX - CGFloat(n)*spacing/2
        c.setStrokeColor(CGColor(gray:0.08,alpha:0.58))
        c.beginPath()
        for j in 0...n {
            let x = x0 + CGFloat(j)*spacing, y = floorY + 1.6 + 1.4*sin(CGFloat(j)*1.3)
            if j == 0 { c.move(to:CGPoint(x:x,y:y)) }
            else { c.addLine(to:CGPoint(x:x,y:y)) }
        }
        c.strokePath()
        for j in 0...n {
            let x = x0 + CGFloat(j)*spacing, y = floorY + 1.6 + 1.4*sin(CGFloat(j)*1.3)
            let (r,g,b) = Self.palette[j % Self.palette.count]
            let strength = 0.83+0.17*sin(time*3+CGFloat(j)*0.71)
            c.setFillColor(red:r,green:g,blue:b,alpha:0.12*strength)
            c.fillEllipse(in:CGRect(x:x-4.7,y:y-1.9,width:9.4,height:9.4))
            c.setFillColor(red:r,green:g,blue:b,alpha:strength)
            c.fillEllipse(in:CGRect(x:x-1.22,y:y,width:2.44,height:4.1))
            c.setFillColor(gray:1,alpha:0.83)
            c.fillEllipse(in:CGRect(x:x-0.52,y:y+1.5,width:1.04,height:1.8))
        }
        c.restoreGState()
    }
    private func drawFriend(_ c: CGContext, _ f: Friend) {
        c.saveGState()
        c.translateBy(x:f.anchor.x,y:f.anchor.y)
        let t = min(1,(time-f.born)/0.4)
        let pop = 1 + 2.65*pow(t-1,3) + 1.65*pow(t-1,2)
        let s = max(0.001,f.scale*pop)
        c.scaleBy(x:s,y:s)
        c.translateBy(x:37,y:-45)
        c.rotate(by: -0.118+0.04*sin(time*2.8))
        c.picture(art.sign,in:CGRect(x:-63,y:-83,width:126,height:88))
        c.restoreGState()
        c.saveGState()
        c.translateBy(x:f.anchor.x,y:f.anchor.y)
        c.scaleBy(x:s,y:s)
        c.picture(art.ghost,in:CGRect(x:-32,y:-78,width:76,height:80))
        c.restoreGState()
    }
    func drawDetails(_ c: CGContext) {
        for i in windows.indices.reversed() {
            let win = windows[i]
            guard win.frame.minY > 0, let drift = drifts[win.id] else { continue }
            let box = CGRect(x:win.frame.minX-4,y:win.frame.minY-160,width:win.frame.width+8,height:175)
            if windows.prefix(i).contains(where: { $0.frame.contains(box) }) { continue }
            c.saveGState()
            c.clip(to:box)
            for cover in windows.prefix(i) where cover.frame.intersects(box) {
                c.addRect(area)
                c.addRect(cover.frame)
                c.clip(using:.evenOdd)
            }
            if let g = friend, g.id == win.id { drawFriend(c,g) }
            drawBank(c,drift)
            c.restoreGState()
        }
        c.saveGState()
        for p in chips {
            let r = p.radius
            let alpha = min(1,p.life*3.3)
            c.setFillColor(red:0.95,green:0.98,blue:1,alpha:alpha)
            c.fillEllipse(in:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2+max(0,p.vy*0.006)))
        }
        for b in boards {
            c.saveGState()
            c.translateBy(x:b.x,y:b.y)
            c.rotate(by:b.angle)
            c.picture(art.sign,in:CGRect(x:-63,y:-83,width:126,height:88))
            c.restoreGState()
        }
        c.restoreGState()
    }
}
