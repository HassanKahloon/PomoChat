import Foundation
/// Trouble: files that won't open or save, midnight and clock changes, and thousands of random actions.
@MainActor func run() {
    setvbuf(stdout, nil, _IOLBF, 0)
    var fails = 0, n = 0
    func check(_ c: Bool, _ m: String, line: Int = #line) { n += 1; if !c { fails += 1; print("FAIL line \(line): \(m)") } }
    let fm = FileManager.default, cal = Calendar.current
    func tmp() -> URL { let u = fm.temporaryDirectory.appendingPathComponent("pomostress-\(UUID())"); try! fm.createDirectory(at: u, withIntermediateDirectories: true); return u }
    func mode(_ m: Int, _ u: URL) { try! fm.setAttributes([.posixPermissions: m], ofItemAtPath: u.path) }
    var t = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 10))!

    // A log that exists but can't be opened must survive.
    do {
        let d = tmp(), f = d.appendingPathComponent("log.json")
        let a = Store(directory: d, now: { t }); a.upsert(Session(room: 0, start: t - 4000, seconds: 3000)); let good = try! Data(contentsOf: f)
        mode(0o000, f)
        let b = Store(directory: d, now: { t }); check(b.loadNote != nil, "says it couldn't read the log")
        b.upsert(Session(room: 0, start: t - 900, seconds: 600)); b.flush(); check(b.loadNote != nil && b.saveError == nil, "and keeps saying so after saving")
        let all = try! fm.contentsOfDirectory(at: d, includingPropertiesForKeys: nil); for u in all { mode(0o644, u) }
        check(all.contains { (try? Data(contentsOf: $0)) == good }, "unopenable log is still on disk after a save")
    }
    // A failed save says so, and catches up when it can.
    do {
        let d = tmp(), a = Store(directory: d, now: { t }); a.upsert(Session(room: 0, start: t - 9000, seconds: 600)); mode(0o555, d)
        a.upsert(Session(room: 0, start: t - 4000, seconds: 600)); check(a.saveError != nil, "failed save is reported"); check(a.sessions.count == 2, "and stays in memory")
        mode(0o755, d); a.save(); check(a.saveError == nil && Store(directory: d, now: { t }).sessions.count == 2, "recovers")
    }
    do { // the folder is locked too, so it can't even be set aside
        let d = tmp(), f = d.appendingPathComponent("log.json"); try! Data("precious".utf8).write(to: f); mode(0o000, f); mode(0o555, d)
        let a = Store(directory: d, now: { t }); mode(0o755, d); a.upsert(Session(room: 0, start: t - 900, seconds: 600)); a.flush(); mode(0o644, f)
        check((try? Data(contentsOf: f)) == Data("precious".utf8) && a.saveError != nil, "never writes over a log it couldn't move")
    }
    do { // quitting right after a failed save still saves
        let d = tmp(), a = Store(directory: d, now: { t }); a.save(); mode(0o555, d); a.upsert(Session(room: 0, start: t - 4000, seconds: 600)); mode(0o755, d); a.flush()
        check(Store(directory: d, now: { t }).sessions.count == 1, "quit retries a failed save")
    }
    do { // every version of the file on disk is consistent, so a crash can't log a session twice
        let d = tmp(), a = Store(directory: d, now: { t }); a.start(room: 0); let w = a.writes; t += 1500; a.tick(); check(a.writes == w + 1, "finishing is a single write, was \(a.writes - w)")
        a.skipBreak(); a.start(room: 0); let v = a.writes; t += 700; a.finish(); check(a.writes == v + 1, "so is stopping early")
    }
    do { // newer file
        let d = tmp(), f = d.appendingPathComponent("log.json"); Store(directory: d, now: { t }).save()
        let new = String(decoding: try! Data(contentsOf: f), as: UTF8.self).replacingOccurrences(of: "\"version\":3", with: "\"version\":9,\"extra\":1"); try! Data(new.utf8).write(to: f)
        _ = Store(directory: d, now: { t }); check((try? String(contentsOf: d.appendingPathComponent("log-from-v9.json"), encoding: .utf8)) == new, "a newer log is kept")
    }
    do { // a closed empty room stays gone
        let d = tmp(), a = Store(directory: d, now: { t }), r = a.addRoom(name: "Temp", mascot: .egg); a.start(room: r); a.discard(); a.closeRoom(r); a.flush()
        check(Store(directory: d, now: { t }).settings.rooms.count == 4, "closed empty room doesn't come back")
    }
    do { // clock set back an hour, 20 minutes in, then forward
        let a = Store(directory: tmp(), now: { t }); a.start(room: 0); t += 1200; t -= 3600; a.clockMoved(by: -3600); check(a.timer.elapsed(t) == 1200, "clock set back")
        t += 86400; a.clockMoved(by: 86400); a.tick(); check(a.timer.elapsed(t) == 1200 && a.coins == 0, "clock set forward"); t += 60; a.finish(); check(a.sessions.first?.seconds == 1260, "logs the real time")
    }
    do { // breaks, undo and one-time items
        var ev: [Event] = []; let a = Store(directory: tmp(), now: { t }); a.onEvent = { ev.append($0) }
        a.start(room: 0); t += 1500; a.tick(); a.setMode(.pomo); check(a.timer.phase == .breakReady, "choosing the same mode keeps the break")
        a.skipBreak(); a.settings.goalMin = 20; ev = []; let id = a.sessions[0].id; a.delete(id); check(a.coins == 0, "deleting takes the coin back"); a.undoDelete(); check(ev.isEmpty && a.coins == 1 && a.sessions.count == 1, "undo is quiet: \(ev)")
        var it = ShopItem(name: "Tea", price: 1); a.saveItem(it); check(a.buy(it.id), "buy"); it.once = true; a.saveItem(it); check(a.shelf.count == 1, "now one-time, still on the shelf")
        a.upsert(Session(room: 0, start: t - 9000, seconds: 1500)); check(a.buy(it.id) && a.shelf.isEmpty, "then leaves once bought")
    }
    // Damaged files: cut short at every tenth byte, never lost and never crashing.
    do {
        let d = tmp(), f = d.appendingPathComponent("log.json"), a = Store(directory: d, now: { t }); a.upsert(Session(room: 0, start: t - 4000, seconds: 3000, note: "é🍅"))
        let good = try! Data(contentsOf: f); var lost = 0
        for cut in stride(from: 0, to: good.count, by: 10) {
            let e = tmp(), g = e.appendingPathComponent("log.json"), bad = good.prefix(cut); try! bad.write(to: g)
            let b = Store(directory: e, now: { t }); b.save()
            if !(try! fm.contentsOfDirectory(at: e, includingPropertiesForKeys: nil)).contains(where: { (try? Data(contentsOf: $0)) == bad }) { lost += 1 }
        }
        check(lost == 0, "\(lost) damaged files were overwritten")
        // odd but valid values shouldn't reach the screens
        var j = try! JSONSerialization.jsonObject(with: good) as! [String: Any], st = j["settings"] as! [String: Any]
        st["color"] = 99; st["focusMin"] = 0; st["rounds"] = 0; st["goalMin"] = -5; j["settings"] = st
        try! JSONSerialization.data(withJSONObject: j).write(to: f)
        let b = Store(directory: d, now: { t }); check((0..<16).contains(b.settings.color), "color in range"); check(b.settings.focusMin >= 1, "focus length is at least a minute"); check(b.currentRound >= 1, "round")
        check(b.sessions.count == 1, "sessions kept")
    }
    // Midnight: a session counts toward the day it began, streaks hold until the day is over.
    do {
        t = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 23, minute: 50))!
        let a = Store(directory: tmp(), now: { t }); a.start(room: 0); t += 1500; a.tick()
        check(a.total(on: t) == 0 && a.total(on: t - 86400) == 1500, "belongs to the day it started"); check(a.streak == 1 && a.coins == 1, "streak and coin")
        t += 86400; check(a.streak == 0, "a missed day ends the streak")
    }
    // Clock changes, every day of the year.
    do {
        let a = Store(directory: tmp(), now: { t }); var day = cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        for _ in 0..<365 { a.upsert(Session(room: 0, start: day, seconds: 600)); day = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: day)!) }
        t = cal.date(byAdding: .hour, value: -1, to: day)!
        check(a.streak == 365, "streak through clock changes: \(a.streak)"); check(a.total(from: a.week(ending: t)[0], days: 7) == 4200, "week total")
        var d = t, bad = 0; for _ in 0..<359 { let w = a.week(ending: d); if Set(w).count != 7 || w.contains(where: { a.total(on: $0) != 600 }) { bad += 1 }; d = cal.date(byAdding: .day, value: -1, to: d)! }
        check(bad == 0, "\(bad) weeks came out wrong")
    }
    // The clock is set back mid-session.
    do {
        let a = Store(directory: tmp(), now: { t }); a.start(room: 0); t -= 3600; a.tick(); check(a.timer.elapsed(t) == 0 && a.coins == 0, "no negative time"); a.finish(); check(a.sessions.isEmpty, "nothing logged")
    }
    // Random actions. After each: totals, coins and the file must agree.
    for seed in 1...6 as ClosedRange<UInt64> {
        var x = seed &* 0x9E3779B97F4A7C15
        func r(_ n: Int) -> Int { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Int(x % UInt64(n)) }
        t = cal.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 9))!
        let d = tmp(); var a = Store(directory: d, now: { t }), bad = "", idles = 0
        for i in 0..<2500 where bad.isEmpty {
            t += Double(r(900))
            let op = r(22)
            switch op {
            case 0, 1: a.start(room: a.openRooms[r(a.openRooms.count)].id)
            case 2: a.pause()
            case 3: a.resume()
            case 4: a.finish()
            case 5: if r(3) == 0 { a.discard() }
            case 6, 7, 8: a.tick()
            case 9: a.startBreak()
            case 10: a.skipBreak()
            case 11: a.setMode(r(2) == 0 ? .pomo : .stopwatch)
            case 12: a.upsert(Session(room: a.openRooms[r(a.openRooms.count)].id, start: t - Double(r(900_000) + 7200), seconds: 60 * (r(120) + 1)))
            case 13: if let s = a.sessions.randomElement(), r(2) == 0 { a.delete(s.id) }
            case 14: a.undoDelete()
            case 15: if a.settings.rooms.count < 40 { a.addRoom(name: "R\(i)", mascot: .egg) }
            case 16: a.closeRoom(a.openRooms[r(a.openRooms.count)].id)
            case 17: if let c = a.closedRooms.first { a.reopenRoom(c.id) }
            case 18: a.saveItem(ShopItem(name: "I\(i)", price: r(9), once: r(2) == 0))
            case 19: if !a.shelf.isEmpty { let it = a.shelf[r(a.shelf.count)], c = a.coins, ok = a.buy(it.id); if ok != (c >= it.price) || (ok && a.coins != c - it.price) { bad = "buying" } }
            case 20: if let p = a.purchases.last { a.refund(p.id) }
            default: a.flush(); a.save(); let b = Store(directory: d, now: { t }); if b.sessions != a.sessions || b.timer != a.timer || b.settings != a.settings || b.purchases != a.purchases || b.shop != a.shop { bad = "relaunch changed " + [b.sessions != a.sessions ? "sessions" : "", b.timer != a.timer ? "timer \(a.timer) \(b.timer)" : "", b.settings != a.settings ? "settings" : "", b.purchases != a.purchases ? "purchases" : "", b.shop != a.shop ? "shop" : ""].joined(separator: " ") }; a = b
            }
            if a.allTime != a.sessions.reduce(0, { $0 + $1.seconds }) { bad = "all-time total" }
            if a.coins != a.workedSeconds / 1500 - a.purchases.reduce(0, { $0 + $1.price }) { bad = "coins" }
            if !(1...1500).contains(a.toNextCoin) { bad = "next coin \(a.toNextCoin)" }
            if a.openRooms.isEmpty { bad = "no rooms" }
            if a.sessions.contains(where: { s in !a.settings.rooms.contains { $0.id == s.room } }) { bad = "session lost its room" }
            if Set(a.settings.rooms.map(\.id)).count != a.settings.rooms.count { bad = "two rooms share an id" }
            if a.timer.phase != .idle, !a.openRooms.contains(where: { $0.id == a.timer.room }) { bad = "timer in a closed room" }
            if a.timer.phase == .idle { idles += 1 }
            if !bad.isEmpty { bad += " after step \(i), action \(op)" }
        }
        check(bad.isEmpty, "seed \(seed): \(bad)"); check(!bad.isEmpty || idles > 100 && idles < 2400, "seed \(seed) exercised the timer")
    }
    // Years of use stay quick.
    do {
        t = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))!
        let d = tmp(), many = (0..<20_000).map { Session(room: $0 % 4, start: t - Double($0) * 5000 - 9000, seconds: 1500) }
        try! JSONEncoder().encode(SaveFile(sessions: many.reversed())).write(to: d.appendingPathComponent("log.json"))
        var c = Date(); let a = Store(directory: d, now: { t }); let load = Date().timeIntervalSince(c)
        c = Date(); a.upsert(Session(room: 0, start: t - 3000, seconds: 1500)); let add = Date().timeIntervalSince(c)
        c = Date(); for _ in 0..<1000 { _ = a.total(on: t); _ = a.coins }; let look = Date().timeIntervalSince(c)
        print(String(format: "  20,000 sessions: open %.2fs, add %.2fs, 1,000 lookups %.3fs", load, add, look))
        check(a.sessions.count == 20_001 && load < 2 && add < 1 && look < 0.2, "speed")
    }
    // What the forms print, they can read back.
    var miss = ""; for m in 1...1440 where Fmt.parseDuration(Fmt.dur(m * 60)) != m { miss = Fmt.dur(m * 60) }; check(miss.isEmpty, "length '\(miss)' doesn't read back")
    miss = ""; let base = cal.startOfDay(for: t); for m in 0..<1440 { let s = Fmt.time(base + Double(m * 60)); if Fmt.parseTime(s) != m { miss = s } }; check(miss.isEmpty, "time '\(miss)' doesn't read back")
    check(Fmt.parseDuration("４５") == 45 && Fmt.parseDuration("٤٥") == 45 && Fmt.parseDuration("１h ３０m") == 90 && Fmt.parseTime("１４:０５") == 845, "digits from other scripts")
    for s in ["½", "十", "४५h", "", " ", "abc", "-5", "1:99", "99999999999999999999", "9999999999h", "25:00", "🍅", "1e400", "nan", "inf", "0", "."] { _ = Fmt.parseDuration(s); _ = Fmt.parseTime(s) }
    check(true, "junk text doesn't crash")
    print("Stress \(Locale.current.identifier) \(TimeZone.current.identifier): \(n - fails)/\(n) passed"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
