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
                ForEach(0..<4, id: \.self) { r in Button("Go to \(con.roomName(r))") { con.enter(r) }.keyboardShortcut(KeyEquivalent(Character("\(r + 1)"))) }
                Button("Stats") { con.pressX() }.keyboardShortcut("t")
                Button("Settings") { con.screen = .settings }.keyboardShortcut(",")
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
        let sh = Pal.shell(store.settings.shell)
        VStack(spacing: 0) {
            TopScreen().modifier(Bezel())
            HStack(spacing: 10) {
                Circle().fill(led).frame(width: 8, height: 8).accessibilityHidden(true)
                Text("PomoChat").foregroundStyle(sh.text)
            }.frame(height: 30)
            HStack(spacing: 0) {
                VStack(spacing: 26) {
                    DPad(sh: sh)
                    Button("Home") { con.home() }.buttonStyle(ShellKey(sh: sh, round: false))
                }.frame(width: 120)
                BottomScreen().modifier(Bezel())
                VStack(spacing: 14) {
                    ZStack {
                        key("X", "Stats", sh) { con.pressX() }.offset(y: -36)
                        key("Y", "Log past work", sh) { con.pressY() }.offset(x: -36)
                        key("A", "Select or start", sh) { con.pressA() }.offset(x: 36)
                        key("B", "Back", sh) { con.pressB() }.offset(y: 36)
                    }.frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach([("A", "Go"), ("B", "Back"), ("X", "Stats"), ("Y", "Log")], id: \.0) { k, v in
                            HStack(spacing: 8) { Text(k).frame(width: 12); Text(v) }
                        }
                    }.foregroundStyle(sh.text).accessibilityHidden(true)
                }.frame(width: 120)
            }
        }
        .font(.pixel()).padding(.top, 4).padding(.bottom, 20).padding(.horizontal, 8)
        .background { sh.body.overlay(alignment: .bottom) { sh.deep.frame(height: 8) }.gesture(WindowDragGesture()).ignoresSafeArea() }
    }
    var led: Color {
        let t = store.timer
        return t.running ? Color(0x5CFF7A) : t.active ? Color(0xFFB02E) : Color.black.opacity(0.35)
    }
    func key(_ k: String, _ what: String, _ sh: Pal.Shell, _ go: @escaping () -> Void) -> some View {
        Button(k, action: go).buttonStyle(ShellKey(sh: sh, round: true)).help(what).accessibilityLabel("\(k), \(what)")
    }
}
struct Bezel: ViewModifier {
    func body(content: Content) -> some View { content.padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color(0x15151A))) }
}
struct ShellKey: ButtonStyle {
    let sh: Pal.Shell, round: Bool
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.pixel()).foregroundStyle(sh.keyText).frame(width: round ? 36 : 72, height: round ? 36 : 28)
            .background(Capsule().fill(sh.key)).offset(y: c.isPressed ? 3 : 0)
            .background(Capsule().fill(sh.deep).offset(y: 3)).contentShape(Capsule())
    }
}
struct DPad: View {
    @EnvironmentObject var con: Console
    let sh: Pal.Shell
    var body: some View {
        ZStack {
            Group { RoundedRectangle(cornerRadius: 4).frame(width: 34, height: 102); RoundedRectangle(cornerRadius: 4).frame(width: 102, height: 34) }.foregroundStyle(sh.deep).offset(y: 3)
            Group { RoundedRectangle(cornerRadius: 4).frame(width: 34, height: 102); RoundedRectangle(cornerRadius: 4).frame(width: 102, height: 34) }.foregroundStyle(sh.key)
            arm("▲", "Up", 0, -1); arm("▼", "Down", 0, 1); arm("◀", "Left", -1, 0); arm("▶", "Right", 1, 0)
        }.frame(width: 102, height: 102)
    }
    func arm(_ s: String, _ n: String, _ x: Int, _ y: Int) -> some View {
        Button { con.dpad(x, y) } label: { Text(s).foregroundStyle(sh.keyText.opacity(0.7)).frame(width: 34, height: 34).contentShape(Rectangle()) }
            .buttonStyle(.plain).offset(x: CGFloat(x * 34), y: CGFloat(y * 34)).accessibilityLabel(n)
    }
}
