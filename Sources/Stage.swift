import SwiftUI

/// Classic is the pair the leaf puts on in its own dance. Dark is what everyone wears in dark mode, when the leaf's becomes gold.
enum Glasses { case none, classic, dark, gold }

/// Turns sprite rows into outlined images with a face, and remembers them.
@MainActor enum Art {
    struct Body { let foot: Int, left: Int, right: Int }  // measured from the pixels, in the 18x18 outlined frame
    private static var images: [String: CGImage] = [:]
    private static var bodies: [Kind: Body] = [:]
    static let ink: UInt32 = 0x2C3440, pale: UInt32 = 0x8696AB   // outlines, on light and on dark

    static func face(_ m: Mood) -> [String] {
        switch m {
        case .awake:  [".k....k.", ".k....k.", "b..kk..b", "........"]
        case .blink:  ["........", "kkk..kkk", "b..kk..b", "........"]
        case .focus:  ["kk....kk", ".k....k.", "b..kk..b", "........"]
        case .asleep: ["........", "kkk..kkk", "b......b", "...kk..."]
        case .happy:  [".k....k.", "k.k..k.k", "b.kkkk.b", "...kk..."]
        case .wow:    [".k....k.", ".k....k.", "b..kk..b", "...kk..."]
        }
    }
    static func body(_ k: Kind) -> Body {
        if let b = bodies[k] { return b }
        let rows = Sprites.art[k]!.rows.map(Array.init)
        let foot = rows.lastIndex { $0.contains { $0 != "." } }! + 2
        let band = rows[9...11]
        let left = band.compactMap { $0.firstIndex { $0 != "." } }.min() ?? 4, right = band.compactMap { $0.lastIndex { $0 != "." } }.max() ?? 11
        let b = Body(foot: foot, left: left + 1, right: right + 2); bodies[k] = b; return b
    }
    static func image(_ k: Kind, _ m: Mood, glasses: Glasses = .none, dark: Bool = false) -> CGImage {
        let key = "\(k)\(m)\(glasses)\(dark)"
        if let i = images[key] { return i }
        let art = Sprites.art[k]!
        var g = [[UInt32?]](repeating: Array(repeating: nil, count: 18), count: 18)
        for (y, r) in art.rows.enumerated() { for (x, c) in r.enumerated() { g[y + 1][x + 1] = Sprites.colors[c] } }
        let solid = g.map { $0.map { $0 != nil } }
        for y in 0..<18 { for x in 0..<18 where !solid[y][x] {
            if [(0, 1), (0, -1), (1, 0), (-1, 0)].contains(where: { (0..<18).contains(y + $0.0) && (0..<18).contains(x + $0.1) && solid[y + $0.0][x + $0.1] }) { g[y][x] = dark ? pale : ink }
        } }
        func put(_ rows: [String], _ x0: Int, _ y0: Int) {
            for (y, r) in rows.enumerated() { for (x, c) in r.enumerated() where (0..<18).contains(x + x0) && (0..<18).contains(y + y0) {
                if c == "k" { g[y + y0][x + x0] = 0x2A1B1E } else if c == "b" { g[y + y0][x + x0] = 0xFF8C8C } else if c == "w" { g[y + y0][x + x0] = 0xFFFFFF }
                else if c == "s" { g[y + y0][x + x0] = 0x9FB4CC } else if c == "y" { g[y + y0][x + x0] = 0xFFC93C }
            } }
        }
        put(face(m), art.fx + 1, art.fy + 1)
        switch glasses {
        case .none: break
        case .classic: put(["kkkkkkkkkk", ".kwkk.kwkk", ".kkkk.kkkk"], art.fx, art.fy)
        case .dark: put(["kkkkkkkkkk", ".skkk.skkk", ".kkkk.kkkk"], art.fx, art.fy)
        case .gold: put(["yyyyyyyyyy", ".ykky.ykky", ".yyyy.yyyy"], art.fx, art.fy)
        }
        var px: [UInt8] = []
        for r in g { for v in r { if let v { px += [UInt8(v >> 16), UInt8(v >> 8 & 255), UInt8(v & 255), 255] } else { px += [0, 0, 0, 0] } } }
        let i = CGImage(width: 18, height: 18, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 72, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(px) as CFData)!,
                        decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        images[key] = i; return i
    }
}

struct Mascot: View {
    let kind: Kind
    var mood = Mood.awake
    var px: CGFloat = 2
    @Environment(\.colorScheme) private var scheme
    @Environment(\.shades) private var shades
    var body: some View {
        Image(decorative: Art.image(kind, mood, glasses: shades ? .dark : .none, dark: scheme == .dark), scale: 1).interpolation(.none).resizable().frame(width: 18 * px, height: 18 * px)
    }
}

/// The dance floor. Click anyone to make them jump.
struct Stage: View {
    let mode: StageMode
    let hero: Kind
    var px: CGFloat = 3   // size of one sprite pixel
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @Environment(\.shades) private var shades
    static func height(_ m: StageMode, _ px: CGFloat) -> CGFloat { ((m == .dance ? 164 : 92) * px / 3).rounded() }
    var body: some View {
        StageHost(mode: mode, hero: hero, began: con.stageBegan, moving: store.settings.dance && !still, px: px, dark: scheme == .dark, shades: shades) { con.play(.boing) }
            .frame(maxWidth: .infinity).frame(height: Stage.height(mode, px))
            .accessibilityElement().accessibilityLabel(mode == .dance ? "The fruits are dancing" : mode == .nap ? "The fruits are napping" : "The fruits are hanging out")
    }
}

/// A plain AppKit view, because animating inside SwiftUI re-evaluates the whole window every frame.
private struct StageHost: NSViewRepresentable {
    let mode: StageMode, hero: Kind, began: Date, moving: Bool, px: CGFloat, dark: Bool, shades: Bool, onPoke: () -> Void
    func makeNSView(context: Context) -> StageView { StageView() }
    func updateNSView(_ v: StageView, context: Context) {
        v.onPoke = onPoke
        if v.zoom != px / 3 { v.zoom = px / 3; v.needsDisplay = true }
        if v.dark != dark || v.shades != shades { v.dark = dark; v.shades = shades; v.needsDisplay = true }
        guard v.mode != mode || v.hero != hero || v.began != began || v.moving != moving || !v.started else { return }
        v.mode = mode; v.hero = hero; v.began = began; v.moving = moving; v.restart()
    }
    static func dismantleNSView(_ v: StageView, coordinator: ()) { v.clock?.invalidate() }
}

final class StageView: NSView {
    var mode = StageMode.idle, hero = Kind.tomato, began = Date(), moving = true
    var onPoke: () -> Void = {}
    var zoom: CGFloat = 1
    var dark = false, shades = false
    fileprivate(set) var clock: Timer?
    fileprivate var started = false
    private var seen: NSObjectProtocol?
    private var poked: [Kind: Date] = [:]

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true; layerContentsRedrawPolicy = .onSetNeedsDisplay }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let o = seen { NotificationCenter.default.removeObserver(o); seen = nil }
        guard let w = window else { clock?.invalidate(); clock = nil; return }
        seen = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        }
        restart()
    }
    /// The timer only exists while there's movement and someone to see it.
    func restart() {
        started = true; needsDisplay = true
        clock?.invalidate(); clock = nil
        guard moving, let w = window, w.occlusionState.contains(.visible) else { return }
        let saver = ProcessInfo.processInfo.isLowPowerModeEnabled
        let t = Timer(timeInterval: mode == .dance ? (saver ? 1 / 10 : 1 / 20) : 1 / 6, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.needsDisplay = true } }
        t.tolerance = 0.01; RunLoop.main.add(t, forMode: .common); clock = t
    }
    private var wide: Double { bounds.width / zoom }
    override func setFrameSize(_ n: NSSize) { super.setFrameSize(n); needsDisplay = true }
    override func mouseDown(with e: NSEvent) {
        let x = convert(e.locationInWindow, from: nil).x / zoom
        guard moving, let a = current(Date()).actors.min(by: { abs($0.x - x) < abs($1.x - x) }), abs(a.x - x) < 36 else { return }
        poked[a.kind] = Date(); onPoke()
    }

    private func current(_ now: Date) -> StageFrame {
        // When still, show a settled pose rather than the run-on.
        guard moving else { return Dance.frame(mode == .nap ? .nap : .idle, t: mode == .nap ? 5 : 2, hero: hero, width: wide) }
        var f = Dance.frame(mode, t: max(0, now.timeIntervalSince(began)), hero: hero, width: wide)
        for i in f.actors.indices {
            guard let p = poked[f.actors[i].kind] else { continue }
            let v = now.timeIntervalSince(p) / 0.7
            guard v > 0, v < 1 else { continue }
            f.actors[i].y += sin(.pi * v) * 24; f.actors[i].rot += v * 2 * .pi; f.actors[i].mood = .happy; f.actors[i].armL = 1; f.actors[i].armR = 1
            f.props.append(Prop(look: .heart, x: f.actors[i].x + 22, y: f.actors[i].y + 50, alpha: 1 - v))
        }
        return f
    }

    // Drawing

    private static func cg(_ h: UInt32) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    private static let white = cg(0xFFFFFF)
    private struct Look { let ink, shade: CGColor, tiles, dull: [CGColor] }
    private static let day = Look(ink: cg(Art.ink), shade: cg(0x2C3440).copy(alpha: 0.22)!,
                                  tiles: [0xFFD9E3, 0xFFF0BF, 0xD3F2D8, 0xD5E6FF, 0xE8DBFF].map { cg($0) }, dull: [cg(0xBFCBD8), cg(0xCCD6E0)])
    private static let night = Look(ink: cg(Art.pale), shade: cg(0x000000).copy(alpha: 0.35)!,
                                    tiles: [0x5A3244, 0x57492A, 0x2C4D38, 0x2C3F61, 0x46366A].map { cg($0) }, dull: [cg(0x29323E), cg(0x313B49)])
    private var look: Look { dark ? Self.night : Self.day }

    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.interpolationQuality = .none; c.setShouldAntialias(false)
        let now = Date(), f = current(now), h = bounds.height / zoom
        c.scaleBy(x: zoom, y: zoom)
        // Checkered floor; while dancing the tiles take turns glowing, changing once a second.
        let lit = mode == .dance, beat = lit && moving ? Int(max(0, now.timeIntervalSince(began))) : 0
        for r in 0..<2 { for k in 0..<Int((wide / 32).rounded(.up)) {
            c.setFillColor(lit && (k + r + beat) % 2 == 0 ? look.tiles[(k * 3 + r + beat) % 5] : look.dull[(k + r) % 2])
            c.fill(CGRect(x: CGFloat(k) * 32, y: h - 24 + CGFloat(r) * 12, width: 32, height: 12))
        } }
        c.setFillColor(look.ink); c.fill(CGRect(x: 0, y: h - 26, width: wide, height: 2))
        let ground = h - 10
        c.setFillColor(look.shade)
        for a in f.actors { let w = max(12, 38 - a.y * 0.25); c.fill(CGRect(x: ((a.x - w / 2) / 2).rounded() * 2, y: ground - 2, width: w, height: 4)) }
        for a in f.actors { draw(a, c, ground) }
        for p in f.props { draw(p, c, ground) }
    }
    private func draw(_ a: Actor, _ c: CGContext, _ ground: CGFloat) {
        let p: CGFloat = 3, b = Art.body(a.kind), legs: CGFloat = a.step == 3 ? 0 : 3
        c.saveGState(); defer { c.restoreGState() }
        c.translateBy(x: (a.x / 2).rounded() * 2, y: ground - (a.y / 2).rounded() * 2)
        c.scaleBy(x: a.sx, y: a.sy)
        c.translateBy(x: 0, y: -30); c.rotate(by: a.rot); c.translateBy(x: 0, y: 30)
        c.setFillColor(look.ink)
        func px(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { c.fill(CGRect(x: x * p, y: y * p, width: w * p, height: h * p)) }
        if a.step == 3 { px(-5, -1, 3, 1); px(2, -1, 3, 1) } else {
            let l: CGFloat = a.step == 1 ? 1 : 0, r: CGFloat = a.step == 2 ? 1 : 0
            px(-3, -4, 1, 4 - l); px(-4, -1 - l, 2, 1); px(2, -4, 1, 4 - r); px(2, -1 - r, 2, 1)
        }
        // The body's lowest pixel sits on the legs. Images are drawn bottom-up, hence the vertical flip.
        let top = -legs - CGFloat(b.foot)
        c.saveGState()
        c.translateBy(x: 0, y: (top + 18) * p); c.scaleBy(x: a.flip ? -1 : 1, y: -1)
        c.draw(Art.image(a.kind, a.mood, glasses: a.shades ? (shades ? .gold : .classic) : shades ? .dark : .none, dark: dark), in: CGRect(x: -9 * p, y: 0, width: 18 * p, height: 18 * p))
        c.restoreGState()
        let l = CGFloat(a.flip ? 18 - b.right : b.left) - 9, r = CGFloat(a.flip ? 18 - b.left : b.right) - 9, y = top + 11
        for (x, d, v) in [(l, CGFloat(-1), a.armL), (r, CGFloat(1), a.armR)] {
            let up: CGFloat = v > 0.3 ? -1 : v < -0.3 ? 1 : 0, reach: CGFloat = up == 0 ? 1 : 0.67
            for k in 0..<3 { let k = CGFloat(k); px(d > 0 ? x + k * reach : x - 1 - k * reach, y + up * k, 1, 1) }
        }
    }
    private static let looks: [Prop.Look: ([String], CGColor)] = [
        .heart: ([".rr.rr.", "rrrrrrr", "rrrrrrr", ".rrrrr.", "..rrr..", "...r..."], cg(0xF0437A)),
        .star: (["...r...", "...r...", ".rrrrr.", "rrrrrrr", ".rrrrr.", "...r...", "...r..."], cg(0xFFB81F)),
        .note: (["..rrrr", "..r..r", "..r..r", "..r..r", "rrr.rr", "rr..rr"], cg(0x7547BE)),
        .zed: (["rrrr", "..r.", ".r..", "rrrr"], cg(0x4F6FB5)),
        .ball: (["..rrr..", ".rwwrr.", "rrwrrrr", "wwrrrww", "rrrrrrr", ".rrrrr.", "..rrr.."], cg(0x30BAF3)),
    ]
    private static let nightLooks: [Prop.Look: CGColor] = [.note: cg(0xB08AF0), .zed: cg(0x8FAEF0)]   // too dim on dark otherwise
    private func draw(_ p: Prop, _ c: CGContext, _ ground: CGFloat) {
        guard let (rows, col) = Self.looks[p.look] else { return }
        let paint = dark ? Self.nightLooks[p.look] ?? col : col
        c.saveGState(); defer { c.restoreGState() }
        c.setAlpha(p.alpha)
        let u: CGFloat = p.look == .ball ? 4 : p.look == .zed ? 2 : 3
        let x0 = ((p.x - CGFloat(rows[0].count) * u / 2) / 2).rounded() * 2, y0 = ground - (p.y / 2).rounded() * 2 - CGFloat(rows.count) * u / 2
        for (y, r) in rows.enumerated() { for (x, ch) in r.enumerated() where ch != "." {
            c.setFillColor(ch == "w" ? Self.white : paint); c.fill(CGRect(x: x0 + CGFloat(x) * u, y: y0 + CGFloat(y) * u, width: u, height: u))
        } }
    }
}

/// A scroll area with a chunky clickable bar that only exists when there's more to see.
struct PixelScroll<Content: View>: View {
    @ViewBuilder var content: Content
    private struct Size: Equatable { var y = 0.0, all = 0.0, seen = 1.0 }
    @State private var m = Size()
    @State private var pos = ScrollPosition(edge: .top)
    @State private var grab: Double?
    var body: some View {
        let more = m.all > m.seen + 1, most = max(1, m.all - m.seen)
        HStack(spacing: 6) {
            ScrollView(.vertical) { content.frame(maxWidth: .infinity) }
                .frame(maxWidth: .infinity)
                .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).scrollPosition($pos)
                .onScrollGeometryChange(for: Size.self) { Size(y: $0.contentOffset.y, all: $0.contentSize.height, seen: $0.containerSize.height) } action: { m = $1 }
            if more {
                VStack(spacing: 4) {
                    arrow("▲", "Scroll up", -1).disabled(m.y <= 1)
                    GeometryReader { g in
                        let h = max(28, g.size.height * m.seen / m.all), room = max(1, g.size.height - h)
                        ZStack(alignment: .top) {
                            PixelBox().fill(Pal.soft.opacity(0.3))
                            if g.size.height >= 40 { Color.clear.frame(width: 26, height: h).box(Pal.paper).offset(y: room * min(1, max(0, m.y / most))) }
                        }
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                            let thumb = room * min(1, max(0, m.y / most))
                            if grab == nil { grab = (thumb...(thumb + h)).contains(d.location.y) ? d.location.y - thumb : h / 2 }
                            pos.scrollTo(y: min(1, max(0, (d.location.y - grab!) / room)) * most)
                        }.onEnded { _ in grab = nil })
                    }
                    arrow("▼", "Scroll down", 1).disabled(m.y >= most - 1)
                }.frame(width: 26)
            }
        }
    }
    func arrow(_ s: String, _ what: String, _ d: Double) -> some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { pos.scrollTo(y: min(max(0, m.all - m.seen), max(0, m.y + d * m.seen * 0.7))) } } label: { Text(s).frame(width: 26) }
            .buttonStyle(TouchButton(height: 28, pad: 0)).accessibilityLabel(what)
    }
}

/// Fills the space it's given and scrolls when there isn't enough.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        GeometryReader { g in
            PixelScroll { content.frame(maxWidth: 760).frame(maxWidth: .infinity, minHeight: g.size.height) }
        }
    }
}
