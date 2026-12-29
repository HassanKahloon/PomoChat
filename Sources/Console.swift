import SwiftUI
import UserNotifications

enum Screen { case lobby, room, form, settings, editRoom }

struct Notice: Identifiable, Equatable {
    let id = UUID(); let date: Date; let room: Int?; let text: String; let who: Kind?
}
enum Entry: Identifiable {
    case day(Date), msg(Session), notice(Notice)
    var id: String {
        switch self { case .day(let d): "d\(d.timeIntervalSince1970)"; case .msg(let s): s.id.uuidString; case .notice(let n): n.id.uuidString }
    }
}

struct WorkForm {
    var editing: Session?
    var room = 0, day = Date(), start = "", dur = "", note = ""
    var original: (day: Date, start: String, dur: String)?

    var startDate: Date? {
        let c = Calendar.current
        if let e = editing, let o = original, o.start == start, c.isDate(o.day, inSameDayAs: day) { return e.start }
        guard let m = Fmt.parseTime(start) else { return nil }
        return c.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: day)
    }
    var seconds: Int? {
        if let e = editing, original?.dur == dur { return e.seconds }
        return Fmt.parseDuration(dur).map { $0 * 60 }
    }
    func problem(now: Date) -> String? {
        guard let s = startDate else { return "Type a time like 9:30 AM" }
        guard let n = seconds else { return "Type a length like 45m or 1h 20m" }
        if s.addingTimeInterval(Double(n)) > now.addingTimeInterval(60) { return "That would end in the future" }
        return nil
    }
}

/// Ties buttons, timer events, sounds and the two screens together.
@MainActor final class Console: ObservableObject {
    let store: Store, clock = Clock(), pad = Pad()
    private let beeper = Beeper()
    @Published var screen = Screen.lobby
    @Published var room = 0
    @Published var showStats = false
    @Published var form = WorkForm()
    @Published var notices: [Notice] = []
    @Published var scrollTo: String?
    @Published var stageBegan = Date()
    @Published var draftRoom = Room(id: -1, name: "")   // id -1 while it's new
    @Published var party: Date?
    @Published var weekOffset = 0
    private var formReturn = Screen.lobby
    private var heartbeat: Timer?
    private var activity: NSObjectProtocol?
    private var undoTimer: Task<Void, Never>?

    init(store: Store) {
        self.store = store
        pad.load(store.draftDoodle)
        if store.timer.active || store.timer.phase == .breakReady { room = store.timer.room; screen = .room }
        else { room = store.openRooms.first?.id ?? 0 }
        store.onEvent = { [weak self] in self?.handle($0) }
        heartbeat = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
        RunLoop.main.add(heartbeat!, forMode: .common)
        beat()
    }
    private func beat() {
        store.tick()
        let n = Date()
        if Int(n.timeIntervalSince1970) != Int(clock.now.timeIntervalSince1970) { clock.now = n }
        if store.timer.running, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Timer running")
        } else if !store.timer.running, let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    func play(_ t: Beeper.Tune) { if store.settings.sound { beeper.play(t) } }
    func roomName(_ id: Int) -> String {
        let n = store.room(id).name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "Room \(id + 1)" : n
    }
    var stageMode: StageMode {
        switch store.timer.phase {
        case .focus: store.timer.running ? .dance : .idle
        case .rest: .nap
        case .idle, .breakReady: .idle
        }
    }
    var hero: Kind { store.room(store.timer.phase == .idle ? room : store.timer.room).mascot }

    // Chat log

    func say(_ text: String, room: Int?, who: Kind? = nil) {
        let n = Notice(date: Date(), room: room, text: text, who: who)
        notices.append(n); if notices.count > 60 { notices.removeFirst() }
        scrollTo = n.id.uuidString
    }
    func entries(room: Int) -> [Entry] {
        let c = Calendar.current
        var items: [(Date, Entry)] = store.sessions.filter { $0.room == room }.map { ($0.end, .msg($0)) }
        items += notices.filter { $0.room == nil || $0.room == room }.map { ($0.date, .notice($0)) }
        items.sort { $0.0 < $1.0 }
        var out: [Entry] = [], day: Date?
        for (d, e) in items {
            var key = d
            if case .msg(let s) = e { key = s.start }
            let k = c.startOfDay(for: key)
            if day == nil || k > day! { out.append(.day(k)); day = k }
            out.append(e)
        }
        return out
    }

    // Timer events

    private func handle(_ e: Event) {
        let r = store.timer.room, friend = store.room(r).mascot
        switch e { case .started, .paused, .resumed, .breakStarted, .breakDone, .breakSkipped, .discarded, .logged: stageBegan = Date(); default: break }
        switch e {
        case .started:
            play(.start); askToNotify()
            say(store.timer.mode == .pomo ? ["\(Fmt.dur(Int(store.timer.target))) on the clock. Let's go!", "Music's on! You work, we'll dance.", "\(Fmt.dur(Int(store.timer.target)))? Easy. We've got you."].randomElement()! : "Counting up. Take your time!", room: r, who: friend)
        case .paused: play(.pause)
        case .resumed: play(.start)
        case .logged(let id, let done):
            pad.clear(); play(done ? .ding : .send)
            DispatchQueue.main.async { self.scrollTo = id.uuidString }
            if done { party = Date() }
        case .tooShort: play(.nope); say("Under a minute, so it isn't in the log.", room: r, who: friend)
        case .discarded: play(.back); say("Tossed that one. Fresh start whenever.", room: r, who: friend)
        case .breakReady(let long):
            say(long ? "That's a full set! Take a long break." : "Done! Stretch your legs for a bit.", room: r, who: friend)
            notify("Focus done", "\(Fmt.dur(Int(store.timer.target))) break is ready in \(roomName(r)).")
        case .breakStarted:
            play(.enter); say("Nap time. We'll wake you up.", room: r, who: friend)
        case .breakDone:
            play(.ding); say("Break's over. Ready for another?", room: r, who: friend)
            notify("Break's over", "Ready for another round in \(roomName(r))?")
        case .breakSkipped: play(.tap)
        case .goalReached:
            party = Date()
            DispatchQueue.main.async { self.play(.goal); self.say("Daily goal reached! You did \(Fmt.dur(self.store.total(on: Date()))) today.", room: nil, who: friend) }
        }
    }
    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil }
    private func askToNotify() {
        guard canNotify else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    private func notify(_ title: String, _ body: String) {
        guard canNotify, !NSApp.isActive else { return }
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    // Navigation

    func enter(_ r: Int) {
        room = r; screen = .room; showStats = false; play(.enter)
        notices.removeAll { $0.who == nil && $0.room == r }
        say("Now entering \(roomName(r)): \(store.settings.name)", room: r)
    }
    func lobby() { play(.back); showStats = false; screen = .lobby }
    func newRoom() {
        play(.tap)
        let used = Set(store.openRooms.map(\.mascot))
        draftRoom = Room(id: -1, name: "", mascot: Kind.allCases.first { !used.contains($0) } ?? Kind.allCases.randomElement()!)
        screen = .editRoom
    }
    func editRoom(_ id: Int) { play(.tap); draftRoom = store.room(id); screen = .editRoom }
    func saveRoom() {
        draftRoom.name = draftRoom.name.trimmingCharacters(in: .whitespaces)
        guard !draftRoom.name.isEmpty else { play(.nope); return }
        if draftRoom.id < 0 { enter(store.addRoom(name: draftRoom.name, mascot: draftRoom.mascot)) }
        else { store.updateRoom(draftRoom); room = draftRoom.id; play(.send); screen = .lobby }
    }
    func closeRoom() {
        store.closeRoom(draftRoom.id)
        if !store.openRooms.contains(where: { $0.id == room }) { room = store.openRooms[0].id }
        lobby()
    }
    func openForm(editing s: Session? = nil) {
        if screen != .form { formReturn = screen == .room ? .room : .lobby }
        play(.tap); showStats = false
        if let s {
            form = WorkForm(editing: s, room: s.room, day: s.start, start: Fmt.time(s.start), dur: Fmt.dur(s.seconds), note: s.note)
            form.original = (s.start, form.start, form.dur)
        } else {
            let m = store.settings.focusMin
            let t = Date().addingTimeInterval(Double(-m * 60)), five = 300.0
            let start = Date(timeIntervalSince1970: (t.timeIntervalSince1970 / five).rounded(.down) * five)
            form = WorkForm(room: room, day: start, start: Fmt.time(start), dur: "\(m)m")
        }
        screen = .form
    }
    func sendForm() {
        guard form.problem(now: Date()) == nil, let start = form.startDate, let secs = form.seconds else { play(.nope); return }
        var s = form.editing ?? Session(room: form.room, start: start, seconds: secs)
        s.room = form.room; s.start = start; s.seconds = secs; s.note = form.note.trimmingCharacters(in: .whitespacesAndNewlines)
        play(.send)
        room = s.room; showStats = false
        store.upsert(s)
        DispatchQueue.main.async { self.scrollTo = s.id.uuidString }
        if form.editing != nil { screen = .room; return }
        // Stay here for the next one, picking up where this one ended.
        form.note = ""
        if s.end < Date().addingTimeInterval(-300) { form.day = s.end; form.start = Fmt.time(s.end) }
    }
    func erase(_ id: UUID) {
        store.delete(id); play(.back)
        if screen == .form { screen = .room }
        undoTimer?.cancel()
        undoTimer = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { store.forgetDeleted() } }
    }

    // Buttons

    func timerButton() {
        let t = store.timer
        switch t.phase {
        case .idle: store.start(room: room)
        case .breakReady: store.startBreak()
        case .focus, .rest: t.running ? store.pause() : store.resume()
        }
    }
    func back() { play(.back); screen = screen == .form ? formReturn : .lobby }
    func toggleStats() { play(.tap); showStats.toggle(); weekOffset = 0 }
    func moveWeek(_ d: Int) { play(.tap); weekOffset = min(0, weekOffset + d) }
}
