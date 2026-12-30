import SwiftUI

struct TopScreen: View {
    let size: CGSize
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    /// Whole sprite pixels only, so the art stays crisp at any window size.
    private var px: CGFloat { size.height < 290 || size.width < 560 ? 2 : size.height < 480 || size.width < 800 ? 3 : size.height < 800 ? 4 : 5 }
    var body: some View {
        ZStack(alignment: .bottom) {
            Stripes()
            if con.showStats { StatsPage() } else {
                VStack(spacing: 0) {
                    Group {
                        switch con.screen {
                        case .room, .form: LogPage()
                        case .shop, .editItem: PursePage()
                        default: TitlePage()
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    Stage(mode: con.stageMode, hero: con.hero, px: px)
                }
            }
            if let d = store.lastDeleted {
                HStack {
                    Text("Erased \(Fmt.dur(d.seconds)) from \(con.roomName(d.room))").lineLimit(1)
                    Spacer()
                    Button("Undo") { store.undoDelete(); con.play(.send) }.buttonStyle(TouchButton(height: 28))
                }.foregroundStyle(.white).padding(.horizontal, 12).frame(height: 44).background(Pal.notice)
            } else if let e = store.saveError {
                Text(e).multilineTextAlignment(.center).foregroundStyle(.white).padding(6).frame(maxWidth: .infinity, minHeight: 36).background(Pal.alarm)
            } else if let e = store.loadNote {
                HStack {
                    Text(e).fixedSize(horizontal: false, vertical: true); Spacer()
                    Button("OK") { store.dismissNote() }.buttonStyle(TouchButton(height: 28))
                }.foregroundStyle(.white).padding(.horizontal, 12).frame(minHeight: 44).background(Pal.alarm)
            }
            if let p = con.party { Confetti(began: p).id(p) }
        }
        .font(.pixel()).foregroundStyle(Pal.ink).frame(width: size.width, height: size.height).clipped()
    }
}

struct TitlePage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        ViewThatFits(in: [.horizontal, .vertical]) { page(12, true); page(7, true); page(7, false); page(4, false) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func page(_ big: Int, _ friends: Bool) -> some View {
        let today = store.total(on: clock.now), goal = max(1, store.settings.goalMin * 60), grown = today / 1500
        return VStack(spacing: 10) {
            Text("PomoChat").font(.pixel(big))
            Text(today == 0 ? "Hi \(store.settings.name)! Pick a room." : "\(Fmt.dur(today)) today, goal is \(Fmt.dur(goal))").lineLimit(1)
            HStack(spacing: 2) {
                ForEach(Array(cells(goal).enumerated()), id: \.offset) { _, c in Rectangle().fill(c.map { Pal.edge($0) } ?? Pal.track).frame(width: 16, height: 14) }
            }.padding(6).box(Pal.paper)
                .accessibilityElement().accessibilityLabel("Daily goal, \(min(100, today * 100 / goal)) percent")
            if friends, con.stageMode != .dance {
                HStack(spacing: 4) {
                    if grown == 0 { Text("Every 25 minutes earns a coin").foregroundStyle(Pal.soft) }
                    ForEach(0..<min(grown, 12), id: \.self) { i in Mascot(kind: Kind.allCases[i % Kind.allCases.count], mood: .happy) }
                    if grown > 12 { Text("+\(grown - 12)") }
                }.frame(height: 36)
            }
        }.padding(.vertical, 6)
    }
    /// The goal bar fills with the colors of whatever you worked on.
    func cells(_ goal: Int) -> [Int?] {
        let day = store.rooms(on: clock.now), n = 24
        var out: [Int?] = [], sum = 0
        for r in store.settings.rooms {
            sum += day[r.id] ?? 0
            while out.count < min(n, sum * n / goal) { out.append(r.color) }
        }
        return out + Array(repeating: nil, count: n - out.count)
    }
}

struct PursePage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        ViewThatFits(in: [.horizontal, .vertical]) { page(14); page(8); page(4) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func page(_ big: CGFloat) -> some View {
        let left = store.toNextCoin
        return VStack(spacing: 10) {
            HStack(spacing: 16) { Coin(px: big); Text("\(store.coins)").font(.pixel(Int(big))) }
                .accessibilityElement().accessibilityLabel(Fmt.count(store.coins, "coin"))
            HStack(spacing: 2) {
                ForEach(0..<25, id: \.self) { i in Rectangle().fill(i < (1500 - left) / 60 ? Color(0xFFD23F) : Pal.track).frame(width: 12, height: 12) }
            }.padding(6).box(Pal.paper).accessibilityHidden(true)
            Text("\(Fmt.count(Int((Double(left) / 60).rounded(.up)), "more minute")) of work to your next coin").lineLimit(1).foregroundStyle(Pal.soft)
        }.padding(.vertical, 6)
    }
}

struct LogPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) var still
    @State private var limit = 100
    var body: some View {
        let all = con.entries(room: con.room), items = Array(all.suffix(limit))
        HStack(spacing: 0) {
            // One tick per message, like the strip beside a DS chat.
            Canvas { c, s in // as many as fit
                for (i, e) in items.suffix(max(0, Int((s.height - 22) / 6))).enumerated() {
                    c.fill(Path(CGRect(x: 6, y: 12 + i * 6, width: 12, height: 4)), with: .color(tick(e)))
                }
            }.frame(width: 24).frame(maxHeight: .infinity).background(Pal.soft.opacity(0.35)).accessibilityHidden(true)
            ScrollViewReader { sv in
                ScrollView {
                    // Not lazy: lazy rows can come up blank when the view opens at the bottom.
                    VStack(spacing: 8) {
                        if all.count > items.count { Button("Show earlier") { con.play(.tap); limit += 200 }.buttonStyle(TouchButton(height: 28)) }
                        ForEach(items) { e in row(e).id(e.id) }
                    }.padding([.horizontal, .top], 10)
                }
                .contentMargins(.bottom, 10, for: .scrollContent)
                .defaultScrollAnchor(.bottom)
                .id(con.room)
                .onChange(of: con.stageMode) { if let l = all.last { DispatchQueue.main.async { sv.scrollTo(l.id, anchor: .bottom) } } }
                .onChange(of: con.scrollTo) { _, t in
                    guard let t, let i = all.firstIndex(where: { $0.id == t }) else { return }
                    limit = max(limit, all.count - i + 10)   // past work can land far up the log
                    DispatchQueue.main.async { withAnimation(still ? nil : .easeOut(duration: 0.2)) { sv.scrollTo(t, anchor: .bottom) } }
                }
            }
        }
        .onChange(of: con.room) { limit = 100 }
    }
    func tick(_ e: Entry) -> Color {
        switch e { case .msg(let s): return Pal.edge(con.color(s.room)); case .notice(let n): return n.who == nil ? Pal.notice : Color(0xF0437A); case .day: return Pal.notice }
    }
    @ViewBuilder func row(_ e: Entry) -> some View {
        switch e {
        case .day(let d):
            HStack { Text(Fmt.day(d)); Spacer(); 
                let t = store.total(on: d, room: con.room)
                if t > 0 { Text("\(Fmt.dur(t)) here") }
            }
                .foregroundStyle(.white).padding(.horizontal, 10).frame(height: 26).background(PixelBox().fill(Pal.notice))
        case .notice(let n) where n.who == nil:
            Text(n.text).foregroundStyle(Pal.noticeText).lineLimit(1)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 26, alignment: .leading).background(PixelBox().fill(Pal.notice))
        case .notice(let n):
            HStack(spacing: 8) {
                Mascot(kind: n.who ?? .tomato)
                Text(n.text).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 5).box(Pal.paper, border: Color(0xF0437A))
                Spacer(minLength: 0)
            }
        case .msg(let s): MessageRow(s: s)
        }
    }
}

struct MessageRow: View {
    let s: Session
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var hover = false
    var body: some View {
        let c = con.color(s.room)
        Button { con.openForm(editing: s) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(store.settings.name).lineLimit(1).foregroundStyle(Pal.onAccent(c)).padding(.horizontal, 10).frame(height: 26).background(Pal.accent(c))
                    Text(Fmt.dur(s.seconds)).fixedSize()
                    Spacer(minLength: 0)
                    Text(hover ? "Edit" : "\(Fmt.time(s.start)) – \(Fmt.time(s.end))").fixedSize().foregroundStyle(Pal.soft).padding(.trailing, 10)
                }
                if !s.note.isEmpty { Text(s.note).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 6) }
                if let d = s.doodle, let img = Doodle.cached(d, dark: scheme == .dark) {
                    Image(decorative: img, scale: 0.5).interpolation(.none).padding(.horizontal, 10).padding(.vertical, 6)
                }
            }
            .padding(2).frame(maxWidth: .infinity, alignment: .leading)
            .box(Pal.paper, border: hover ? Pal.ink : Pal.edge(c)).clipShape(PixelBox()).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityHint("Edit this session")
        .contextMenu { Button("Edit") { con.openForm(editing: s) }; Button("Delete", role: .destructive) { con.erase(s.id) } }
    }
}

struct StatsPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var hover: Int?
    var body: some View {
        let cal = Calendar.current
        let days = store.week(ending: cal.date(byAdding: .day, value: con.weekOffset * 7, to: Date())!)
        let totals = days.map { store.total(on: $0) }
        let peak = max(totals.max() ?? 0, 3600), best = totals.firstIndex(of: totals.max()!)
        VStack(spacing: 10) {
            HStack {
                Button("◀") { con.moveWeek(-1) }.accessibilityLabel("Previous week")
                Text("\(Fmt.day(days[0])) – \(Fmt.day(days[6]))").lineLimit(1)
                Button("▶") { con.moveWeek(1) }.disabled(con.weekOffset == 0).accessibilityLabel("Next week")
                Spacer(minLength: 4)
                Text("\(Fmt.dur(totals.reduce(0, +))) total").fixedSize()
            }.buttonStyle(TouchButton(height: 28, pad: 8))
            HStack(alignment: .top, spacing: 12) {
                GeometryReader { g in
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            VStack(spacing: 4) {
                                Spacer(minLength: 0)
                                if hover == i || (hover == nil && i == best && totals[i] > 0) {
                                    // End days lean inward so the label stays on the chart.
                                    Text(Fmt.dur(totals[i])).fixedSize().frame(width: (g.size.width - 16) / 7, alignment: i == 0 ? .leading : i == 6 ? .trailing : .center)
                                }
                                DayBar(parts: parts(days[i]), height: totals[i] == 0 ? 2 : max(8, CGFloat(totals[i]) / CGFloat(peak) * (g.size.height - 74)))
                                    .frame(width: min(56, max(20, (g.size.width / 7 * 0.55 / 2).rounded() * 2)))
                                Text(cal.veryShortWeekdaySymbols[cal.component(.weekday, from: days[i]) - 1])
                                    .foregroundStyle(cal.isDateInToday(days[i]) ? Pal.onInk : Pal.ink).frame(width: 24, height: 22)
                                    .background(cal.isDateInToday(days[i]) ? Pal.ink : .clear)
                            }
                            .frame(width: (g.size.width - 16) / 7).frame(maxHeight: .infinity).contentShape(Rectangle())
                            .onHover { hover = $0 ? i : (hover == i ? nil : hover) }
                            .accessibilityElement().accessibilityLabel("\(Fmt.day(days[i])), \(Fmt.dur(totals[i])). " + parts(days[i]).map { "\(con.roomName($0.room)) \(Fmt.dur($0.seconds))" }.joined(separator: ", "))
                        }
                    }.padding(8)
                }.box(Pal.paper)
                VStack(alignment: .leading, spacing: 6) {
                    // Names the colors. Point at a bar and it breaks down that day instead.
                    Text(hover.map { Fmt.day(days[$0]) } ?? "These 7 days").foregroundStyle(Pal.soft)
                    let rows = store.settings.rooms.map { r in (r, hover.map { store.total(on: days[$0], room: r.id) } ?? store.total(from: days[0], days: 7, room: r.id)) }
                        .filter { $0.1 > 0 || (hover == nil && !$0.0.closed) }.sorted { $0.1 > $1.1 }
                    PixelScroll {
                        VStack(spacing: 4) {
                            ForEach(rows, id: \.0.id) { r, t in
                                HStack(spacing: 8) {
                                    Color.clear.frame(width: 14, height: 14).box(Pal.edge(r.color), steps: 1)
                                    Text(con.roomName(r.id)).lineLimit(1); Spacer(minLength: 4); Text(Fmt.dur(t)).fixedSize()
                                }.frame(height: 22)
                            }
                        }
                    }.frame(maxHeight: .infinity)
                    Rectangle().fill(Pal.track).frame(height: 2)
                    HStack { Text("Streak"); Spacer(); Text(store.streak == 1 ? "1 day" : "\(store.streak) days") }
                    HStack { Text("All time"); Spacer(); Text(Fmt.dur(store.allTime)) }
                }.padding(12).frame(width: 236).frame(maxHeight: .infinity).box(Pal.paper)
            }
        }.padding(14).frame(maxWidth: 1000).frame(maxWidth: .infinity)
    }
    func parts(_ d: Date) -> [DayBar.Part] {
        let t = store.rooms(on: d)
        return store.settings.rooms.compactMap { r in t[r.id].flatMap { $0 > 0 ? DayBar.Part(room: r.id, color: r.color, seconds: $0) : nil } }
    }
}

/// One day, stacked by project from the bottom up in room order, so a color keeps its place.
struct DayBar: View {
    struct Part: Equatable { let room: Int, color: Int, seconds: Int }
    let parts: [Part]
    let height: CGFloat
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Pal.line))
            let all = max(1, parts.reduce(0) { $0 + $1.seconds })
            var done = 0, low = s.height
            for p in parts {
                done += p.seconds
                let top = s.height - (s.height * CGFloat(done) / CGFloat(all) / 2).rounded() * 2
                if low - top > 2 { c.fill(Path(CGRect(x: 2, y: top + 2, width: s.width - 4, height: low - top - 2)), with: .color(Pal.edge(p.color))) }
                low = top
            }
        }.frame(height: (height / 2).rounded() * 2)
    }
}

struct Confetti: View {
    let began: Date
    @Environment(\.accessibilityReduceMotion) var still
    @State private var over = false
    var body: some View {
        if !still && !over {
            TimelineView(.animation) { tl in
                Canvas { c, s in
                    let t = tl.date.timeIntervalSince(began)
                    for i in 0..<70 {
                        let a = Double(i * 7919 % 997) / 997, b = Double(i * 6271 % 991) / 991
                        let y = -20 + (t - a * 0.8) * (150 + 130 * b)
                        let x = b * s.width + sin(t * 4 + a * 9) * 14
                        let p = CGRect(x: (x / 4).rounded() * 4, y: (y / 4).rounded() * 4, width: 8, height: i % 2 == 0 ? 8 : 4)
                        c.fill(Path(p), with: .color(Color(Pal.swatches[[2, 4, 5, 8, 10, 15][i % 6]])))
                    }
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
                .task { try? await Task.sleep(for: .seconds(4)); over = true }
        }
    }
}
