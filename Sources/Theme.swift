import SwiftUI
import AppKit
import AVFoundation

extension Color {
    init(_ hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}
extension Font {
    /// px = size of one font pixel in points. Always whole, so edges stay crisp.
    static func pixel(_ px: Int = 2) -> Font { .custom("PomoPixel-Regular", fixedSize: CGFloat(px * 10)) }
}

extension Color {
    /// One color for light mode and one for dark. It follows whichever the view is shown in.
    init(_ light: UInt32, dark: UInt32) {
        func ns(_ h: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
        let l = ns(light), d = ns(dark)
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l })
    }
}
private struct ShadesKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Whether everyone is wearing sunglasses.
    var shades: Bool { get { self[ShadesKey.self] } set { self[ShadesKey.self] = newValue } }
}

enum Pal {
    // Text, and what it sits on
    static let ink = Color(0x2C3440, dark: 0xE8EDF4), soft = Color(0x5B6877, dark: 0xA3B1C2), warn = Color(0xB3261E, dark: 0xFF8A80)
    static let paper = Color(0xFBFCFD, dark: 0x262D38), cream = Color(0xFFF6CF, dark: 0x433E2C)
    static let onInk = Color(0xFFFFFF, dark: 0x171C24)
    // Backgrounds and lines
    static let screen = Color(0xE3E9EF, dark: 0x171C24), stripe = Color(0xD5DDE6, dark: 0x1D232D), rule = Color(0xCFE0EE, dark: 0x35404F)
    static let line = Color(0x2C3440, dark: 0x8696AB), track = Color(0xD5DDE6, dark: 0x3A4554), shadow = Color(0x2C3440, dark: 0x000000)
    static let bar = Color(0x2C3440, dark: 0x0E1218), head = Color(0x5B6877, dark: 0x3A4656), notice = Color(0x2A2A32, dark: 0x0E1218)
    // The same in both
    static let gold = Color(0xFFDC5E), noticeText = gold, alarm = Color(0xB3261E), onLight = Color(0x2C3440)

    static let swatches: [UInt32] = [0x61829A, 0xBA4900, 0xFB0018, 0xFB8AFB, 0xFB9200, 0xF3E300, 0xAAFB00, 0x00FB00,
                                     0x00A238, 0x49DB8A, 0x30BAF3, 0x0059F3, 0x000092, 0x8A00D3, 0xD300EB, 0xFB0092]
    static let swatchNames = ["Slate", "Brown", "Red", "Pink", "Orange", "Yellow", "Lime", "Green",
                              "Forest", "Mint", "Sky", "Blue", "Navy", "Purple", "Magenta", "Hot pink"]
    static func accent(_ i: Int) -> Color { Color(swatches[clamp(i, swatches.count)]) }
    /// For thin borders and chart bars. Colors that would vanish on a dark page get a lighter stand-in there.
    static func edge(_ i: Int) -> Color {
        let i = clamp(i, swatches.count)
        return Color(swatches[i], dark: [1: 0xD9641A, 11: 0x4585FF, 12: 0x6A6AE8, 13: 0xAE52EE][i] ?? swatches[i])
    }
    static func onAccent(_ i: Int) -> Color {
        let h = swatches[clamp(i, swatches.count)]
        func lin(_ v: UInt32) -> Double { let c = Double(v & 255) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(h >> 16) + 0.7152 * lin(h >> 8) + 0.0722 * lin(h)
        return l > 0.2 ? onLight : .white
    }

    static func clamp(_ i: Int, _ n: Int) -> Int { min(max(0, i), n - 1) }
}

/// Rectangle with stair-stepped corners, like a bitmap window.
struct PixelBox: Shape {
    var steps = 2
    func path(in r: CGRect) -> Path {
        let u: CGFloat = 2, n = steps
        var pts: [CGPoint] = []
        for i in 0..<n { // top-left, going up and right
            pts.append(CGPoint(x: CGFloat(i) * u, y: CGFloat(n - i) * u))
            pts.append(CGPoint(x: CGFloat(i + 1) * u, y: CGFloat(n - i) * u))
        }
        pts.append(CGPoint(x: CGFloat(n) * u, y: 0))
        let tl = pts
        let tr = tl.reversed().map { CGPoint(x: r.width - $0.x, y: $0.y) }
        let br = tl.map { CGPoint(x: r.width - $0.x, y: r.height - $0.y) }
        let bl = tl.reversed().map { CGPoint(x: $0.x, y: r.height - $0.y) }
        var p = Path(); p.addLines(tl + tr + br + bl); p.closeSubpath()
        return p.offsetBy(dx: r.minX, dy: r.minY)
    }
}
extension View {
    func box(_ fill: Color, border: Color = Pal.line, steps: Int = 2) -> some View {
        background { ZStack { PixelBox(steps: steps).fill(border); PixelBox(steps: steps).fill(fill).padding(2) } }
    }
}

struct Stripes: View {
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Pal.screen))
            for y in stride(from: 0, to: s.height, by: 8) {
                c.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 2)), with: .color(Pal.stripe))
            }
        }.accessibilityHidden(true)
    }
}

struct TouchButton: ButtonStyle {
    var fill = Pal.paper, text = Pal.ink, height: CGFloat = 32, pad: CGFloat = 12, stretch = false
    @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.pixel()).lineLimit(1).foregroundStyle(text)
            .padding(.horizontal, pad).frame(maxWidth: stretch ? .infinity : nil).frame(height: height - 2)
            .box(fill)
            .offset(y: c.isPressed ? 2 : 0)
            .background(alignment: .bottom) { PixelBox().fill(Pal.shadow.opacity(0.35)).offset(y: 2) }
            .opacity(on ? 1 : 0.4).contentShape(Rectangle())
    }
}

struct Coin: View {
    var px: CGFloat = 2
    private static let art = ["..kkkk..", ".kyyyyk.", "kywyyyYk", "kywyyyYk", "kyyyyyYk", "kyyyyYYk", ".kYYYYk.", "..kkkk.."]
    var body: some View {
        Canvas { c, _ in
            for (y, r) in Self.art.enumerated() { for (x, ch) in r.enumerated() where ch != "." {
                let col = ch == "k" ? Pal.onLight : ch == "y" ? Color(0xFFD23F) : ch == "Y" ? Color(0xE5A01E) : Color(0xFFF6CF)
                c.fill(Path(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px, height: px)), with: .color(col))
            } }
        }.frame(width: 8 * px, height: 8 * px).accessibilityHidden(true)
    }
}

/// The 16 colors, as two rows of buttons.
struct SwatchGrid: View {
    let picked: Int
    var height: CGFloat = 38
    let pick: (Int) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
            ForEach(0..<16, id: \.self) { i in
                Button { pick(i) } label: {
                    Text(picked == i ? "✓" : " ").foregroundStyle(Pal.onAccent(i)).frame(maxWidth: .infinity).frame(height: height).box(Pal.accent(i)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(Pal.swatchNames[i]).help(Pal.swatchNames[i]).accessibilityAddTraits(picked == i ? .isSelected : [])
            }
        }
    }
}

// MARK: Doodles

enum Doodle {
    static let w = 208, h = 56
    static let colors: [(UInt8, UInt8, UInt8)] = [(0, 0, 0), (44, 52, 64), (230, 40, 50), (245, 140, 0), (215, 185, 0), (0, 165, 75), (0, 110, 230), (150, 40, 210)]
    static let chalk: (UInt8, UInt8, UInt8) = (232, 237, 244)   // how the plain pen shows in dark mode. Saved as the same pen.

    static func encode(_ g: [UInt8]) -> String? {
        guard g.contains(where: { $0 != 0 }) else { return nil }
        var out: [UInt8] = [], i = 0
        while i < g.count {
            var n = 1
            while i + n < g.count, g[i + n] == g[i], n < 255 { n += 1 }
            out += [UInt8(n), g[i]]; i += n
        }
        return Data(out).base64EncodedString()
    }
    static func decode(_ s: String?) -> [UInt8] {
        var g: [UInt8] = []
        if let s, let d = Data(base64Encoded: s) {
            for i in stride(from: 0, to: d.count - 1, by: 2) where g.count < w * h { g += Array(repeating: d[i + 1], count: Int(d[i])) }
        }
        return Array((g + Array(repeating: 0, count: max(0, w * h - g.count))).prefix(w * h))
    }
    static func image(_ g: [UInt8], trim: Bool = false, dark: Bool = false) -> CGImage? {
        var a = 0, b = h
        if trim {
            let used = (0..<h).filter { y in g[(y * w)..<((y + 1) * w)].contains { $0 != 0 } }
            guard let f = used.first, let l = used.last else { return nil }
            a = f; b = l + 1
        }
        var px: [UInt8] = []; px.reserveCapacity(w * (b - a) * 4)
        for v in g[(a * w)..<(b * w)] {
            let c = dark && v == 1 ? chalk : colors[min(Int(v), colors.count - 1)]
            px += v == 0 ? [0, 0, 0, 0] : [c.0, c.1, c.2, 255]
        }
        guard let p = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: b - a, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: p, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
    @MainActor private static var cache: [String: CGImage] = [:]
    @MainActor static func dropCache() { cache.removeAll() }
    @MainActor static func cached(_ s: String, dark: Bool) -> CGImage? {
        let key = (dark ? "d" : "l") + s
        if let i = cache[key] { return i }
        if cache.count > 200 { cache.removeAll() }
        let i = image(decode(s), trim: true, dark: dark); cache[key] = i; return i
    }
}

@MainActor final class Pad: ObservableObject {
    enum Tool { case pen, rainbow, eraser }
    @Published private(set) var image: CGImage?
    @Published var tool = Tool.pen
    @Published var fat = false
    var dark = false { didSet { if dark != oldValue { image = Doodle.image(grid, dark: dark) } } }
    private(set) var grid = [UInt8](repeating: 0, count: Doodle.w * Doodle.h)
    private var last: (Int, Int)?
    private var step = 0

    func load(_ s: String?) { grid = Doodle.decode(s); image = Doodle.image(grid, dark: dark) }
    func clear() { load(nil) }
    func drag(to p: CGPoint) {
        let x = Int((p.x / 2).rounded(.down)), y = Int((p.y / 2).rounded(.down))
        let (x0, y0) = last ?? (x, y)
        let n = max(abs(x - x0), abs(y - y0), 1)
        for i in 0...n { stamp(x0 + (x - x0) * i / n, y0 + (y - y0) * i / n) }
        last = (x, y); image = Doodle.image(grid, dark: dark)
    }
    func lift() { last = nil }
    private func stamp(_ x: Int, _ y: Int) {
        step += 1
        let v: UInt8 = switch tool { case .pen: 1; case .eraser: 0; case .rainbow: UInt8(2 + step / 14 % 6) }
        let r = tool == .eraser ? (fat ? -4...4 : -2...2) : (fat ? -1...1 : 0...0)
        for dy in r { for dx in r where (0..<Doodle.w).contains(x + dx) && (0..<Doodle.h).contains(y + dy) {
            grid[(y + dy) * Doodle.w + x + dx] = v
        } }
    }
}

// MARK: Sound. Little square-wave jingles, synthesised so there are no audio files.

@MainActor final class Beeper {
    enum Tune { case tap, enter, back, start, pause, send, ding, goal, nope, boing, coin, buy }
    private let engine = AVAudioEngine(), node = AVAudioPlayerNode()
    private let fmt = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var ready = false
    private var rest: Task<Void, Never>?

    private func notes(_ t: Tune) -> [(Double, Double)] {
        switch t {
        case .tap: [(1320, 0.03)]
        case .enter: [(784, 0.06), (1047, 0.06), (1319, 0.1)]
        case .back: [(1047, 0.05), (784, 0.08)]
        case .start: [(523, 0.07), (659, 0.07), (784, 0.07), (1047, 0.16)]
        case .pause: [(659, 0.07), (523, 0.12)]
        case .send: [(988, 0.05), (1319, 0.05), (1760, 0.1)]
        case .ding: [(784, 0.12), (784, 0.06), (1047, 0.12), (1319, 0.12), (1568, 0.12), (1319, 0.1), (1568, 0.35)]
        case .goal: [(523, 0.1), (659, 0.1), (784, 0.1), (1047, 0.2), (784, 0.1), (1047, 0.1), (1319, 0.1), (1568, 0.45)]
        case .coin: [(1175, 0.06), (1568, 0.06), (2093, 0.22)]
        case .buy: [(659, 0.06), (880, 0.06), (1109, 0.06), (1319, 0.06), (1760, 0.2)]
        case .boing: [(392, 0.03), (523, 0.03), (698, 0.03), (932, 0.05)]
        case .nope: [(196, 0.09), (0, 0.03), (165, 0.15)]
        }
    }
    func play(_ t: Tune) {
        if !ready { engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: fmt); ready = true }
        if !engine.isRunning { do { try engine.start() } catch { return } }
        let ns = notes(t), rate = 44100.0
        let total = ns.reduce(0) { $0 + Int($1.1 * rate) }
        guard let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(total)), let out = b.floatChannelData?[0] else { return }
        b.frameLength = AVAudioFrameCount(total)
        var i = 0
        for (f, d) in ns {
            let n = Int(d * rate)
            for k in 0..<n {
                let ph = (Double(k) * f / rate).truncatingRemainder(dividingBy: 1)
                let env = min(1, Double(k) / 60) * min(1, Double(n - k) / 200) * (1 - 0.6 * Double(k) / Double(n))
                out[i] = f == 0 ? 0 : Float((ph < 0.25 ? 1 : -0.33) * env * 0.07); i += 1
            }
        }
        node.scheduleBuffer(b, at: nil, options: .interrupts); node.play()
        // A running audio engine costs power even when silent, so switch it off after each tune.
        rest?.cancel()
        rest = Task { try? await Task.sleep(for: .seconds(Double(total) / rate + 0.4)); if !Task.isCancelled { engine.stop() } }
    }
}
