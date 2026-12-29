import SwiftUI

struct BottomScreen: View {
    @EnvironmentObject var con: Console
    var body: some View {
        ZStack {
            Stripes()
            switch con.screen {
            case .lobby: LobbyPage()
            case .room: RoomPage()
            case .form: FormPage()
            case .settings: SettingsPage()
            }
        }.font(.pixel()).foregroundStyle(Pal.ink).frame(width: 480, height: 340).clipped()
    }
}

struct Header<Right: View>: View {
    let title: String
    @ViewBuilder var right: Right
    var body: some View {
        HStack { Text(title).lineLimit(1); Spacer(); right }
            .foregroundStyle(.white).padding(.horizontal, 10).frame(height: 32).background(Pal.soft)
    }
}

struct LobbyPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        let c = store.settings.color
        VStack(spacing: 0) {
            Header(title: "Choose a chat room") { EmptyView() }
            VStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { r in
                    Button { con.enter(r) } label: {
                        HStack(spacing: 12) {
                            Text(con.letter(r)).foregroundStyle(Pal.onAccent(c)).frame(width: 32, height: 32).background(PixelBox().fill(Pal.accent(c)))
                            Text(con.roomName(r)).lineLimit(1)
                            Spacer()
                            if store.timer.phase == .focus, store.timer.room == r { Text("♪ Live").foregroundStyle(Pal.warn) }
                            let t = store.total(on: Date(), room: r)
                            Text(t == 0 ? "Empty today" : "\(Fmt.dur(t)) today").foregroundStyle(t == 0 ? Pal.soft : Pal.ink)
                        }
                    }.buttonStyle(TouchButton(fill: con.room == r ? Color(0xFFF6CF) : Pal.paper, height: 48, pad: 8, stretch: true))
                }
            }.padding(12)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button("Log past work") { con.openForm() }
                Button("Settings") { con.play(.tap); con.screen = .settings }
            }.buttonStyle(TouchButton(height: 36, stretch: true)).padding([.horizontal, .bottom], 12)
        }
    }
}

struct RoomPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        let t = store.timer, c = store.settings.color
        let elsewhere = t.phase == .focus && t.room != con.room
        VStack(spacing: 0) {
            Header(title: "\(con.letter(con.room))  \(con.roomName(con.room))") {
                HStack(spacing: 6) {
                    tab("Pomodoro", .pomo); tab("Stopwatch", .stopwatch)
                }.disabled(t.active)
            }
            if elsewhere {
                VStack(spacing: 14) {
                    Tomo(mood: .focus)
                    Text("Your timer is running in \(con.roomName(t.room)).")
                    HStack {
                        Button("Go there") { con.enter(t.room) }.buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c)))
                        Button("Bring it here") { store.moveTimer(to: con.room); con.play(.enter) }.buttonStyle(TouchButton())
                    }
                }.frame(maxHeight: .infinity)
            } else {
                TimerFace().frame(height: 100)
                Paper().padding(.horizontal, 8)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button(primary) { con.timerButton() }.buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c), height: 38, stretch: true))
                    if t.phase == .focus {
                        Button("Finish and log") { store.finish() }.buttonStyle(TouchButton(height: 38, stretch: true))
                        if !t.running { Button("Discard") { store.discard() }.buttonStyle(TouchButton(height: 38)) }
                    }
                    if t.phase == .breakReady || t.phase == .rest { Button("Skip break") { store.skipBreak() }.buttonStyle(TouchButton(height: 38, stretch: true)) }
                }.padding(.horizontal, 8).padding(.bottom, 10)
            }
        }
    }
    var primary: String {
        let t = store.timer
        switch t.phase {
        case .idle: return "Start"
        case .breakReady: return "Start break"
        case .focus, .rest: return t.running ? "Pause" : "Resume"
        }
    }
    func tab(_ s: String, _ m: Mode) -> some View {
        let on = store.timer.mode == m
        return Button(s) { con.play(.tap); store.setMode(m) }.buttonStyle(.plain).padding(.horizontal, 8).frame(height: 24)
            .foregroundStyle(on ? Pal.ink : .white).background(PixelBox().fill(on ? Pal.paper : .clear))
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct TimerFace: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        let t = store.timer, s = store.settings
        let gone = t.elapsed(Date())
        let shown = t.countsUp ? Int(gone) : t.active || t.phase == .breakReady ? max(0, Int((t.target - gone).rounded(.up)))
            : t.mode == .stopwatch ? 0 : s.focusMin * 60
        let part = t.countsUp ? gone.truncatingRemainder(dividingBy: 1500) / 1500 : t.active ? gone / max(1, t.target) : 0
        HStack(spacing: 14) {
            Tomo(mood: mood)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    Text(Fmt.clock(shown)).font(.pixel(shown >= 3600 ? 5 : 6)).fixedSize().accessibilityLabel("Timer \(Fmt.dur(shown))")
                    if t.phase == .idle && t.mode == .pomo {
                        Button("-") { step(-5) }.disabled(s.focusMin <= 5).accessibilityLabel("Five minutes less")
                        Button("+") { step(5) }.disabled(s.focusMin >= 180).accessibilityLabel("Five minutes more")
                    }
                }.buttonStyle(TouchButton(height: 30, pad: 10)).fixedSize().frame(height: 50)
                HStack(spacing: 2) {
                    ForEach(0..<20, id: \.self) { i in
                        Rectangle().fill(Double(i) < part * 20 ? Pal.accent(s.color) : Pal.stripe).frame(width: 8, height: 8)
                            .overlay(Rectangle().stroke(Pal.soft.opacity(0.4), lineWidth: 0.5))
                    }
                }.accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Text(status).multilineTextAlignment(.trailing).foregroundStyle(Pal.soft)
        }.padding(.horizontal, 14)
    }
    func step(_ d: Int) { con.play(.tap); store.settings.focusMin = min(180, max(5, (store.settings.focusMin + d) / 5 * 5)) }
    var mood: Mood {
        let t = store.timer, blink = Int(clock.now.timeIntervalSince1970) % 5 == 0
        switch t.phase {
        case .focus: return t.running ? .focus : (blink ? .blink : .awake)
        case .rest: return .asleep
        case .breakReady: return .happy
        case .idle: return blink ? .blink : .awake
        }
    }
    var status: String {
        let t = store.timer
        switch t.phase {
        case .rest: return t.running ? "On a\nbreak" : "Paused"
        case .breakReady: return "Break\ntime!"
        case .focus where !t.running: return "Paused"
        case .focus where t.mode == .stopwatch: return "Working"
        case .idle where t.mode == .stopwatch: return "Count\nup"
        default: return "Round\n\(store.currentRound) of \(max(1, store.settings.rounds))"
        }
    }
}

/// The message you're writing while you work. It gets sent with the session.
struct Paper: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var pad: Pad
    var body: some View {
        let c = store.settings.color
        HStack(spacing: 6) {
            VStack(spacing: 4) {
                tool("Pen", .pen); tool("Rainbow pen", .rainbow); tool("Eraser", .eraser)
                Button { con.play(.tap); pad.fat.toggle() } label: { Rectangle().fill(Pal.ink).frame(width: pad.fat ? 10 : 4, height: pad.fat ? 10 : 4).frame(width: 30, height: 24) }
                    .help("Line size").accessibilityLabel(pad.fat ? "Thick line" : "Thin line")
                Button { con.play(.back); pad.clear(); store.draftDoodle = nil } label: { Text("✕").frame(width: 30, height: 24) }
                    .help("Clear the doodle").accessibilityLabel("Clear doodle")
            }.buttonStyle(ToolKey())
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(store.settings.name).lineLimit(1).frame(maxWidth: 130).fixedSize().foregroundStyle(Pal.onAccent(c)).padding(.horizontal, 8).frame(height: 26).background(Pal.accent(c))
                    TextField("What are you working on?", text: $store.draftNote).textFieldStyle(.plain)
                }.frame(height: 26)
                ZStack {
                    Canvas { g, s in
                        for y in stride(from: 26.0, to: s.height, by: 28) { g.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 2)), with: .color(Pal.rule)) }
                    }
                    if let i = pad.image { Image(decorative: i, scale: 0.5).interpolation(.none) }
                }
                .frame(width: CGFloat(Doodle.w * 2), height: CGFloat(Doodle.h * 2)).clipped().contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { pad.drag(to: $0.location) }
                    .onEnded { _ in pad.lift(); store.draftDoodle = Doodle.encode(pad.grid) })
                .accessibilityLabel("Doodle area")
            }.padding(2).frame(width: 424, height: 142).box(Pal.paper, border: Pal.accent(c)).clipShape(PixelBox())
        }
    }
    func tool(_ name: String, _ t: Pad.Tool) -> some View {
        Button { con.play(.tap); pad.tool = t } label: {
            Canvas { g, _ in
                func r(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: Color) { g.fill(Path(CGRect(x: x * 2, y: y * 2, width: w * 2, height: h * 2)), with: .color(c)) }
                if t == .eraser { r(1, 3, 8, 5, Pal.ink); r(2, 4, 3, 3, Color(0xFB8AFB)); r(5, 4, 3, 3, .white) }
                else {
                    let cols = t == .pen ? Array(repeating: Pal.ink, count: 8) : [0xE62832, 0xE62832, 0xF58C00, 0xF58C00, 0x00A54B, 0x00A54B, 0x006EE6, 0x006EE6].map { Color($0) }
                    for i in 0..<8 { r(8 - i, i + 1, 2, 1, cols[i]) }
                }
            }.frame(width: 20, height: 20).frame(width: 30, height: 24)
        }.background(PixelBox().fill(pad.tool == t ? Color(0xFFDC5E) : .clear)).help(name).accessibilityLabel(name).accessibilityAddTraits(pad.tool == t ? .isSelected : [])
    }
}
struct ToolKey: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.background { ZStack { PixelBox().fill(Pal.ink); PixelBox().fill(Pal.paper.opacity(0.8)).padding(2) }.opacity(c.isPressed ? 0.6 : 0.25) }.contentShape(Rectangle())
    }
}

struct Field: View {
    @Binding var text: String
    var hint = "", limit = 200
    @FocusState private var on: Bool
    var submit: () -> Void = {}
    var body: some View {
        TextField(hint, text: $text).textFieldStyle(.plain).focused($on).onSubmit(submit)
            .onChange(of: text) { _, v in if v.count > limit { text = String(v.prefix(limit)) } }
            .padding(.horizontal, 10).frame(height: 32).box(on ? Color(0xFFF6CF) : Pal.paper)
    }
}

struct FormPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var picking = false
    var body: some View {
        let c = store.settings.color, f = con.form, problem = f.problem(now: Date())
        VStack(spacing: 0) {
            Header(title: f.editing == nil ? "Log past work" : "Edit session") { Text(con.roomName(f.room)).lineLimit(1) }
            VStack(spacing: 8) {
                line("Room") {
                    ForEach(0..<4, id: \.self) { r in
                        Button(con.letter(r)) { con.play(.tap); con.form.room = r }
                            .buttonStyle(TouchButton(fill: f.room == r ? Pal.accent(c) : Pal.paper, text: f.room == r ? Pal.onAccent(c) : Pal.ink, pad: 14))
                            .accessibilityLabel(con.roomName(r)).help(con.roomName(r))
                    }
                    Spacer()
                }
                line("Day") {
                    Button("◀") { move(-1) }.accessibilityLabel("Previous day")
                    Button { picking = true } label: { Text(Fmt.day(f.day)).frame(width: 150) }
                        .popover(isPresented: $picking) {
                            DatePicker("Day", selection: $con.form.day, in: ...Date(), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding()
                        }
                    Button("▶") { move(1) }.disabled(Calendar.current.isDateInToday(f.day)).accessibilityLabel("Next day")
                    Spacer()
                    Button("Today") { con.play(.tap); con.form.day = Date() }.disabled(Calendar.current.isDateInToday(f.day))
                }
                line("Started") {
                    Button("-") { start(-5) }.accessibilityLabel("Start five minutes earlier")
                    Field(text: $con.form.start, hint: "9:30 AM", submit: con.sendForm).frame(width: 130)
                    Button("+") { start(5) }.accessibilityLabel("Start five minutes later")
                    Spacer()
                }
                line("Worked") {
                    Button("-") { dur(-5) }.accessibilityLabel("Five minutes less")
                    Field(text: $con.form.dur, hint: "45m", submit: con.sendForm).frame(width: 100)
                    Button("+") { dur(5) }.accessibilityLabel("Five minutes more")
                    Spacer()
                    ForEach(["25m", "50m", "2h"], id: \.self) { d in Button(d) { con.play(.tap); con.form.dur = d }.buttonStyle(TouchButton(pad: 8)) }
                }
                line("Note") { Field(text: $con.form.note, hint: "What did you do?", submit: con.sendForm) }
                Text(problem ?? summary).foregroundStyle(problem == nil ? Pal.soft : Pal.warn).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
            }.buttonStyle(TouchButton()).padding(.horizontal, 12).padding(.top, 10)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button("Back") { con.pressB() }.buttonStyle(TouchButton(height: 38))
                if let e = f.editing { Button("Delete") { con.erase(e.id) }.buttonStyle(TouchButton(text: Pal.warn, height: 38)) }
                Button(f.editing == nil ? "Add to log" : "Save changes") { con.sendForm() }.disabled(problem != nil)
                    .buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c), height: 38, stretch: true))
            }.padding(.horizontal, 12).padding(.bottom, 10)
        }
    }
    var summary: String {
        let f = con.form
        guard let s = f.startDate, let n = f.seconds else { return "" }
        let end = "Ends \(Fmt.time(s.addingTimeInterval(Double(n))))"
        return store.overlaps(start: s, seconds: n, ignoring: f.editing?.id) ? "\(end), overlaps another session" : end
    }
    func line<V: View>(_ label: String, @ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 8) { Text(label).frame(width: 78, alignment: .leading); v() }.frame(height: 34)
    }
    func move(_ d: Int) {
        con.play(.tap)
        con.form.day = min(Date(), Calendar.current.date(byAdding: .day, value: d, to: con.form.day)!)
    }
    func start(_ d: Int) {
        con.play(.tap)
        let m = ((Fmt.parseTime(con.form.start) ?? 540) + d + 1440) % 1440
        // Noon-anchored so a daylight-saving gap can't break it; only the clock text is used.
        con.form.start = Fmt.time(Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date(timeIntervalSince1970: 1_700_000_000))!)
    }
    func dur(_ d: Int) { con.play(.tap); con.form.dur = Fmt.dur(min(1440, max(5, (Fmt.parseDuration(con.form.dur) ?? 25) + d)) * 60) }
}

struct SettingsPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var tab = 0
    var body: some View {
        VStack(spacing: 0) {
            Header(title: "Settings") {
                HStack(spacing: 6) {
                    ForEach(Array(["You", "Timer", "Rooms"].enumerated()), id: \.offset) { i, n in
                        Button(n) { con.play(.tap); tab = i }.buttonStyle(.plain).padding(.horizontal, 8).frame(height: 24)
                            .foregroundStyle(tab == i ? Pal.ink : .white).background(PixelBox().fill(tab == i ? Pal.paper : .clear))
                    }
                }
            }
            Group { if tab == 0 { you } else if tab == 1 { timer } else { rooms } }.padding(12)
            Spacer(minLength: 0)
            Button("Done") { con.pressB() }.buttonStyle(TouchButton(height: 36, stretch: true)).padding([.horizontal, .bottom], 12)
        }
    }
    var you: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text("Name").frame(width: 78, alignment: .leading); Field(text: $store.settings.name, hint: "Your name", limit: 12) }
            Text("Your color")
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(50), spacing: 6), count: 8), spacing: 6) {
                ForEach(0..<16, id: \.self) { i in
                    Button { con.play(.tap); store.settings.color = i } label: {
                        Text(store.settings.color == i ? "✓" : " ").foregroundStyle(Pal.onAccent(i)).frame(width: 50, height: 32).box(Pal.accent(i))
                    }.buttonStyle(.plain).accessibilityLabel(Pal.swatchNames[i]).help(Pal.swatchNames[i])
                }
            }
            Text("Console")
            HStack(spacing: 6) {
                ForEach(Pal.shells.indices, id: \.self) { i in
                    Button { con.play(.tap); store.settings.shell = i } label: {
                        Text(store.settings.shell == i ? "✓" : " ").foregroundStyle(Pal.shells[i].text).frame(width: 60, height: 32).box(Pal.shells[i].body)
                    }.buttonStyle(.plain).accessibilityLabel(Pal.shells[i].name).help(Pal.shells[i].name)
                }
            }
        }
    }
    var timer: some View {
        VStack(spacing: 6) {
            num("Focus", $store.settings.focusMin, 5, 5...180, Fmt.dur(store.settings.focusMin * 60))
            num("Short break", $store.settings.shortMin, 1, 1...60, Fmt.dur(store.settings.shortMin * 60))
            num("Long break", $store.settings.longMin, 5, 5...90, Fmt.dur(store.settings.longMin * 60))
            num("Rounds before long break", $store.settings.rounds, 1, 1...10, "\(store.settings.rounds)")
            num("Daily goal", $store.settings.goalMin, 15, 15...960, Fmt.dur(store.settings.goalMin * 60))
            HStack(spacing: 8) {
                Button(store.settings.autoBreak ? "✓ Auto-start breaks" : "Auto-start breaks") { con.play(.tap); store.settings.autoBreak.toggle() }
                Button(store.settings.sound ? "✓ Sound" : "Sound off") { store.settings.sound.toggle(); con.play(.tap) }
            }.buttonStyle(TouchButton(stretch: true)).padding(.top, 2)
        }
    }
    func num(_ label: String, _ v: Binding<Int>, _ step: Int, _ r: ClosedRange<Int>, _ shown: String) -> some View {
        HStack(spacing: 8) {
            Text(label); Spacer()
            Button("-") { con.play(.tap); v.wrappedValue = max(r.lowerBound, v.wrappedValue - step) }.disabled(v.wrappedValue <= r.lowerBound).accessibilityLabel("Less \(label)")
            Text(shown).frame(width: 84)
            Button("+") { con.play(.tap); v.wrappedValue = min(r.upperBound, v.wrappedValue + step) }.disabled(v.wrappedValue >= r.upperBound).accessibilityLabel("More \(label)")
        }.buttonStyle(TouchButton(height: 30)).frame(height: 32)
    }
    var rooms: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Name each room after a kind of work.")
            ForEach(0..<4, id: \.self) { i in
                HStack { Text(con.letter(i)).frame(width: 30); Field(text: Binding(get: { store.settings.rooms[i] }, set: { store.settings.rooms[i] = $0 }), hint: "Room \(con.letter(i))", limit: 14) }
            }
        }
    }
}
