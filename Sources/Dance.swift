import Foundation

enum Mood { case awake, blink, focus, asleep, happy, wow }
enum StageMode { case dance, idle, nap }

struct Actor {
    var kind: Kind
    var x = 0.0, y = 0.0          // y is height above the floor
    var rot = 0.0, sx = 1.0, sy = 1.0
    var flip = false, shades = false
    var mood = Mood.awake
    var armL = -1.0, armR = -1.0  // -1 down, 0 out, 1 up
    var step = 0                  // 0 stand, 1 left foot up, 2 right foot up, 3 sitting
}
struct Prop {
    enum Look { case heart, star, note, zed, ball }
    var look: Look, x: Double, y: Double, alpha = 1.0
}
struct StageFrame { var actors: [Actor] = []; var props: [Prop] = [] }

/// Choreography as a pure function of time. An act has one cast and three scenes; every
/// scene starts and ends with each dancer on their own spot, so scenes always join up.
enum Dance {
    enum Scene { case wave, leafLead, highFive, conga, pillRoll, boop, swap, bounce, totem, leapfrog, ball, twirl }
    static let acts: [(star: Kind?, scenes: [Scene])] = [
        (.leaf, [.wave, .leafLead, .highFive]),
        (.pill, [.conga, .pillRoll, .boop]),
        (.mushroom, [.swap, .bounce, .totem]),
        (nil, [.leapfrog, .ball, .twirl]),
    ]
    static let gap = 84.0, sceneLen = 8.0, walk = 1.2

    /// How many fit: always odd, so the hero has the middle.
    static func crowd(width: Double) -> Int { let n = Int((width - 20) / gap); return min(11, max(3, n % 2 == 0 ? n - 1 : n)) }

    static func smooth(_ v: Double) -> Double { let t = min(1, max(0, v)); return t * t * (3 - 2 * t) }
    static func line(_ v: Double) -> Double { min(1, max(0, v)) }
    static func bump(_ v: Double) -> Double { v <= 0 || v >= 1 ? 0 : sin(.pi * v) }   // one arc

    /// Hero in the middle, the act's star beside them, the rest taking turns.
    static func cast(_ n: Int, count: Int, hero: Kind, star: Kind?) -> [Kind] {
        let pool = Kind.allCases.filter { $0 != hero && $0 != star }
        var c = (0..<count).map { pool[(n * 5 + $0) % pool.count] }
        let mid = count / 2
        c[mid] = hero
        if let star, star != hero { c[mid - 1] = star }
        return c
    }

    static func frame(_ mode: StageMode, t: Double, hero: Kind, width: Double) -> StageFrame {
        let count = crowd(width: width), mid = count / 2
        let inner = mode == .dance ? sceneLen * 3 : 40, len = inner + walk * 2
        let n = Int(max(0, t) / len), at = max(0, t) - Double(n) * len
        let act = acts[n % acts.count]
        let kinds = cast(n, count: count, hero: hero, star: mode == .dance ? act.star : nil)
        let home = (0..<count).map { width / 2 + Double($0 - mid) * gap }
        var f = StageFrame(actors: kinds.enumerated().map { Actor(kind: $1, x: home[$0]) })
        let beat = t * 2, odd = Int(beat) % 2 == 0

        if at < walk || at > len - walk { // run on, run off
            let out = at < walk ? 1 - smooth(at / walk) : smooth((at - len + walk) / walk)
            for i in 0..<count {
                if i != mid {
                    let left = i < mid
                    f.actors[i].x += (left ? -1 : 1) * out * (Double(mid) + 0.8) * gap * max(1, width / (Double(count + 1) * gap))
                    f.actors[i].flip = (at < walk) != left
                }
                f.actors[i].y = abs(sin(.pi * (beat + Double(i) / 3))) * 6
                f.actors[i].step = odd ? 1 : 2; f.actors[i].armL = 0; f.actors[i].armR = 0; f.actors[i].mood = .happy
            }
            return f
        }
        let u = at - walk
        switch mode {
        case .idle: idle(&f, u: u, seed: n)
        case .nap: nap(&f, u: u)
        case .dance:
            let k = min(2, Int(u / sceneLen))
            scene(act.scenes[k], &f, u: u - Double(k) * sceneLen, beat: beat, home: home, width: width, star: kinds.firstIndex { $0 == act.star } ?? mid)
        }
        return f
    }

    private static func blink(_ u: Double, _ i: Int) -> Bool { (u + Double(i) * 1.37).truncatingRemainder(dividingBy: 4.3) < 0.18 }

    static func idle(_ f: inout StageFrame, u: Double, seed: Int) {
        let count = f.actors.count
        let turn = Int(u / 4), v = u - Double(turn) * 4, who = (turn * 3 + seed) % count, pal = who == count - 1 ? who - 1 : who + 1
        for i in 0..<count {
            f.actors[i].sy = 1 + 0.025 * sin(u * 2.2 + Double(i)); if blink(u, i) { f.actors[i].mood = .blink }
            f.actors[i].flip = (i * 5 + seed) % 2 == 0
        }
        guard v > 1, v < 3.4 else { return }
        let toRight = pal > who
        switch turn % 3 {
        case 0: // waves at a neighbour, who waves back
            f.actors[who].armR = sin(v * 14) > 0 ? 1 : 0; f.actors[who].mood = .happy; f.actors[who].flip = false
            if v > 1.9 { f.actors[pal].armL = sin(v * 14) > 0 ? 1 : 0; f.actors[pal].mood = .happy }
        case 1: // happy little hops
            f.actors[who].y = abs(sin((v - 1) / 2.4 * .pi * 3)) * 12; f.actors[who].mood = .happy; f.actors[who].armL = 1; f.actors[who].armR = 1
        default: // leans over to share something nice
            f.actors[who].rot = (toRight ? 1 : -1) * 0.16 * bump((v - 1) / 2.4); f.actors[pal].mood = .happy
            f.props.append(Prop(look: turn % 2 == 0 ? .heart : .note, x: (f.actors[who].x + f.actors[pal].x) / 2, y: 58 + (v - 1) * 7, alpha: bump((v - 1) / 2.4)))
        }
    }

    static func nap(_ f: inout StageFrame, u: Double) {
        let e = smooth(u / 1.5) * smooth((40 - u) / 1.5), count = f.actors.count, mid = count / 2
        for i in 0..<count {
            f.actors[i].step = 3; f.actors[i].mood = e > 0.5 ? .asleep : .blink
            f.actors[i].sy = 1 + 0.045 * sin(u * 1.5 + Double(i / 2))
            if i != mid { // pairs flop against each other
                let pairLeft = i == 0 || i == count - 2
                if count > 3, i < 2 || i > count - 3 { f.actors[i].x += (pairLeft ? 1 : -1) * 14 * e; f.actors[i].rot = (pairLeft ? 1 : -1) * 0.2 * e }
            }
            let z = (u / 3 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
            if i % 2 == 1, e > 0.9 { f.props.append(Prop(look: .zed, x: f.actors[i].x + 20 + z * 10, y: 46 + z * 26, alpha: 1 - z)) }
        }
    }

    static func scene(_ s: Scene, _ f: inout StageFrame, u: Double, beat: Double, home: [Double], width: Double, star: Int) {
        let e = smooth(u / 0.7) * smooth((sceneLen - u) / 0.7)   // 0 at both ends
        let count = f.actors.count, mid = count / 2, last = count - 1
        // Everyone grooves unless the scene says otherwise.
        for i in 0..<count {
            let left = (Int(beat) + i) % 2 == 0
            f.actors[i].y = abs(sin(.pi * beat)) * 6
            f.actors[i].rot = sin(.pi * beat) * 0.1 * e
            f.actors[i].step = left ? 1 : 2; f.actors[i].armL = left ? 1 : -1; f.actors[i].armR = left ? -1 : 1
            f.actors[i].mood = blink(u, i) ? .blink : .happy
        }
        func hands(_ i: Int, _ v: Double) { f.actors[i].armL = v; f.actors[i].armR = v }

        switch s {
        case .wave:
            for i in 0..<count {
                let p = pow(max(0, sin(2 * .pi * (u * 0.55 - Double(i) * 0.11))), 2) * e
                f.actors[i].y = p * 34; f.actors[i].rot = 0; hands(i, p > 0.25 ? 1 : -1); f.actors[i].step = p > 0.1 ? 0 : f.actors[i].step
            }
        case .leafLead: // the leaf puts shades on and everyone copies, a moment late
            for i in 0..<count {
                let b = max(0, u * 2 - Double(abs(i - star)) * 0.22), move = Int(b / 4) % 4
                let sway = sin(.pi * b / 2)
                switch move {
                case 0: f.actors[i].rot = sway * 0.28 * e; f.actors[i].y = 0; hands(i, 0)
                case 1: f.actors[i].x += sway * 20 * e; f.actors[i].rot = 0; f.actors[i].y = abs(sin(.pi * b)) * 5; f.actors[i].flip = sway < 0
                case 2: f.actors[i].flip = Int(b) % 2 == 0; f.actors[i].y = abs(sin(.pi * b)) * 14 * e; hands(i, 1)
                default: f.actors[i].sy = 1 - 0.18 * abs(sin(.pi * b / 2)) * e; f.actors[i].rot = 0; f.actors[i].y = 0; hands(i, Int(b) % 2 == 0 ? 1 : -1)
                }
            }
            f.actors[star].shades = u > 0.5 && u < sceneLen - 0.4
            for k in 0..<3 {
                let z = (u / 2.4 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
                f.props.append(Prop(look: .note, x: home[star] + Double(k - 1) * 30 + sin(z * 7) * 6, y: 62 + z * 40, alpha: (1 - z) * e))
            }
        case .highFive:
            let c = (u / 2).truncatingRemainder(dividingBy: 1), p = bump(c)
            for a in stride(from: 0, to: last, by: 2) {
                let b = a + 1
                for (i, d) in [(a, 1.0), (b, -1.0)] {
                    f.actors[i].x += d * 13 * p; f.actors[i].y = p * 24; f.actors[i].rot = d * 0.1 * p
                    f.actors[i].armL = d < 0 && p > 0.4 ? 1 : -1; f.actors[i].armR = d > 0 && p > 0.4 ? 1 : -1
                }
                if p > 0.8 { f.props.append(Prop(look: .star, x: (home[a] + home[b]) / 2, y: 74, alpha: (p - 0.8) * 5)) }
            }
            f.actors[last].flip = Int(u * 4) % 2 == 0; hands(last, 1)
        case .conga: // one full lap: off the right side, back on from the left
            let lap = width + 140
            for i in 0..<count {
                var x = f.actors[i].x + lap * (u / sceneLen - sin(2 * .pi * u / sceneLen) / (2 * .pi) * 0.8)
                if x > width + 70 { x -= lap }
                f.actors[i].x = x; f.actors[i].y = abs(sin(.pi * (beat + Double(i) * 0.25))) * 9; hands(i, 0)
                f.actors[i].rot = sin(.pi * beat + Double(i) * 0.5) * 0.12 * e
            }
        case .pillRoll: // the pill bowls through, everyone hops it
            let w = sin(2 * .pi * u / sceneLen), reach = w > 0 ? width - 36 - home[star] : home[star] - 36
            let px = home[star] + reach * w
            for i in 0..<count where i != star {
                let d = (px - home[i]) / 44, near = exp(-d * d) * e
                f.actors[i].y = max(near * 62, near > 0.05 ? 0 : f.actors[i].y); f.actors[i].rot = 0
                if near > 0.08 { f.actors[i].mood = .wow; hands(i, 1); f.actors[i].step = 0 }
                f.actors[i].flip = px < home[i]
            }
            f.actors[star].x = px; f.actors[star].y = 0; f.actors[star].step = 3; hands(star, 0)
            f.actors[star].rot = (px - home[star]) / 27
        case .boop: // the shy one tiptoes over; boop; hearts
            let a = mid, b = mid + 1
            let come = smooth((u - 0.6) / 2) * smooth((sceneLen - 0.3 - u) / 1.2), hop = bump((u - 2.8) / 0.6)
            for i in 0..<count where i != a && i != b { f.actors[i].flip = i > mid; if u > 2.8 { hands(i, 1) } else { hands(i, -1) } }
            f.actors[a].x += 13 * come; f.actors[b].x -= 13 * come
            for (i, d) in [(a, 1.0), (b, -1.0)] {
                f.actors[i].flip = d < 0; f.actors[i].y = hop * 16 + (u < 2.6 ? abs(sin(u * 9)) * 3 : 0)
                f.actors[i].rot = u > 3.4 ? d * 0.15 * sin(u * 4) * smooth((u - 3.4) / 0.4) * e : d * 0.1 * come * e
                hands(i, u > 2.8 ? 0 : -1); f.actors[i].mood = u < 2.8 ? .awake : .happy
            }
            for k in 0..<4 {
                let z = (u - 2.9 - Double(k) * 0.7) / 1.8
                if z > 0, z < 1 { f.props.append(Prop(look: .heart, x: (home[a] + home[b]) / 2 + sin(Double(k) * 2 + z * 4) * 14, y: 64 + z * 48, alpha: 1 - z * z)) }
            }
        case .swap: // sides trade places, one half leaping over the other
            for i in 0..<count where i != mid {
                let late = Double(mid - abs(i - mid)) / Double(max(1, mid - 1)) * 1.5   // one pair at a time, outside first
                let go = smooth((u - 0.4 - late) / 1.7) - smooth((u - 4.2 - late) / 1.7)
                f.actors[i].x += (home[count - 1 - i] - home[i]) * go
                let air = bump(go); if i < mid { f.actors[i].y = max(f.actors[i].y * (1 - air), air * 66) }
                f.actors[i].rot = air > 0 && i < mid ? go * 2 * .pi : 0; f.actors[i].flip = (i < mid) != (u < 4); hands(i, air > 0.1 ? 1 : 0)
            }
            f.actors[mid].flip = Int(u * 3) % 2 == 0; hands(mid, 1)
        case .bounce: // the mushroom is a trampoline
            f.actors[star].y = 0; f.actors[star].rot = 0; f.actors[star].step = 3; hands(star, 0)
            let who = [star + 1, star - 1, star + 2].map { min(count - 1, max(0, $0)) }
            for (k, i) in who.enumerated() {
                let v = (u - 0.3 - Double(k) * 2.5) / 2.4
                guard v > 0, v < 1 else { continue }
                let on = smooth(v / 0.22) - smooth((v - 0.78) / 0.22), air = (v - 0.22) / 0.56
                f.actors[i].x += (home[star] - home[i]) * on; f.actors[i].step = 0; hands(i, 1)
                if v < 0.22 { f.actors[i].y = 42 * smooth(v / 0.22) + 18 * bump(v / 0.22) }
                else if v > 0.78 { f.actors[i].y = 42 * (1 - smooth((v - 0.78) / 0.22)) + 18 * bump((v - 0.78) / 0.22) }
                else {
                    let q = air * 3, z = q - floor(q)
                    f.actors[i].y = 42 + 46 * 4 * z * (1 - z); f.actors[i].rot = Int(q) == 1 ? 2 * .pi * z : 0
                    f.actors[star].sy = 1 - 0.22 * max(0, 1 - min(z, 1 - z) * 6)
                }
                f.actors[i].mood = .happy
            }
        case .totem: // stack up, wobble, hop down
            func up(_ a: Double, _ b: Double) -> Double { smooth((u - a) / 0.7) - smooth((u - b) / 0.7) }
            let wob = sin(u * 5) * 4 * (up(2.4, 5.6))
            f.actors[mid].y = 0; f.actors[mid].rot = 0; hands(mid, 0); f.actors[mid].step = 0
            for (i, on, h, side) in [(mid - 1, up(0.6, 6.3), 43.0, 1.0), (mid + 1, up(1.7, 5.6), 86.0, 1.7)] {
                f.actors[i].x += (home[mid] - home[i]) * on + wob * side * on; f.actors[i].y = f.actors[i].y * (1 - on) + h * on
                if on > 0 { f.actors[i].rot = wob * 0.015; hands(i, on > 0.9 ? 0 : 1); f.actors[i].step = on > 0.9 ? 3 : 0 }
            }
            for i in 0..<count where abs(i - mid) > 1 { f.actors[i].flip = i > mid; hands(i, Int(u * 5) % 2 == 0 ? 1 : 0); if up(2.4, 5.6) > 0.5 { f.actors[i].mood = .wow } }
        case .leapfrog: // end dancer hurdles the whole line, there and back
            let v = u < 4 ? line((u - 0.4) / 3.2) : 1 - line((u - 4.4) / 3.2)
            let x = home[0] + (home[last] - home[0]) * v
            for i in 1..<count {
                let d = abs(x - home[i]) / 40, duck = max(0, 1 - d) * e
                f.actors[i].sy = 1 - 0.3 * duck; if duck > 0.1 { f.actors[i].y = 0; f.actors[i].rot = 0; hands(i, -1); f.actors[i].mood = .wow }
            }
            f.actors[0].x = x; f.actors[0].y = 60 * min(1, min(v, 1 - v) * 2 * Double(last)) * (0.75 + 0.25 * abs(cos(.pi * v * Double(last))))
            f.actors[0].rot = 0; f.actors[0].flip = u > 4; hands(0, 1); f.actors[0].step = 0
        case .ball:
            let order = Array(0..<count) + (0..<last).reversed(), hops = Double(2 * last), q = min(hops - 0.001, max(0, (u - 0.4) / 7.2 * hops)), k = Int(q), z = q - Double(k)
            let a = order[k], b = order[k + 1]
            for i in 0..<count {
                f.actors[i].flip = home[i] > home[a] + (home[b] - home[a]) * z
                let hit = (i == a ? max(0, 1 - z * 3) : 0) + (i == b ? max(0, 1 - (1 - z) * 3) : 0)
                if hit > 0 { f.actors[i].y = 12 * hit; hands(i, 1) } else { f.actors[i].y *= 0.5; hands(i, 0) }
            }
            if u > 0.2, u < sceneLen - 0.2 { f.props.append(Prop(look: .ball, x: home[a] + (home[b] - home[a]) * z, y: 78 + 30 * 4 * z * (1 - z), alpha: min(1, (u - 0.2) * 4, (sceneLen - 0.2 - u) * 4))) }
        case .twirl:
            for i in 0..<count {
                let c = cos(2 * .pi * (u * 0.5)) // paper-doll spin, all together
                f.actors[i].sx = e < 1 ? 1 : max(0.15, abs(c)); f.actors[i].flip = e < 1 ? false : c < 0
                f.actors[i].y = abs(sin(.pi * (u + Double(i % 2) * 0.5))) * 16 * e; hands(i, 1); f.actors[i].rot = 0
            }
        }
    }
}
