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
            case .editRoom: EditRoomPage()
            case .shop: ShopPage()
            case .editItem: EditItemPage().id(con.draftItem.id)
            }
        }.font(.pixel()).foregroundStyle(Pal.ink).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
    }
}

struct Header<Right: View>: View {
    let title: String
    @ViewBuilder var right: Right
    var body: some View {
        HStack { Text(title).lineLimit(1); Spacer(); right }
            .foregroundStyle(.white).padding(.horizontal, 10).frame(height: 32).background(Pal.head)
    }
}

struct LobbyPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 0) {
            Header(title: "Choose a chat room") {
                Text(store.openRooms.count == 1 ? "1 room" : "\(store.openRooms.count) rooms")
                Button("+ New") { con.newRoom() }.buttonStyle(TouchButton(fill: Pal.gold, text: Pal.onLight, height: 26, pad: 8)).accessibilityLabel("New room")
            }
            PixelScroll {
                VStack(spacing: 10) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                        ForEach(store.openRooms) { RoomCard(room: $0) }
                        Button { con.newRoom() } label: {
                            ViewThatFits(in: .horizontal) {
                                HStack { Text("+ New room").fixedSize(); Spacer(); Mascot(kind: .mushroom); Mascot(kind: .leaf); Mascot(kind: .pill) }
                                HStack { Text("+ New room").fixedSize(); Spacer(); Mascot(kind: .mushroom) }
                            }
                        }.buttonStyle(TouchButton(fill: Pal.cream, height: 56, pad: 14, stretch: true))
                    }
                    if !store.closedRooms.isEmpty {
                        Text("Closed rooms").foregroundStyle(Pal.soft).frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(store.closedRooms) { r in
                            HStack(spacing: 10) {
                                Mascot(kind: r.mascot, mood: .asleep, px: 1).padding(3).box(Pal.accent(r.color), steps: 1); Text(con.roomName(r.id)).lineLimit(1); Spacer()
                                Button("Reopen") { con.play(.enter); store.reopenRoom(r.id) }.buttonStyle(TouchButton(height: 28))
                            }
                        }
                    }
                }.padding(.bottom, 4)
            }.padding(12)
        }
    }
}

struct RoomCard: View {
    let room: Room
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var hover = false
    var body: some View {
        let t = store.total(on: Date(), room: room.id), live = store.timer.phase == .focus && store.timer.room == room.id
        ZStack(alignment: .trailing) {
            Button { con.enter(room.id) } label: {
                HStack(spacing: 10) {
                    Mascot(kind: room.mascot, mood: hover || live ? .happy : .awake).frame(width: 44, height: 42).box(Pal.accent(room.color).opacity(1), steps: 1)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(con.roomName(room.id)).lineLimit(1)
                        ViewThatFits(in: .horizontal) {
                            Text(live ? "♪ Live now" : t == 0 ? "Empty today" : "\(Fmt.dur(t)) today").lineLimit(1)
                            Text(live ? "♪ Live" : t == 0 ? "Empty" : Fmt.dur(t)).lineLimit(1)
                        }.foregroundStyle(live ? Pal.warn : Pal.soft)
                    }
                    Spacer(minLength: 56)
                }
            }.buttonStyle(TouchButton(fill: hover ? Pal.cream : Pal.paper, height: 56, pad: 6, stretch: true))
            Button("Edit") { con.editRoom(room.id) }.buttonStyle(TouchButton(height: 28, pad: 8)).padding(.trailing, 10)
                .accessibilityLabel("Edit \(con.roomName(room.id))")
        }.onHover { hover = $0 }
    }
}

struct EditRoomPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        let new = con.draftRoom.id < 0, c = con.draftRoom.color, blank = con.draftRoom.name.trimmingCharacters(in: .whitespaces).isEmpty
        VStack(spacing: 0) {
            Header(title: new ? "New room" : "Edit room") { Text("\(con.draftRoom.mascot.label), \(Pal.swatchNames[c].lowercased())").lineLimit(1) }
            Page {
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text("Name").frame(width: 60, alignment: .leading); Field(text: $con.draftRoom.name, hint: "What kind of work is this?", limit: 16, ready: new, label: "Room name", submit: con.saveRoom) }
                    Text("Color")
                    SwatchGrid(picked: c, height: 24) { con.play(.tap); con.draftRoom.color = $0 }
                    Text("Who runs this room?")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 6) {
                        ForEach(Kind.allCases, id: \.self) { k in
                            let on = con.draftRoom.mascot == k
                            Button { con.play(.boing); con.draftRoom.mascot = k } label: { Mascot(kind: k, mood: on ? .happy : .awake) }
                                .buttonStyle(TouchButton(fill: on ? Pal.accent(c) : Pal.paper, height: 38, pad: 0, stretch: true))
                                .help(k.label).accessibilityLabel(k.label).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    if !new, !store.canClose(con.draftRoom.id) {
                        Text("You can't close your only room or one with a timer going.").foregroundStyle(Pal.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 12).padding(.top, 8)
            }
            HStack(spacing: 8) {
                Button("Back") { con.back() }.buttonStyle(TouchButton(height: 38))
                if !new { Button("Close room") { con.closeRoom() }.disabled(!store.canClose(con.draftRoom.id)).buttonStyle(TouchButton(text: Pal.warn, height: 38)).help("Hides the room. Its logged time stays.") }
                Button(new ? "Create room" : "Save changes") { con.saveRoom() }.disabled(blank)
                    .buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c), height: 38, stretch: true))
            }.frame(maxWidth: 736).padding(.horizontal, 12).padding(.vertical, 8)
        }
    }
}

struct ShopPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock   // coins can land while you browse
    var body: some View {
        VStack(spacing: 0) {
            Header(title: "Your shop") {
                Button("+ New") { con.editItem(nil) }.buttonStyle(TouchButton(fill: Pal.gold, text: Pal.onLight, height: 26, pad: 8)).accessibilityLabel("New item")
            }
            Page {
                VStack(spacing: 8) {
                    if store.shelf.isEmpty {
                        VStack(spacing: 12) {
                            Text("List something you'd like to work for,\nand how many coins it costs.").multilineTextAlignment(.center)
                            Button("+ Add your first item") { con.editItem(nil) }.buttonStyle(TouchButton(fill: Pal.cream, height: 40))
                        }.padding(.vertical, 40)
                    }
                    ForEach(store.shelf) { ItemRow(item: $0) }
                    if !store.purchases.isEmpty {
                        Text("Bought").foregroundStyle(Pal.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                        ForEach(store.purchases.reversed().prefix(50)) { p in
                            HStack(spacing: 8) {
                                Text(p.name).lineLimit(1); Spacer(minLength: 4)
                                Text(Fmt.day(p.date)).foregroundStyle(Pal.soft).fixedSize()
                                HStack(spacing: 4) { Coin(); Text("\(p.price)") }.fixedSize()
                                Button("Return") { con.play(.back); store.refund(p.id) }.buttonStyle(TouchButton(height: 28, pad: 8)).accessibilityLabel("Return \(p.name)").help("Give it back and get your coins back")
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }.padding(12)
            }
        }
    }
}

struct ItemRow: View {
    let item: ShopItem
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        let have = max(0, store.coins), can = have >= item.price
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name).lineLimit(1)
                GeometryReader { g in // how close you are
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Pal.track)
                        Rectangle().fill(Color(0xFFD23F)).frame(width: g.size.width * min(1, CGFloat(have) / CGFloat(item.price)))
                    }
                }.frame(height: 8)
            }
            HStack(spacing: 6) { Coin(); Text("\(item.price)") }.fixedSize().accessibilityElement().accessibilityLabel(Fmt.count(item.price, "coin"))
            Button("Edit") { con.editItem(item) }.buttonStyle(TouchButton(height: 32, pad: 8)).accessibilityLabel("Edit \(item.name)")
            Button(can ? "Buy" : "\(item.price - store.coins) to go") { con.buy(item) }.disabled(!can)
                .buttonStyle(TouchButton(fill: can ? Pal.gold : Pal.paper, text: can ? Pal.onLight : Pal.ink, height: 32, pad: 6)).fixedSize().accessibilityLabel(can ? "Buy \(item.name)" : "\(Fmt.count(item.price - store.coins, "more coin")) for \(item.name)")
        }.padding(.horizontal, 12).frame(height: 56).box(Pal.paper)
    }
}

struct EditItemPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var price = ""
    var body: some View {
        let new = !store.shop.contains { $0.id == con.draftItem.id }, n = Int(price.trimmingCharacters(in: .whitespaces)).flatMap { (1...9999).contains($0) ? $0 : nil }
        let ok = n != nil && !con.draftItem.name.trimmingCharacters(in: .whitespaces).isEmpty
        VStack(spacing: 0) {
            Header(title: new ? "New item" : "Edit item") { EmptyView() }
            Page {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("Item").frame(width: 60, alignment: .leading); Field(text: $con.draftItem.name, hint: "Boba, a new game, a day off", limit: 30, ready: new, label: "Item name", submit: save) }
                    HStack(spacing: 8) {
                        Text("Price").frame(width: 60, alignment: .leading)
                        Button("-") { step(-1) }.disabled((n ?? 1) <= 1).accessibilityLabel("One coin less")
                        Field(text: $price, hint: "4", limit: 4, label: "Price in coins", submit: save).frame(width: 84)
                        Button("+") { step(1) }.accessibilityLabel("One coin more")
                        Coin()
                        Text(n.map { "\(Fmt.dur($0 * 1500)) of work" } ?? "Type a number from 1 to 9999").foregroundStyle(n == nil ? Pal.warn : Pal.soft).lineLimit(1)
                    }.buttonStyle(TouchButton())
                    HStack(spacing: 8) {
                        Button(con.draftItem.once ? "Can buy again" : "✓ Can buy again") { con.play(.tap); con.draftItem.once = false }
                        Button(con.draftItem.once ? "✓ Just once" : "Just once") { con.play(.tap); con.draftItem.once = true }
                    }.buttonStyle(TouchButton(height: 36, stretch: true))
                    Spacer(minLength: 0)
                }.padding(12)
            }
            HStack(spacing: 8) {
                Button("Back") { con.back() }.buttonStyle(TouchButton(height: 38))
                if !new { Button("Remove") { store.removeItem(con.draftItem.id); con.back() }.buttonStyle(TouchButton(text: Pal.warn, height: 38)) }
                Button(new ? "Put in shop" : "Save changes") { save() }.disabled(!ok).buttonStyle(TouchButton(fill: Pal.gold, text: Pal.onLight, height: 38, stretch: true))
            }.frame(maxWidth: 736).padding(.horizontal, 12).padding(.vertical, 8)
        }
        .onAppear { price = "\(con.draftItem.price)" }
        .onChange(of: price) { _, v in if let v = Int(v), (1...9999).contains(v) { con.draftItem.price = v } }
    }
    func step(_ d: Int) { con.play(.tap); price = "\(min(9999, max(1, con.draftItem.price + d)))" }
    func save() { guard let v = Int(price.trimmingCharacters(in: .whitespaces)), (1...9999).contains(v) else { con.play(.nope); return }; con.draftItem.price = v; con.saveItem() }
}

struct RoomPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        let t = store.timer, c = con.color(con.room)
        let elsewhere = t.phase == .focus && t.room != con.room
        VStack(spacing: 0) {
            Header(title: con.roomName(con.room)) {
                HStack(spacing: 6) {
                    tab("Pomodoro", .pomo); tab("Stopwatch", .stopwatch)
                }.disabled(t.phase != .idle)
            }
            if elsewhere {
                VStack(spacing: 14) {
                    Mascot(kind: store.room(t.room).mascot, mood: .focus, px: 4)
                    Text("Your timer is running in \(con.roomName(t.room)).")
                    HStack {
                        Button("Go there") { con.enter(t.room) }.buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c)))
                        Button("Bring it here") { store.moveTimer(to: con.room); con.play(.enter) }.buttonStyle(TouchButton())
                    }
                }.frame(maxHeight: .infinity)
            } else {
                // With room to spare the buttons sit beside the note. Otherwise they're pinned below, always in reach.
                GeometryReader { g in
                    let beside = g.size.width >= 630 && g.size.height >= 290
                    VStack(spacing: 0) {
                        Page {
                            VStack(spacing: 8) {
                                Spacer(minLength: 0)
                                TimerFace().frame(minHeight: 116)
                                HStack(alignment: .top, spacing: 10) {
                                    Paper()
                                    if beside { VStack(spacing: 8) { buttons(t, c, tall: true) }.frame(maxWidth: .infinity) }
                                }.padding(.horizontal, 4)
                                Spacer(minLength: 0)
                            }.padding(.vertical, 8)
                        }
                        if !beside { HStack(spacing: 8) { buttons(t, c, tall: false) }.frame(maxWidth: 736).padding(.horizontal, 12).padding(.vertical, 8) }
                    }
                }
            }
        }
    }
    @ViewBuilder func buttons(_ t: TimerState, _ c: Int, tall: Bool) -> some View {
        Button(primary) { con.timerButton() }.buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c), height: !tall ? 38 : t.active ? 44 : 64, pad: 4, stretch: true))
        if t.phase == .focus {
            Button("Finish") { store.finish() }.buttonStyle(TouchButton(height: 38, pad: 4, stretch: true)).help("Stop here and log the time so far")
            if !t.running { Button("Discard") { store.discard() }.buttonStyle(TouchButton(text: Pal.warn, height: 38, pad: 4, stretch: true)) }
        }
        if t.phase == .breakReady || t.phase == .rest { Button("Skip break") { store.skipBreak() }.buttonStyle(TouchButton(height: 38, pad: 4, stretch: true)) }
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
        ViewThatFits(in: .horizontal) { face(5, 10, 20); face(4, 8, 8) }
    }
    func face(_ px: CGFloat, _ cell: CGFloat, _ edge: CGFloat) -> some View {
        let t = store.timer, s = store.settings
        let gone = t.elapsed(Date())
        let shown = t.countsUp ? Int(gone) : t.active || t.phase == .breakReady ? max(0, Int((t.target - gone).rounded(.up)))
            : t.mode == .stopwatch ? 0 : s.focusMin * 60
        let part = t.countsUp ? gone.truncatingRemainder(dividingBy: 1500) / 1500 : t.active ? gone / max(1, t.target) : 0
        return HStack(spacing: 14) {
            Mascot(kind: store.room(con.room).mascot, mood: mood, px: px)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    Text(Fmt.clock(shown)).font(.pixel(shown >= 3600 ? 6 : 8)).fixedSize().accessibilityLabel("Timer \(Fmt.dur(shown))")
                    if t.phase == .idle && t.mode == .pomo {
                        Button("-") { step(-5) }.disabled(s.focusMin <= 5).accessibilityLabel("Five minutes less")
                        Button("+") { step(5) }.disabled(s.focusMin >= 180).accessibilityLabel("Five minutes more")
                    }
                }.buttonStyle(TouchButton(height: 30, pad: 10)).fixedSize().frame(height: 62)
                HStack(spacing: 2) {
                    ForEach(0..<25, id: \.self) { i in
                        Rectangle().fill(Double(i) < part * 25 ? Pal.edge(con.color(con.room)) : Pal.track).frame(width: cell, height: 10)
                            .overlay(Rectangle().stroke(Pal.soft.opacity(0.4), lineWidth: 0.5))
                    }
                }.accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                Text(status).multilineTextAlignment(.trailing).fixedSize().foregroundStyle(Pal.soft)
                HStack(spacing: 5) { Coin(); Text("in \(Int((Double(store.toNextCoin) / 60).rounded(.up)))m") }.fixedSize()
                    .help("Work left until your next coin").accessibilityElement().accessibilityLabel("Next coin in \(Fmt.count(Int((Double(store.toNextCoin) / 60).rounded(.up)), "minute"))")
            }
        }.padding(.horizontal, edge)
    }
    func step(_ d: Int) { con.play(.tap); store.settings.focusMin = min(180, max(5, (store.settings.focusMin + d) / 5 * 5)) }
    var mood: Mood {
        let t = store.timer, blink = t.running && Int(clock.now.timeIntervalSince1970) % 5 == 0   // the clock stands still otherwise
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
        case .focus where !t.running: return "Paused" + (t.pausedFor(Date()).map { "\n" + Fmt.clock(Int($0)) } ?? "")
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
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject var draft: Draft
    var body: some View {
        let c = con.color(con.room)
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
                    TextField("What are you working on?", text: $draft.note).textFieldStyle(.plain)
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
            }.padding(2).frame(width: 424, height: 142).box(Pal.paper, border: Pal.edge(c)).clipShape(PixelBox())
        }.onChange(of: scheme, initial: true) { pad.dark = scheme == .dark }
    }
    func tool(_ name: String, _ t: Pad.Tool) -> some View {
        Button { con.play(.tap); pad.tool = t } label: {
            let pen = pad.tool == t ? Pal.onLight : Pal.ink   // the picked tool sits on yellow
            Canvas { g, _ in
                func r(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: Color) { g.fill(Path(CGRect(x: x * 2, y: y * 2, width: w * 2, height: h * 2)), with: .color(c)) }
                if t == .eraser { r(1, 3, 8, 5, pen); r(2, 4, 3, 3, Color(0xFB8AFB)); r(5, 4, 3, 3, .white) }
                else {
                    let cols = t == .pen ? Array(repeating: pen, count: 8) : [0xE62832, 0xE62832, 0xF58C00, 0xF58C00, 0x00A54B, 0x00A54B, 0x006EE6, 0x006EE6].map { Color($0) }
                    for i in 0..<8 { r(8 - i, i + 1, 2, 1, cols[i]) }
                }
            }.frame(width: 20, height: 20).frame(width: 30, height: 24)
        }.background(PixelBox().fill(pad.tool == t ? Pal.gold : .clear)).help(name).accessibilityLabel(name).accessibilityAddTraits(pad.tool == t ? .isSelected : [])
    }
}
struct ToolKey: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.background { ZStack { PixelBox().fill(Pal.line); PixelBox().fill(Pal.paper.opacity(0.8)).padding(2) }.opacity(c.isPressed ? 0.6 : 0.25) }.contentShape(Rectangle())
    }
}

struct Field: View {
    @Binding var text: String
    var hint = "", limit = 200, ready = false, label = ""
    @FocusState private var on: Bool
    var submit: () -> Void = {}
    var body: some View {
        TextField(hint, text: $text).accessibilityLabel(label.isEmpty ? hint : label).textFieldStyle(.plain).focused($on).onSubmit(submit).onAppear { if ready { DispatchQueue.main.async { on = true } } }
            .onChange(of: text) { _, v in if v.count > limit { text = String(v.prefix(limit)) } }
            .padding(.horizontal, 10).frame(height: 32).box(on ? Pal.cream : Pal.paper)
    }
}

struct FormPage: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @State private var picking = false
    @State private var roomsOpen = false
    var body: some View {
        let c = con.color(con.form.room), f = con.form, problem = f.problem(now: Date())
        VStack(spacing: 0) {
            Header(title: f.editing == nil ? "Log past work" : "Edit session") { Text(con.roomName(f.room)).lineLimit(1) }
            Page { VStack(spacing: 8) {
                line("Room") {
                    Button { con.play(.tap); roomsOpen = true } label: {
                        HStack(spacing: 8) { Mascot(kind: store.room(f.room).mascot, px: 1); Text(con.roomName(f.room)).lineLimit(1); Text("▼") }
                    }.accessibilityLabel("Room, \(con.roomName(f.room))")
                        .popover(isPresented: $roomsOpen, arrowEdge: .trailing) {
                            PixelScroll {
                                VStack(spacing: 6) {
                                    ForEach(store.settings.rooms.filter { !$0.closed || $0.id == f.room }) { r in
                                        Button { con.play(.tap); con.form.room = r.id; roomsOpen = false } label: {
                                            HStack(spacing: 8) { Mascot(kind: r.mascot, px: 1).padding(1).box(Pal.accent(r.color), steps: 1); Text(con.roomName(r.id)).lineLimit(1); Spacer(minLength: 0) }
                                        }.buttonStyle(TouchButton(fill: r.id == f.room ? Pal.cream : Pal.paper, pad: 8, stretch: true))
                                    }
                                }.padding(.bottom, 2)
                            }.font(.pixel()).foregroundStyle(Pal.ink).padding(10)
                                .frame(width: 270, height: min(300, CGFloat(store.openRooms.count + 1) * 38 + 20)).background(Pal.screen).preferredColorScheme(store.settings.dark ? .dark : .light)
                        }
                    Spacer()
                }
                line("Day") {
                    Button("◀") { move(-1) }.accessibilityLabel("Previous day")
                    Button { picking = true } label: { Text(Fmt.day(f.day)).frame(width: 150) }
                        .popover(isPresented: $picking) {
                            DatePicker("Day", selection: $con.form.day, in: ...Date(), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding().preferredColorScheme(store.settings.dark ? .dark : .light)
                        }
                    Button("▶") { move(1) }.disabled(Calendar.current.isDateInToday(f.day)).accessibilityLabel("Next day")
                    Spacer()
                    Button("Today") { con.play(.tap); con.form.day = Date() }.disabled(Calendar.current.isDateInToday(f.day))
                }
                line("Started") {
                    Button("-") { start(-5) }.accessibilityLabel("Start five minutes earlier")
                    Field(text: $con.form.start, hint: "9:30 AM", label: "Started", submit: con.sendForm).frame(width: 130)
                    Button("+") { start(5) }.accessibilityLabel("Start five minutes later")
                    Spacer()
                }
                line("Worked") {
                    Button("-") { dur(-5) }.accessibilityLabel("Five minutes less")
                    Field(text: $con.form.dur, hint: "45m", label: "Worked", submit: con.sendForm).frame(width: 100)
                    Button("+") { dur(5) }.accessibilityLabel("Five minutes more")
                    Spacer()
                    ViewThatFits(in: .horizontal) { quick(["25m", "50m", "1h", "1h 30m", "2h"]); quick(["25m", "50m", "1h"]); quick(["25m", "1h"]) }
                }
                line("Note") { Field(text: $con.form.note, hint: "What did you do?", label: "Note", submit: con.sendForm) }
                Text(problem ?? summary).foregroundStyle(problem == nil ? Pal.soft : Pal.warn).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
                Spacer(minLength: 0)
            }.buttonStyle(TouchButton()).padding(.horizontal, 12).padding(.top, 10) }
            HStack(spacing: 8) {
                Button("Back") { con.back() }.buttonStyle(TouchButton(height: 38))
                if let e = f.editing { Button("Delete") { con.erase(e.id) }.buttonStyle(TouchButton(text: Pal.warn, height: 38)) }
                Button(f.editing == nil ? "Add to log" : "Save changes") { con.sendForm() }.disabled(problem != nil)
                    .buttonStyle(TouchButton(fill: Pal.accent(c), text: Pal.onAccent(c), height: 38, stretch: true))
            }.frame(maxWidth: 736).padding(.horizontal, 12).padding(.vertical, 8)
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
    func quick(_ v: [String]) -> some View {
        HStack(spacing: 8) { ForEach(v, id: \.self) { d in Button(d) { con.play(.tap); con.form.dur = d }.buttonStyle(TouchButton(pad: 8)).fixedSize() } }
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
                    ForEach(Array(["You", "Timer"].enumerated()), id: \.offset) { i, n in
                        Button(n) { con.play(.tap); tab = i }.buttonStyle(.plain).padding(.horizontal, 8).frame(height: 24)
                            .foregroundStyle(tab == i ? Pal.ink : .white).background(PixelBox().fill(tab == i ? Pal.paper : .clear))
                            .accessibilityAddTraits(tab == i ? .isSelected : [])
                    }
                }
            }
            Page { VStack { if tab == 0 { you } else { timer }; Spacer(minLength: 0) }.padding(12) }
            Button("Done") { con.back() }.buttonStyle(TouchButton(height: 36, stretch: true)).frame(maxWidth: 736).padding(.horizontal, 12).padding(.vertical, 8)
        }
    }
    var you: some View {
        VStack(alignment: .leading, spacing: 8) {   // everything fits at the default window size
            HStack { Text("Name").frame(width: 78, alignment: .leading); Field(text: $store.settings.name, hint: "Your name", limit: 12) }
            Text("App color")
            SwatchGrid(picked: store.settings.color, height: 24) { con.play(.tap); store.settings.color = $0 }
            Text("Rooms have their own colors. Change them with Edit.").foregroundStyle(Pal.soft).lineLimit(1)
            HStack(spacing: 8) {
                Button(store.settings.dance ? "✓ Dancing" : "Dancing off") { con.play(.tap); store.settings.dance.toggle() }
                Button(store.settings.sound ? "✓ Sound" : "Sound off") { store.settings.sound.toggle(); con.play(.tap) }
            }.buttonStyle(TouchButton(height: 34, stretch: true))
            HStack(spacing: 8) {
                Button(store.settings.dark ? "✓ Dark mode" : "Dark mode off") { con.play(.tap); store.settings.dark.toggle() }
                Button(store.settings.shades ? "✓ Sunglasses" : "Sunglasses off") { con.play(.tap); store.settings.shades.toggle() }
                    .disabled(!store.settings.dark).help("Everyone wears them in dark mode")
            }.buttonStyle(TouchButton(height: 34, stretch: true))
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
}
