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

/// The cast. Raw values are saved in the log, so don't rename them.
enum Kind: String, Codable, CaseIterable {
    case tomato, strawberry, orange, banana, blueberry, watermelon, grapes, cherries
    case pineapple, avocado, pill, leaf, mushroom, cactus, boba, egg
    var label: String { self == .leaf ? "Weed leaf" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

struct Room: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var mascot = Kind.tomato
    var closed = false
    var color = 0   // index into the 16 swatches

    /// Swatches in the order new rooms take them, so neighbours are easy to tell apart.
    static let colorOrder = [10, 15, 8, 13, 4, 11, 5, 2, 9, 14, 1, 0, 6, 3, 12, 7]
    init(id: Int, name: String, mascot: Kind = .tomato, closed: Bool = false, color: Int? = nil) {
        self.id = id; self.name = name; self.mascot = mascot; self.closed = closed
        self.color = color ?? Room.colorOrder[abs(id) % 16]
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id); name = try c.decode(String.self, forKey: .name)
        mascot = (try? c.decode(Kind.self, forKey: .mascot)) ?? .tomato
        closed = (try? c.decode(Bool.self, forKey: .closed)) ?? false
        let saved = (try? c.decode(Int.self, forKey: .color)) ?? -1
        color = (0..<16).contains(saved) ? saved : Room.colorOrder[abs(id) % 16]
    }
}

/// Something the user wants, at a price they set.
struct ShopItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var price = 4
    var once = false   // leaves the shelf after it's bought
}
struct Purchase: Codable, Identifiable, Equatable {
    var id = UUID()
    var item: UUID
    var name: String
    var price: Int
    var date: Date
    var once: Bool? = nil   // was it a one-time item when bought? Missing in older logs.
}

struct Settings: Codable, Equatable {
    var name = "Player 1"
    var color = 10
    var focusMin = 25
    var shortMin = 5
    var longMin = 15
    var rounds = 4
    var goalMin = 120
    var sound = true
    var autoBreak = false
    var dance = true
    var dark = false
    var shades = true   // sunglasses, worn only in dark mode
    var rooms = Settings.makeRooms(["Work", "Study", "Projects", "Life stuff"])

    static func makeRooms(_ names: [String]) -> [Room] {
        let first: [Kind] = [.tomato, .strawberry, .leaf, .mushroom]
        return names.enumerated().map { Room(id: $0, name: $1, mascot: first[$0 % 4]) }
    }
    init() {}
    /// Missing or older fields fall back to defaults instead of failing the whole file.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decode(T.self, forKey: k) { v = x } }
        get(.name, &name); get(.color, &color); get(.focusMin, &focusMin); get(.shortMin, &shortMin); get(.longMin, &longMin)
        get(.rounds, &rounds); get(.goalMin, &goalMin); get(.sound, &sound); get(.autoBreak, &autoBreak); get(.dance, &dance)
        get(.dark, &dark); get(.shades, &shades)
        // A hand-edited or damaged number shouldn't break the timer or the screens.
        if !(0..<16).contains(color) { color = 10 }
        focusMin = min(1440, max(1, focusMin)); shortMin = min(1440, max(1, shortMin)); longMin = min(1440, max(1, longMin))
        rounds = min(100, max(1, rounds)); goalMin = min(1440, max(1, goalMin))
        // Rooms are the user's own, so an unreadable list is an error, never a silent reset.
        if c.contains(.rooms) {
            if let names = try? c.decode([String].self, forKey: .rooms) { if !names.isEmpty { rooms = Settings.makeRooms(names) } } // version 1
            else { let r = try c.decode([Room].self, forKey: .rooms); if !r.isEmpty { rooms = r } }
        }
    }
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
    var pausedAt: Date? = nil   // optional, since older logs don't have it

    var running: Bool { resumedAt != nil }
    var active: Bool { phase == .focus || phase == .rest }
    var countsUp: Bool { phase == .focus && mode == .stopwatch }
    func elapsed(_ now: Date) -> Double {
        accumulated + (resumedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
    /// How long a stopwatch has been sitting paused, this time around.
    func pausedFor(_ now: Date) -> Double? {
        guard countsUp, !running, let p = pausedAt else { return nil }
        return max(0, now.timeIntervalSince(p))
    }
    func plannedEnd() -> Date? {
        guard active, !countsUp, let r = resumedAt else { return nil }
        return r.addingTimeInterval(max(0, target - accumulated))
    }
}

struct SaveFile: Codable {
    static let current = 3
    var version = SaveFile.current
    var sessions: [Session] = []
    var settings = Settings()
    var timer = TimerState()
    var draftNote = ""
    var draftDoodle: String? = nil
    var shop: [ShopItem] = []
    var purchases: [Purchase] = []
}
extension SaveFile {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(version: try c.decode(Int.self, forKey: .version), sessions: try c.decode([Session].self, forKey: .sessions),
                  settings: try c.decode(Settings.self, forKey: .settings), timer: try c.decode(TimerState.self, forKey: .timer),
                  draftNote: try c.decodeIfPresent(String.self, forKey: .draftNote) ?? "", draftDoodle: try c.decodeIfPresent(String.self, forKey: .draftDoodle),
                  shop: try c.decodeIfPresent([ShopItem].self, forKey: .shop) ?? [], purchases: try c.decodeIfPresent([Purchase].self, forKey: .purchases) ?? [])
    }
}

enum Event: Equatable {
    case started, paused, resumed
    case logged(UUID, completed: Bool)
    case tooShort, discarded
    case breakReady(long: Bool), breakStarted, breakDone, breakSkipped
    case goalReached
    case coins(Int)
}

// MARK: Text helpers

enum Fmt {
    /// "1 coin", "2 coins", "1 more minute"
    static func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }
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

    /// Lowercase, with digits from any script (４５, ٤٥) as 0-9.
    private static func plain(_ s: String) -> String {
        String(s.lowercased().map { c in c.wholeNumberValue.flatMap { (0...9).contains($0) ? Character("\($0)") : nil } ?? c })
    }

    /// "90", "45m", "1h 20m", "1.5h", "1:30" -> minutes
    static func parseDuration(_ raw: String) -> Int? {
        let t = plain(raw).replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }
        func ok(_ v: Double) -> Int? {
            guard v.isFinite, v >= 1, v <= 1440 else { return nil }
            return Int(v.rounded())
        }
        if let m = t.wholeMatch(of: /([0-9]{1,2}):([0-9]{2})/) {
            guard let mins = Int(m.2), mins < 60 else { return nil }
            return ok(Double(m.1)! * 60 + Double(mins))
        }
        if let m = t.wholeMatch(of: /([0-9]+(?:\.[0-9]+)?)(?:m|min|mins|minutes)?/) { return ok(Double(m.1)!) }
        if let m = t.wholeMatch(of: /([0-9]+(?:\.[0-9]+)?)(?:h|hr|hrs|hour|hours)(?:([0-9]{1,2})(?:m|min|mins|minutes)?)?/) {
            return ok(Double(m.1)! * 60 + (m.2.flatMap { Double($0) } ?? 0))
        }
        return nil
    }
    /// "9", "9:30 am", "2pm", "14:05" -> minutes after midnight
    static func parseTime(_ raw: String) -> Int? {
        // Whatever this Mac's own time format is, it has to read back.
        if let d = timeF.date(from: raw.trimmingCharacters(in: .whitespaces)) {
            let c = Calendar.current.dateComponents([.hour, .minute], from: d); return c.hour! * 60 + c.minute!
        }
        let t = plain(raw).filter { !$0.isWhitespace && $0 != "." }
        guard let m = t.wholeMatch(of: /([0-9]{1,2})(?::?([0-9]{2}))?(am|pm|a|p)?/), var h = Int(m.1) else { return nil }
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

/// The note being typed. Kept apart from Store so a keystroke redraws one field, not the window.
@MainActor final class Draft: ObservableObject {
    @Published var note = "" { didSet { if note != oldValue { changed() } } }
    var changed: () -> Void = {}
}

@MainActor final class Store: ObservableObject {
    static let coinSeconds = 1500
    @Published private(set) var sessions: [Session] = [] { didSet { index() } }
    @Published private(set) var shop: [ShopItem] = []
    @Published private(set) var purchases: [Purchase] = []
    @Published var settings = Settings() { didSet { if settings != oldValue { saveSoon() } } }
    @Published private(set) var timer = TimerState()
    let draft = Draft()
    var draftNote: String { get { draft.note } set { draft.note = newValue } }
    var draftDoodle: String? { didSet { if draftDoodle != oldValue { saveSoon() } } }
    @Published private(set) var lastDeleted: Session?
    @Published private(set) var saveError: String?
    @Published private(set) var loadNote: String?   // stays until dismissed

    var onEvent: (Event) -> Void = { _ in }
    let now: () -> Date
    private let file: URL
    private var loading = true
    private var pending: DispatchWorkItem?
    private var dirty = false                       // something isn't on disk yet
    private var backup: (from: URL, to: URL)?       // must exist before the first save
    private var blocked = false                     // there's a log here we can't open or move, so never write over it
    private(set) var writes = 0
    // Totals are looked up constantly while drawing, so they're kept ready.
    private var byDay: [Date: [Int: Int]] = [:]
    private(set) var allTime = 0
    private var coinsSeen = 0
    private var cal: Calendar { Calendar.current }

    init(directory: URL, now: @escaping () -> Date = Date.init, defaultName: String? = nil) {
        self.now = now
        var upgraded = false
        file = directory.appendingPathComponent("log.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: file.path) {
            do {
                let data = try Data(contentsOf: file)
                let f = try JSONDecoder().decode(SaveFile.self, from: data)
                sessions = f.sessions; settings = f.settings; timer = f.timer
                draft.note = f.draftNote; draftDoodle = f.draftDoodle; shop = f.shop; purchases = f.purchases
                if f.version != SaveFile.current { upgraded = true // keep the original beside the converted log
                    backup = (file, directory.appendingPathComponent(f.version < SaveFile.current ? "log-before-v\(SaveFile.current).json" : "log-from-v\(f.version).json"))
                }
                // Every session must have a room to show up in.
                if timer.phase == .idle, !settings.rooms.contains(where: { $0.id == timer.room }) { timer.room = settings.rooms[0].id }
                for id in Set(sessions.map(\.room) + [timer.room]).subtracting(settings.rooms.map(\.id)).sorted() {
                    settings.rooms.append(Room(id: id, name: "Room \(id + 1)"))
                }
                if openRooms.isEmpty { settings.rooms[0].closed = false }
            } catch {
                // Never overwrite a log we couldn't read: set it aside first.
                let aside = directory.appendingPathComponent("log-unreadable-\(Int(now().timeIntervalSince1970)).json")
                do {
                    try FileManager.default.moveItem(at: file, to: aside)
                    loadNote = "Couldn't read your log. It's safe as \(aside.lastPathComponent)"
                } catch { blocked = true; saveError = Store.blockedNote }
            }
        } else if let n = defaultName, !n.isEmpty { settings.name = n }
        draft.changed = { [weak self] in self?.saveSoon() }
        index(); coinsSeen = earned
        loading = false
        if upgraded { save() }
    }

    /// For things that change many times a second, like typing: one write once they settle.
    func saveSoon(after s: Double = 1) {
        guard !loading else { return }
        dirty = true; pending?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.save() } }
        pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }
    private static let blockedNote = "Can't open your log file, so nothing is being saved."
    func dismissNote() { loadNote = nil }
    /// Call before the app quits or goes quiet.
    func flush() { if dirty { save() } }

    func save() {
        guard !loading else { return }
        pending?.cancel(); pending = nil; dirty = true
        guard !blocked else { saveError = Store.blockedNote; return }
        writes += 1
        do {
            if let b = backup {
                if !FileManager.default.fileExists(atPath: b.to.path) { try FileManager.default.copyItem(at: b.from, to: b.to) }
                backup = nil
            }
            let f = SaveFile(sessions: sessions, settings: settings, timer: timer,
                             draftNote: draftNote, draftDoodle: draftDoodle, shop: shop, purchases: purchases)
            try JSONEncoder().encode(f).write(to: file, options: .atomic)
            dirty = false
            if saveError != nil { saveError = nil }
        } catch {
            saveError = "Couldn't save. Is the disk full? Trying again."
            saveSoon(after: 15)
        }
    }

    // Rooms

    var openRooms: [Room] { settings.rooms.filter { !$0.closed } }
    var closedRooms: [Room] { settings.rooms.filter(\.closed) }
    func room(_ id: Int) -> Room { settings.rooms.first { $0.id == id } ?? Room(id: id, name: "Room \(id + 1)") }
    @discardableResult func addRoom(name: String, mascot: Kind, color: Int? = nil) -> Int {
        let id = (settings.rooms.map(\.id) + sessions.map(\.room) + [lastDeleted?.room ?? 0]).max()! + 1
        settings.rooms.append(Room(id: id, name: name, mascot: mascot, color: color ?? nextColor)); return id
    }
    /// The first swatch no open room is using.
    var nextColor: Int {
        let used = Set(openRooms.map(\.color))
        return Room.colorOrder.first { !used.contains($0) } ?? Room.colorOrder[settings.rooms.count % 16]
    }
    func updateRoom(_ r: Room) { if let i = settings.rooms.firstIndex(where: { $0.id == r.id }) { settings.rooms[i] = r } }
    func canClose(_ id: Int) -> Bool { openRooms.count > 1 && !(timer.phase != .idle && timer.room == id) }
    /// Rooms with logged time are only hidden, so no hours are ever lost. Empty ones go away.
    func closeRoom(_ id: Int) {
        guard canClose(id), let i = settings.rooms.firstIndex(where: { $0.id == id }) else { return }
        if sessions.contains(where: { $0.room == id }) || lastDeleted?.room == id { settings.rooms[i].closed = true } else {
            settings.rooms.remove(at: i)
            if timer.room == id { timer.room = openRooms[0].id; save() }
        }
    }
    func reopenRoom(_ id: Int) { var r = room(id); r.closed = false; updateRoom(r) }

    // Log

    func upsert(_ s: Session) { put(s); save(); checkCoins() }
    /// Callers save.
    private func put(_ s: Session) {
        let before = total(on: now())
        if let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i] = s } else { sessions.append(s) }
        sessions.sort { $0.end < $1.end }
        let goal = settings.goalMin * 60
        if goal > 0, before < goal, total(on: now()) >= goal { onEvent(.goalReached) }
    }
    func delete(_ id: UUID) {
        guard let i = sessions.firstIndex(where: { $0.id == id }) else { return }
        lastDeleted = sessions.remove(at: i); save(); checkCoins()
    }
    func undoDelete() { 
        guard let s = lastDeleted else { return }
        lastDeleted = nil; sessions.append(s); sessions.sort { $0.end < $1.end }
        save(); coinsSeen = earned   // already celebrated the first time
    }
    func forgetDeleted() { lastDeleted = nil }

    func overlaps(start: Date, seconds: Int, ignoring: UUID?) -> Bool {
        let end = start.addingTimeInterval(Double(seconds))
        return sessions.contains { $0.id != ignoring && $0.start < end && $0.end > start }
    }

    // Totals (a session counts toward the day it started)

    /// Also called when the day or time zone changes.
    func index() {
        byDay = [:]; allTime = 0
        for s in sessions { byDay[cal.startOfDay(for: s.start), default: [:]][s.room, default: 0] += s.seconds; allTime += s.seconds }
    }
    func rooms(on day: Date) -> [Int: Int] { byDay[cal.startOfDay(for: day)] ?? [:] }
    func total(on day: Date, room: Int? = nil) -> Int {
        let d = rooms(on: day)
        return room.map { d[$0] ?? 0 } ?? d.values.reduce(0, +)
    }
    func week(ending d: Date) -> [Date] {
        let s = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: d))!
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: s)! }
    }
    func total(from a: Date, days: Int, room: Int? = nil) -> Int {
        (0..<days).reduce(0) { $0 + total(on: cal.date(byAdding: .day, value: $1, to: a)!, room: room) }
    }
    var streak: Int {
        let days = byDay
        // Some places skip midnight when the clocks change, so find each day's real start.
        func before(_ d: Date) -> Date { cal.startOfDay(for: cal.date(byAdding: .day, value: -1, to: d)!) }
        var d = cal.startOfDay(for: now()), n = 0
        if days[d] == nil { d = before(d) }
        while days[d] != nil { n += 1; d = before(d) }
        return n
    }

    // Coins: one for every 25 minutes worked, worked out from the log so the two can't disagree.
    // Leftover minutes carry over, and the session in progress counts as it goes.

    var workedSeconds: Int {
        guard timer.phase == .focus else { return allTime }
        let e = timer.elapsed(now())
        return allTime + Int(timer.mode == .pomo ? min(e, timer.target) : e)
    }
    var earned: Int { workedSeconds / Store.coinSeconds }
    var coins: Int { earned - purchases.reduce(0) { $0 + $1.price } }
    var toNextCoin: Int { Store.coinSeconds - workedSeconds % Store.coinSeconds }
    private func checkCoins() {
        let e = earned, before = coinsSeen
        coinsSeen = e
        if e > before { onEvent(.coins(e - before)) }
    }

    // Shop

    func bought(_ i: ShopItem) -> Bool { purchases.contains { $0.item == i.id && $0.once != false } }
    var shelf: [ShopItem] { shop.filter { !($0.once && bought($0)) } }
    func saveItem(_ i: ShopItem) {
        var i = i; i.price = min(9999, max(1, i.price))
        if let k = shop.firstIndex(where: { $0.id == i.id }) { shop[k] = i } else { shop.append(i) }
        save()
    }
    func removeItem(_ id: UUID) { shop.removeAll { $0.id == id }; save() }
    @discardableResult func buy(_ id: UUID) -> Bool {
        guard let i = shelf.first(where: { $0.id == id }), coins >= i.price else { return false }
        purchases.append(Purchase(item: i.id, name: i.name, price: i.price, date: now(), once: i.once)); save(); return true
    }
    func refund(_ id: UUID) { purchases.removeAll { $0.id == id }; save() }

    // Timer

    var currentRound: Int {   // 1-based round in progress, or the next one up
        let today = timer.roundDay.map { cal.isDate($0, inSameDayAs: now()) } ?? false
        return (today ? timer.round : 0) % max(1, settings.rounds) + 1
    }
    func setMode(_ m: Mode) { if timer.phase == .idle, timer.mode != m { timer.mode = m; save() } }

    func start(room: Int) {
        guard !timer.active else { return }
        let t = now()
        if !(timer.roundDay.map { cal.isDate($0, inSameDayAs: t) } ?? false) { timer.round = 0; timer.roundDay = t }
        timer.phase = .focus; timer.room = room
        timer.target = Double(settings.focusMin * 60)
        timer.startedAt = t; timer.resumedAt = t; timer.pausedAt = nil; timer.accumulated = 0
        save(); onEvent(.started)
    }
    func pause() {
        guard timer.active, timer.running else { return }
        let t = now()
        timer.accumulated = timer.elapsed(t); timer.resumedAt = nil; timer.pausedAt = t
        save(); onEvent(.paused)
    }
    func resume() {
        guard timer.active, !timer.running else { return }
        timer.resumedAt = now(); timer.pausedAt = nil; save(); onEvent(.resumed)
    }
    /// The Mac's clock was changed by hand: keep the time worked so far, not the jump.
    func clockMoved(by s: Double) {
        if timer.active, let p = timer.pausedAt { timer.pausedAt = p + s; save(); return }
        guard timer.resumedAt != nil else { return }
        timer.resumedAt! += s; timer.startedAt = timer.startedAt.map { $0 + s }; save()
    }
    func moveTimer(to room: Int) { timer.room = room; save() }

    /// Stop now and log what was done so far.
    func finish() {
        guard timer.phase == .focus else { return }
        let secs = Int(timer.elapsed(now()))
        guard secs >= 60 else { reset(); onEvent(.tooShort); checkCoins(); return }
        if timer.mode == .pomo, Double(secs) >= timer.target { tick(); return }
        log(seconds: secs, completed: false)
        reset(); checkCoins()
    }
    func discard() { guard timer.phase == .focus else { return }; reset(); onEvent(.discarded); checkCoins() }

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

    func tick() { advance(); checkCoins() }
    private func advance() {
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
            if settings.autoBreak { startBreak(at: ended); advance() } else { onEvent(.breakReady(long: long)) }
        } else {
            reset(); onEvent(.breakDone)
        }
    }

    private func log(seconds: Int, completed: Bool) {
        let s = Session(room: timer.room, start: timer.startedAt ?? now(), seconds: seconds,
                        note: draftNote.trimmingCharacters(in: .whitespacesAndNewlines), doodle: draftDoodle)
        draftNote = ""; draftDoodle = nil
        onEvent(.logged(s.id, completed: completed))
        put(s)
    }
    private func reset() {
        timer.phase = .idle; timer.startedAt = nil; timer.resumedAt = nil; timer.pausedAt = nil; timer.accumulated = 0
        save()
    }
}
