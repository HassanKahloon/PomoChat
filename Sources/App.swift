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
            Shell().environmentObject(con).environmentObject(store).environmentObject(con.clock).environmentObject(con.pad)
                .preferredColorScheme(.light)
        }
        .windowStyle(.hiddenTitleBar).windowResizability(.contentSize)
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
                Button("Stats") { con.toggleStats() }.keyboardShortcut("t")
                Button("Settings") { con.showStats = false; con.screen = .settings }.keyboardShortcut(",")
            }
        }
        MenuBarExtra { MenuItems().environmentObject(con).environmentObject(store) } label: { MenuLabel(store: store, clock: con.clock) }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { false }
}

struct MenuLabel: View {
    @ObservedObject var store: Store
    @ObservedObject var clock: Clock
    var body: some View {
        let t = store.timer, e = t.elapsed(Date())
        if t.active { Text("🍅 " + Fmt.clock(t.countsUp ? Int(e) : max(0, Int((t.target - e).rounded(.up)))) + (t.running ? "" : " paused")) } else { Text("🍅") }
    }
}
struct MenuItems: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) var open
    var body: some View {
        let t = store.timer
        Text("\(Fmt.dur(store.total(on: Date()))) today")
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
        VStack(spacing: 0) {
            TopScreen()
            NavBar()
            BottomScreen()
        }
        .font(.pixel())
        .background { Pal.accent(store.settings.color).gesture(WindowDragGesture()).ignoresSafeArea() }
    }
}

/// Sits between the two screens. Everything is one click from here.
struct NavBar: View {
    @EnvironmentObject var con: Console
    @EnvironmentObject var store: Store
    var body: some View {
        HStack(spacing: 8) {
            item("Rooms", on: con.screen == .lobby || con.screen == .editRoom) { con.lobby() }
            item("Log past work", on: con.screen == .form) { con.openForm() }
            item("Stats", on: con.showStats) { con.toggleStats() }
            item("Settings", on: con.screen == .settings) { con.play(.tap); con.showStats = false; con.screen = .settings }
            Spacer(minLength: 0)
            LiveChip()
        }.padding(.horizontal, 10).frame(width: 640, height: 46).background(Pal.ink)
    }
    func item(_ s: String, on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(s, action: go).buttonStyle(TouchButton(fill: on ? Color(0xFFDC5E) : Pal.paper, height: 30, pad: 10)).accessibilityAddTraits(on ? .isSelected : [])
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
            Button { if con.screen != .room || con.room != t.room { con.enter(t.room) } } label: {
                HStack(spacing: 6) {
                    Mascot(kind: store.room(t.room).mascot, px: 1)
                    Text(Fmt.clock(t.countsUp ? Int(e) : max(0, Int((t.target - e).rounded(.up))))).fixedSize()
                }.foregroundStyle(t.running ? Color(0x8CFFA0) : Pal.noticeText)
            }.buttonStyle(.plain).help("Go to \(con.roomName(t.room))")
        }
    }
}
