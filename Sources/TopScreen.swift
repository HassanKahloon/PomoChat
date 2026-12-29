import SwiftUI

struct TopScreen: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        ZStack(alignment: .bottom) {
            Stripes()
            if con.showStats { StatsPage() } else {
                VStack(spacing: 0) {
                    Group { if con.screen == .room || con.screen == .form { LogPage() } else { TitlePage() } }.frame(maxHeight: .infinity)
                    Stage(mode: con.stageMode, hero: con.hero)
                }
            }
            if let d = store.lastDeleted {
                HStack {
                    Text("Erased \(Fmt.dur(d.seconds)) from \(con.roomName(d.room))").lineLimit(1)
                    Spacer()
                    Button("Undo") { store.undoDelete(); con.play(.send) }.buttonStyle(TouchButton(height: 28))
                }.foregroundStyle(.white).padding(.horizontal, 12).frame(height: 44).background(Pal.notice)
            } else if let e = store.saveError {
                Text(e).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 36).background(Pal.warn)
            }
            if let p = con.party { Confetti(began: p).id(p) }
        }
        .font(.pixel()).foregroundStyle(Pal.ink).frame(width: 640, height: 336).clipped()
    }
}

struct TitlePage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        let today = store.total(on: clock.now), goal = max(1, store.settings.goalMin * 60), grown = today / 1500
        VStack(spacing: 10) {
            Text("PomoChat").font(.pixel(7))
            Text(today == 0 ? "Hi \(store.settings.name)! Pick a room." : "\(Fmt.dur(today)) today, goal is \(Fmt.dur(goal))").lineLimit(1)
            HStack(spacing: 2) {
                ForEach(0..<24, id: \.self) { i in
                    Rectangle().fill(Double(i) < (Double(today) / Double(goal) * 24).rounded(.down) ? Pal.accent(store.settings.color) : Pal.stripe).frame(width: 16, height: 14)
                }
            }.padding(6).box(Pal.paper)
                .accessibilityElement().accessibilityLabel("Daily goal, \(min(100, today * 100 / goal)) percent")
            if con.stageMode != .dance {
                HStack(spacing: 4) {
                    if grown == 0 { Text("Every 25 minutes grows a new friend").foregroundStyle(Pal.soft) }
                    ForEach(0..<min(grown, 14), id: \.self) { i in Mascot(kind: Kind.allCases[i % Kind.allCases.count], mood: .happy) }
                    if grown > 14 { Text("+\(grown - 14)") }
                }.frame(height: 36)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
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
            VStack(spacing: 2) {
                ForEach(items.suffix(con.stageMode == .dance ? 24 : 36)) { e in
                    Rectangle().fill(tick(e)).frame(width: 12, height: 4)
                }
                Spacer(minLength: 0)
            }.padding(.vertical, 12).frame(width: 24).frame(maxHeight: .infinity).background(Pal.soft.opacity(0.35)).accessibilityHidden(true)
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
        switch e { case .msg: return Pal.accent(store.settings.color); case .notice(let n): return n.who == nil ? Pal.notice : Color(0xF0437A); case .day: return Pal.notice }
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
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var hover = false
    var body: some View {
        let c = store.settings.color
        Button { con.openForm(editing: s) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(store.settings.name).lineLimit(1).foregroundStyle(Pal.onAccent(c)).padding(.horizontal, 10).frame(height: 26).background(Pal.accent(c))
                    Text(Fmt.dur(s.seconds))
                    Spacer()
                    Text(hover ? "Edit" : "\(Fmt.time(s.start)) – \(Fmt.time(s.end))").foregroundStyle(Pal.soft).padding(.trailing, 10)
                }
                if !s.note.isEmpty { Text(s.note).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 6) }
                if let d = s.doodle, let img = Doodle.cached(d) {
                    Image(decorative: img, scale: 0.5).interpolation(.none).padding(.horizontal, 10).padding(.vertical, 6)
                }
            }
            .padding(2).frame(maxWidth: .infinity, alignment: .leading)
            .box(Pal.paper, border: hover ? Pal.ink : Pal.accent(c)).clipShape(PixelBox()).contentShape(Rectangle())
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
        let peak = max(totals.max() ?? 0, 3600), sum = totals.reduce(0, +), best = totals.firstIndex(of: totals.max()!)
        VStack(spacing: 10) {
            HStack {
                Button("◀") { con.moveWeek(-1) }.accessibilityLabel("Previous week")
                Text("\(Fmt.day(days[0])) – \(Fmt.day(days[6]))").lineLimit(1)
                Button("▶") { con.moveWeek(1) }.disabled(con.weekOffset == 0).accessibilityLabel("Next week")
                Spacer()
                Text("\(Fmt.dur(sum)) total")
            }.buttonStyle(TouchButton(height: 28, pad: 8))
            HStack(alignment: .top, spacing: 12) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            if hover == i || (hover == nil && i == best && totals[i] > 0) { Text(Fmt.dur(totals[i])).fixedSize() }
                            ZStack {
                                Rectangle().fill(Pal.ink)
                                Rectangle().fill(Pal.accent(store.settings.color)).padding([.horizontal, .top], 2)
                            }.frame(width: 24, height: totals[i] == 0 ? 2 : max(6, (CGFloat(totals[i]) / CGFloat(peak) * 154 / 2).rounded() * 2))
                            Text(cal.veryShortWeekdaySymbols[cal.component(.weekday, from: days[i]) - 1])
                                .foregroundStyle(cal.isDateInToday(days[i]) ? .white : Pal.ink).frame(width: 24, height: 22)
                                .background(cal.isDateInToday(days[i]) ? Pal.ink : .clear)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                        .onHover { hover = $0 ? i : (hover == i ? nil : hover) }
                        .accessibilityElement().accessibilityLabel("\(Fmt.day(days[i])), \(Fmt.dur(totals[i]))")
                    }
                }.padding(8).frame(width: 350, height: 230).box(Pal.paper)
                VStack(alignment: .leading, spacing: 8) {
                    let rows = store.settings.rooms.map { ($0, store.total(from: days[0], days: 7, room: $0.id)) }
                        .filter { $0.1 > 0 || !$0.0.closed }.sorted { $0.1 > $1.1 }
                    PixelScroll {
                        VStack(spacing: 4) {
                            ForEach(rows, id: \.0.id) { r, t in
                                HStack(spacing: 6) { Mascot(kind: r.mascot, px: 1); Text(con.roomName(r.id)).lineLimit(1); Spacer(); Text(Fmt.dur(t)).fixedSize() }.frame(height: 22)
                            }
                        }
                    }.frame(height: 130)
                    Rectangle().fill(Pal.stripe).frame(height: 2)
                    HStack { Text("Streak"); Spacer(); Text(store.streak == 1 ? "1 day" : "\(store.streak) days") }
                    HStack { Text("All time"); Spacer(); Text(Fmt.dur(store.sessions.reduce(0) { $0 + $1.seconds })) }
                }.padding(12).frame(maxWidth: .infinity, minHeight: 230, alignment: .top).box(Pal.paper)
            }
            Text("Point at a bar to see its time").foregroundStyle(Pal.soft)
        }.padding(14)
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
