import Foundation
import Combine

// MARK: Data

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var room: Int
    var start: Date
    var seconds: Int
    var note: String = ""
    var doodle: String? = nil
    var end: Date { start.addingTimeInterval(Double(seconds)) }
}

struct Settings: Codable, Equatable {
    var name = "Player 1"
    var color = 10
    var shell = 0
    var focusMin = 25
    var shortMin = 5
    var longMin = 15
    var rounds = 4
    var goalMin = 120
    var sound = true
    var autoBreak = false
    var rooms = ["Work", "Study", "Projects", "Life stuff"]
}

enum Phase: String, Codable { case idle, focus, breakReady, rest }
enum Mode: String, Codable { case pomo, stopwatch }

/// Everything is derived from dates, so sleep, App Nap and relaunches can't lose time.
struct TimerState: Codable, Equatable {
    var phase = Phase.idle
    var mode = Mode.pomo
    var room = 0
    var target = 0.0
    var startedAt: Date? = nil
    var resumedAt: Date? = nil
    var accumulated = 0.0
    var round = 0
    var roundDay: Date? = nil

    var running: Bool { resumedAt != nil }
    var active: Bool { phase == .focus || phase == .rest }
    var countsUp: Bool { phase == .focus && mode == .stopwatch }
    func elapsed(_ now: Date) -> Double {
        accumulated + (resumedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
    func plannedEnd() -> Date? {
        guard active, !countsUp, let r = resumedAt else { return nil }
        return r.addingTimeInterval(max(0, target - accumulated))
    }
}

struct SaveFile: Codable {
    var version = 1
    var sessions: [Session] = []
    var settings = Settings()
    var timer = TimerState()
    var draftNote = ""
    var draftDoodle: String? = nil
}

enum Event: Equatable {
    case started, paused, resumed
    case logged(UUID, completed: Bool)
    case tooShort, discarded
    case breakReady(long: Bool), breakStarted, breakDone, breakSkipped
    case goalReached
}

// MARK: Text helpers

enum Fmt {
    static func dur(_ s: Int) -> String {
        let m = s / 60
        if s > 0 && m == 0 { return "\(s)s" }
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }
    static func clock(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                  : String(format: "%02d:%02d", s / 60, s % 60)
    }
    private static let timeF: DateFormatter = { let f = DateFormatter(); f.timeStyle = .short; return f }()
    private static let dayF: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEMMMd"); return f }()
    private static let dayYearF: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEMMMdyyyy"); return f }()
    static func time(_ d: Date) -> String { timeF.string(from: d) }
    static func day(_ d: Date, now: Date = Date()) -> String {
        let c = Calendar.current
        return (c.isDate(d, equalTo: now, toGranularity: .year) ? dayF : dayYearF).string(from: d)
    }

    /// "90", "45m", "1h 20m", "1.5h", "1:30" -> minutes
    static func parseDuration(_ raw: String) -> Int? {
        let t = raw.lowercased().replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }
        func ok(_ v: Double) -> Int? {
            guard v.isFinite, v >= 1, v <= 1440 else { return nil }
            return Int(v.rounded())
        }
        if let m = t.wholeMatch(of: /(\d{1,2}):(\d{2})/) {
            guard let mins = Int(m.2), mins < 60 else { return nil }
            return ok(Double(m.1)! * 60 + Double(mins))
        }
        if let m = t.wholeMatch(of: /(\d+(?:\.\d+)?)(?:m|min|mins|minutes)?/) { return ok(Double(m.1)!) }
        if let m = t.wholeMatch(of: /(\d+(?:\.\d+)?)(?:h|hr|hrs|hour|hours)(?:(\d{1,2})(?:m|min|mins|minutes)?)?/) {
            return ok(Double(m.1)! * 60 + (m.2.flatMap { Double($0) } ?? 0))
        }
        return nil
    }
    /// "9", "9:30 am", "2pm", "14:05" -> minutes after midnight
    static func parseTime(_ raw: String) -> Int? {
        let t = raw.lowercased().filter { !$0.isWhitespace && $0 != "." }
        guard let m = t.wholeMatch(of: /(\d{1,2})(?::?(\d{2}))?(am|pm|a|p)?/), var h = Int(m.1) else { return nil }
        let min = m.2.flatMap { Int($0) } ?? 0
        guard min < 60 else { return nil }
        if let ap = m.3 {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (ap.hasPrefix("p") ? 12 : 0)
        }
        return h < 24 ? h * 60 + min : nil
    }
}

// MARK: Store

@MainActor final class Clock: ObservableObject {
    @Published var now = Date()
}

@MainActor final class Store: ObservableObject {
    @Published private(set) var sessions: [Session] = []
    @Published var settings = Settings() { didSet { if settings != oldValue { save() } } }
    @Published private(set) var timer = TimerState()
    @Published var draftNote = "" { didSet { if draftNote != oldValue { save() } } }
    var draftDoodle: String? { didSet { if draftDoodle != oldValue { save() } } }
    @Published private(set) var lastDeleted: Session?
    @Published private(set) var saveError: String?

    var onEvent: (Event) -> Void = { _ in }
    let now: () -> Date
    private let file: URL
    private var loading = true
    private var cal: Calendar { Calendar.current }

    init(directory: URL, now: @escaping () -> Date = Date.init, defaultName: String? = nil) {
        self.now = now
        file = directory.appendingPathComponent("log.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: file) {
            do {
                let f = try JSONDecoder().decode(SaveFile.self, from: data)
                sessions = f.sessions; settings = f.settings; timer = f.timer
                draftNote = f.draftNote; draftDoodle = f.draftDoodle
            } catch {
                // Never overwrite a log we couldn't read: set it aside first.
                let aside = directory.appendingPathComponent("log-unreadable-\(Int(now().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: file, to: aside)
                saveError = "Couldn't read the old log. Kept a copy."
            }
        } else if let n = defaultName, !n.isEmpty { settings.name = n }
        loading = false
    }

    func save() {
        guard !loading else { return }
        do {
            let f = SaveFile(sessions: sessions, settings: settings, timer: timer,
                             draftNote: draftNote, draftDoodle: draftDoodle)
            try JSONEncoder().encode(f).write(to: file, options: .atomic)
            if saveError != nil { saveError = nil }
        } catch { saveError = "Couldn't save. Is the disk full?" }
    }

    // Log

    func upsert(_ s: Session) {
        let before = total(on: now())
        if let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i] = s } else { sessions.append(s) }
        sessions.sort { $0.end < $1.end }
        save()
        let goal = settings.goalMin * 60
        if goal > 0, before < goal, total(on: now()) >= goal { onEvent(.goalReached) }
    }
    func delete(_ id: UUID) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        lastDeleted = sessions.remove(at: i); save()
    }
    func undoDelete() { if let s = lastDeleted { lastDeleted = nil; upsert(s) } }
    func forgetDeleted() { lastDeleted = nil }

    func overlaps(start: Date, seconds: Int, ignoring: UUID?) -> Bool {
        let end = start.addingTimeInterval(Double(seconds))
        return sessions.contains { $0.id != ignoring && $0.start < end && $0.end > start }
    }

    // Totals (a session counts toward the day it started)

    func total(on day: Date, room: Int? = nil) -> Int {
        sessions.reduce(0) { a, s in
            (room == nil || s.room == room) && cal.isDate(s.start, inSameDayAs: day) ? a + s.seconds : a }
    }
    func week(ending d: Date) -> [Date] {
        let s = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: d))!
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: s)! }
    }
    func total(from a: Date, days: Int, room: Int? = nil) -> Int {
        let b = cal.date(byAdding: .day, value: days, to: a)!
        return sessions.reduce(0) { (room == nil || $1.room == room) && $1.start >= a && $1.start < b ? $0 + $1.seconds : $0 }
    }
    var streak: Int {
        let days = Set(sessions.map { cal.startOfDay(for: $0.start) })
        var d = cal.startOfDay(for: now()), n = 0
        if !days.contains(d) { d = cal.date(byAdding: .day, value: -1, to: d)! }
        while days.contains(d) { n += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    // Timer

    var currentRound: Int {   // 1-based round in progress, or the next one up
        let today = timer.roundDay.map { cal.isDate($0, inSameDayAs: now()) } ?? false
        return (today ? timer.round : 0) % max(1, settings.rounds) + 1
    }
    func setMode(_ m: Mode) { if !timer.active { timer.mode = m; timer.phase = .idle; save() } }

    func start(room: Int) {
        guard !timer.active else { return }
        let t = now()
        if !(timer.roundDay.map { cal.isDate($0, inSameDayAs: t) } ?? false) { timer.round = 0; timer.roundDay = t }
        timer.phase = .focus; timer.room = room
        timer.target = Double(settings.focusMin * 60)
        timer.startedAt = t; timer.resumedAt = t; timer.accumulated = 0
        save(); onEvent(.started)
    }
    func pause() {
        guard timer.active, timer.running else { return }
        timer.accumulated = timer.elapsed(now()); timer.resumedAt = nil
        save(); onEvent(.paused)
    }
    func resume() {
        guard timer.active, !timer.running else { return }
        timer.resumedAt = now(); save(); onEvent(.resumed)
    }
    func moveTimer(to room: Int) { timer.room = room; save() }

    /// Stop now and log what was done so far.
    func finish() {
        guard timer.phase == .focus else { return }
        let secs = Int(timer.elapsed(now()))
        guard secs >= 60 else { reset(); onEvent(.tooShort); return }
        if timer.mode == .pomo, Double(secs) >= timer.target { tick(); return }
        log(seconds: secs, completed: false)
        reset()
    }
    func discard() { guard timer.phase == .focus else { return }; reset(); onEvent(.discarded) }

    func startBreak(at t: Date? = nil) {
        guard timer.phase == .breakReady else { return }
        let t = t ?? now()
        timer.phase = .rest; timer.startedAt = t; timer.resumedAt = t; timer.accumulated = 0
        save(); onEvent(.breakStarted)
    }
    func skipBreak() {
        guard timer.phase == .breakReady || timer.phase == .rest else { return }
        reset(); onEvent(.breakSkipped)
    }

    func tick() {
        guard timer.active, !timer.countsUp, timer.elapsed(now()) >= timer.target else { return }
        let ended = timer.plannedEnd() ?? now()
        if timer.phase == .focus {
            log(seconds: Int(timer.target), completed: true)
            timer.round += 1
            let long = timer.round % max(1, settings.rounds) == 0
            timer.phase = .breakReady
            timer.target = Double((long ? settings.longMin : settings.shortMin) * 60)
            timer.startedAt = nil; timer.resumedAt = nil; timer.accumulated = 0
            save()
            if settings.autoBreak { startBreak(at: ended); tick() } else { onEvent(.breakReady(long: long)) }
        } else {
            reset(); onEvent(.breakDone)
        }
    }

    private func log(seconds: Int, completed: Bool) {
        let s = Session(room: timer.room, start: timer.startedAt ?? now(), seconds: seconds,
                        note: draftNote.trimmingCharacters(in: .whitespacesAndNewlines), doodle: draftDoodle)
        draftNote = ""; draftDoodle = nil
        onEvent(.logged(s.id, completed: completed))
        upsert(s)
    }
    private func reset() {
        timer.phase = .idle; timer.startedAt = nil; timer.resumedAt = nil; timer.accumulated = 0
        save()
    }
}
