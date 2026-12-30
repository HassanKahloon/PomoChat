import SwiftUI
import CoreText

@main struct PomoChatApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject private var store: Store
    @StateObject private var con: Console

    init() {
        if let u = Bundle.main.url(forResource: "PomoPixel", withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
        let dir = ProcessInfo.processInfo.environment["POMOCHAT_DATA"].map { URL(fileURLWithPath: $0) }
            ?? URL.applicationSupportDirectory.appendingPathComponent("PomoChat")
        let first = NSFullUserName().split(separator: " ").first.map { String($0.prefix(12)) }
        let s = Store(directory: dir, defaultName: first)
        _store = StateObject(wrappedValue: s)
        _con = StateObject(wrappedValue: Console(store: s))
    }
    var body: some Scene {
        Window("PomoChat", id: "main") {
            Shell().environmentObject(con).environmentObject(store).environmentObject(con.clock).environmentObject(con.pad).environmentObject(store.draft)
                .frame(minWidth: 500, minHeight: 500)
        }
        .windowStyle(.hiddenTitleBar).windowResizability(.contentMinSize).defaultSize(width: 640, height: 754)
        .commands {
            CommandGroup(replacing: .newItem) { Button("Log Past Work") { con.openForm() }.keyboardShortcut("n") }
            CommandMenu("Timer") {
                Button("Start or Pause") { con.timerButton() }.keyboardShortcut("p")
                Button("Finish and Log") { store.finish() }.keyboardShortcut(.return).disabled(store.timer.phase != .focus)
                Button("Skip Break") { store.skipBreak() }.disabled(store.timer.phase != .rest && store.timer.phase != .breakReady)
                Divider()
                ForEach(Array(store.openRooms.prefix(9).enumerated()), id: \.element.id) { i, r in
                    Button("Go to \(con.roomName(r.id))") { con.enter(r.id) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
                Button("New Room") { con.newRoom() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button("Shop") { con.openShop() }.keyboardShortcut("b")
                Button("Stats") { con.toggleStats() }.keyboardShortcut("t")
                Button("Settings") { con.showStats = false; con.screen = .settings }.keyboardShortcut(",")
            }
        }
        MenuBarExtra { MenuItems().environmentObject(con).environmentObject(store) } label: { MenuLabel(store: store, clock: con.menuClock, con: con) }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
}

struct MenuLabel: View {
    @ObservedObject var store: Store
    @ObservedObject var clock: Clock
    let con: Console
    var body: some View {
        let t = store.timer, e = t.elapsed(Date())
        if t.active { let s = t.countsUp ? Int(e) : max(0, Int((t.target - e).rounded(.up)))
            Text("🍅 " + (con.coarse ? "\((s + 59) / 60)m" : Fmt.clock(s)) + (t.running ? "" : " paused")) } else { Text("🍅") }
    }
}
struct MenuItems: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) var open
    var body: some View {
        let t = store.timer
        Text("\(Fmt.dur(store.total(on: Date()))) today, \(Fmt.count(store.coins, "coin"))")
        Button(t.phase == .idle ? "Start in \(con.roomName(con.room))" : t.phase == .breakReady ? "Start Break" : t.running ? "Pause" : "Resume") { con.timerButton() }
        if t.phase == .focus { Button("Finish and Log") { store.finish() } }
        Divider()
        Button("Open PomoChat") { open(id: "main"); NSApp.activate() }
        Button("Quit") { NSApp.terminate(nil) }
    }
}

struct Shell: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, bar: CGFloat = 46
            if w >= 1040 && w > h * 1.2 { // wide windows put the screens side by side
                let left = (w * 0.49).rounded()
                VStack(spacing: 0) {
                    NavBar()
                    HStack(spacing: 0) {
                        TopScreen(size: CGSize(width: left, height: max(1, h - bar)))
                        Pal.bar.frame(width: 6)
                        BottomScreen()
                    }
                }
            } else {
                let half = ((h - bar) * 0.497).rounded(.down)
                let top = max(min(half, 230), min(half, h - bar - 340)) // the controls get first call on a short window
                VStack(spacing: 0) {
                    TopScreen(size: CGSize(width: w, height: max(1, top)))
                    NavBar()
                    BottomScreen()
                }
            }
        }
        .font(.pixel())
        .background { Pal.accent(con.themeColor).gesture(WindowDragGesture()).ignoresSafeArea() }
        .environment(\.shades, store.settings.dark && store.settings.shades)
        .preferredColorScheme(store.settings.dark ? .dark : .light)
    }
}

/// Between the two screens, or above them when wide. Everything is one click from here.
struct NavBar: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        ViewThatFits(in: .horizontal) { bar("Log past work", 10); bar("Log past work", 6); bar("Log", 6); bar("Log", 3) }
            .padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 46).background(Pal.bar)
    }
    func bar(_ log: String, _ pad: CGFloat) -> some View {
        HStack(spacing: pad < 6 ? 3 : 6) {
            item("Rooms", pad, on: !con.showStats && (con.screen == .lobby || con.screen == .editRoom)) { con.lobby() }
            item(log, pad, on: !con.showStats && con.screen == .form) { con.openForm() }
            item("Stats", pad, on: con.showStats) { con.toggleStats() }
            item("Shop", pad, on: !con.showStats && (con.screen == .shop || con.screen == .editItem)) { con.openShop() }
            item("Settings", pad, on: !con.showStats && con.screen == .settings) { con.play(.tap); con.showStats = false; con.screen = .settings }
            Spacer(minLength: 2)
            LiveChip()
            CoinChip()
        }
    }
    func item(_ s: String, _ pad: CGFloat, on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(s, action: go).buttonStyle(TouchButton(fill: on ? Pal.gold : Pal.paper, text: on ? Pal.onLight : Pal.ink, height: 30, pad: pad)).fixedSize().accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct CoinChip: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        Button { con.openShop() } label: { HStack(spacing: 5) { Coin(); Text("\(store.coins)").foregroundStyle(Pal.noticeText) }.fixedSize() }
            .buttonStyle(.plain).help("Your coins").accessibilityLabel("\(Fmt.count(store.coins, "coin")), open shop")
    }
}
/// The running timer, from wherever you are. Click to go to its room.
struct LiveChip: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @EnvironmentObject var clock: Clock
    var body: some View {
        let t = store.timer, e = t.elapsed(Date())
        if t.active {
            Button { if con.showStats || con.screen != .room || con.room != t.room { con.enter(t.room) } } label: {
                HStack(spacing: 6) {
                    Mascot(kind: store.room(t.room).mascot, px: 1)
                    Text(Fmt.clock(t.countsUp ? Int(e) : max(0, Int((t.target - e).rounded(.up))))).fixedSize()
                }.foregroundStyle(t.running ? Color(0x8CFFA0) : Pal.noticeText)
            }.buttonStyle(.plain).help("Go to \(con.roomName(t.room))")
        }
    }
}
