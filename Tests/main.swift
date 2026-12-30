import Foundation
@MainActor func run() {
    var fails = 0, n = 0
    func check(_ c: Bool, _ m: String, line: Int = #line) { n += 1; if !c { fails += 1; print("FAIL line \(line): \(m)") } }
    func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("pomotest-\(UUID())") }
    let cal = Calendar.current
    var t = cal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 10))!
    let dir = tmp(); var ev: [Event] = []
    let s = Store(directory: dir, now: { t }); s.onEvent = { if case .coins = $0 { return }; ev.append($0) }
    s.draftNote = " essay "; s.draftDoodle = "x"
    s.start(room: 1); t += 600; s.pause(); t += 900; s.tick()
    check(s.timer.elapsed(t) == 600, "pause freezes time")
    s.resume(); t += 899; s.tick(); check(s.sessions.isEmpty, "not early")
    t += 500; s.tick()
    check(s.sessions.count == 1 && s.sessions[0].seconds == 1500, "overshoot logs exactly 25m")
    check(s.sessions[0].note == "essay" && s.sessions[0].doodle == "x" && s.sessions[0].room == 1, "draft attached")
    check(s.draftNote.isEmpty && s.draftDoodle == nil && s.timer.phase == .breakReady, "draft cleared")
    check(ev.last == .breakReady(long: false), "short break")
    s.startBreak(); t += 300; s.tick(); check(s.timer.phase == .idle && ev.last == .breakDone, "break ends")
    s.start(room: 0); t += 59; s.finish(); check(s.sessions.count == 1 && ev.last == .tooShort, "under a minute")
    s.start(room: 0); t += 720; s.finish(); check(s.sessions.last?.seconds == 720, "early finish")
    s.start(room: 0); t += 720; s.discard(); check(s.sessions.count == 2, "discard")
    s.setMode(.stopwatch); s.start(room: 0); t += 4000; s.tick(); check(s.timer.active, "stopwatch keeps going")
    s.finish(); check(s.sessions.last?.seconds == 4000, "stopwatch log")
    s.setMode(.pomo)
    for i in 2...4 { s.start(room: 0); t += 1500; s.tick(); check(ev.last == .breakReady(long: i == 4), "long break \(i)"); s.skipBreak() }
    check(s.currentRound == 1, "round wraps")
    // relaunch mid-focus, app closed past the end, auto break also elapsed
    s.settings.autoBreak = true; s.start(room: 2); let began = t; t += 7200
    let s2 = Store(directory: dir, now: { t }); s2.tick()
    check(s2.sessions.last?.room == 2 && s2.sessions.last?.seconds == 1500 && s2.sessions.last?.start == began, "relaunch logs planned session")
    check(s2.timer.phase == .idle, "elapsed auto break resolved")
    let c = s2.sessions.count, x = s2.sessions[0]
    s2.delete(x.id); check(s2.sessions.count == c-1, "delete"); s2.undoDelete(); check(s2.sessions.contains(x), "undo")
    // manual + streak + goal
    let m = Store(directory: tmp(), now: { t }); var goals = 0; m.onEvent = { if $0 == .goalReached { goals += 1 } }
    for d in [0, 1, 2, 4] { m.upsert(Session(room: 0, start: cal.date(byAdding: .day, value: -d, to: t)!, seconds: 7200)) }
    check(m.streak == 3, "streak \(m.streak)"); check(goals == 1, "goal once, not for past days")
    check(m.overlaps(start: t + 60, seconds: 60, ignoring: nil) && !m.overlaps(start: t + 7200, seconds: 60, ignoring: nil), "overlap")
    check(m.week(ending: t).count == 7 && cal.isDate(m.week(ending: t)[6], inSameDayAs: t), "week")
    check(m.total(from: m.week(ending: t)[0], days: 7) == 7200 * 4, "week total")
    // corrupt file is preserved
    let bad = tmp(); try! FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
    try! Data("nope".utf8).write(to: bad.appendingPathComponent("log.json"))
    let b = Store(directory: bad, now: { t }); b.save()
    check(try! FileManager.default.contentsOfDirectory(atPath: bad.path).count == 2, "corrupt kept")
    for (a, e) in [("90", 90), ("45m", 45), ("1h 20m", 80), ("1.5h", 90), ("1:30", 90), ("2h", 120), ("1h20", 80), ("0", nil), ("abc", nil), ("1:75", nil), ("99h", nil), ("99999999999999999999999", nil)] as [(String, Int?)] { check(Fmt.parseDuration(a) == e, "dur \(a)") }
    for (a, e) in [("9", 540), ("9:30 am", 570), ("9:30\u{202F}PM", 1290), ("12am", 0), ("12 pm", 720), ("14:05", 845), ("930", 570), ("25", nil), ("13pm", nil), ("9:75", nil), ("", nil)] as [(String, Int?)] { check(Fmt.parseTime(a) == e, "time \(a)") }
    // rooms
    let r = Store(directory: tmp(), now: { t })
    for i in 0..<40 { check(r.addRoom(name: "R\(i)", mascot: .pill) == 4 + i, "ids are unique") }
    check(r.openRooms.count == 44, "44 rooms")
    r.upsert(Session(room: 5, start: t, seconds: 600)); r.closeRoom(5); r.closeRoom(6)
    check(r.room(5).closed && r.closedRooms.count == 1 && r.total(on: t) == 600, "used room hidden, time kept")
    check(!r.settings.rooms.contains { $0.id == 6 }, "empty room removed")
    r.reopenRoom(5); check(!r.room(5).closed, "reopen")
    r.start(room: 7); r.closeRoom(7); check(!r.room(7).closed && r.settings.rooms.contains { $0.id == 7 }, "can't close a live room")
    // version 1 file upgrade
    let v1 = tmp(); try! FileManager.default.createDirectory(at: v1, withIntermediateDirectories: true)
    try! Data(#"{"version":1,"sessions":[{"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","room":2,"start":700000000,"seconds":1500,"note":"hi"},{"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E50","room":9,"start":700009000,"seconds":60,"note":""}],"settings":{"name":"Ann","color":3,"shell":2,"focusMin":50,"shortMin":5,"longMin":15,"rounds":4,"goalMin":90,"sound":false,"autoBreak":true,"rooms":["W","S","P","L"]},"timer":{"phase":"idle","mode":"pomo","room":1,"target":0,"accumulated":0,"round":2},"draftNote":"d"}"#.utf8).write(to: v1.appendingPathComponent("log.json"))
    let u = Store(directory: v1, now: { t })
    check(u.saveError == nil && u.sessions.count == 2 && u.settings.name == "Ann" && u.settings.focusMin == 50 && u.settings.goalMin == 90 && u.draftNote == "d", "v1 values survive")
    check(u.settings.rooms.map(\.name) == ["W", "S", "P", "L", "Room 10"] && u.room(2).name == "P", "v1 rooms survive")
    check(FileManager.default.fileExists(atPath: v1.appendingPathComponent("log-before-v3.json").path), "v1 backup kept")
    check(!u.settings.dark && u.settings.shades, "older logs open in light mode, sunglasses ready")
    u.settings.dark = true; u.settings.shades = false
    u.save(); let u2 = Store(directory: v1, now: { t }); check(u2.settings == u.settings && u2.sessions == u.sessions, "v2 round trip")
    let old = try! String(contentsOf: v1.appendingPathComponent("log.json"), encoding: .utf8)
    check(old.contains("\"version\":3"), "upgrade saved right away")
    for (json, ok) in [(#"[{"id":0,"name":"A","mascot":"dragonfruit"}]"#, true), (#"["A",{"id":1,"name":"B"}]"#, false)] {
        let m = tmp(); try! FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        try! Data(#"{"version":2,"sessions":[],"settings":{"rooms":\#(json)},"timer":{"phase":"idle","mode":"pomo","room":0,"target":0,"accumulated":0,"round":0},"draftNote":""}"#.utf8).write(to: m.appendingPathComponent("log.json"))
        let x = Store(directory: m, now: { t })
        check(ok ? x.saveError == nil && x.settings.rooms.count == 1 && x.room(0).name == "A" : x.loadNote != nil, "rooms \(json)")
        if !ok { check(try! FileManager.default.contentsOfDirectory(atPath: m.path).contains { $0.hasPrefix("log-unreadable") }, "damaged file kept") }
    }
    // colors
    check(u.settings.rooms.map(\.color).prefix(4) == Room.colorOrder.prefix(4), "upgraded rooms get distinct colors")
    let cr = Store(directory: tmp(), now: { t }); for i in 0..<12 { cr.addRoom(name: "\(i)", mascot: .egg) }
    check(Set(cr.openRooms.map(\.color)).count == 16, "16 rooms, 16 colors")
    // coins and shop
    let cd = tmp(); var got = 0; let k = Store(directory: cd, now: { t }); k.onEvent = { if case .coins(let n) = $0 { got += n } }
    k.upsert(Session(room: 0, start: t - 9000, seconds: 1400)); check(k.coins == 0 && k.toNextCoin == 100, "no coin yet")
    k.setMode(.stopwatch); k.start(room: 0); t += 99; k.tick(); check(k.coins == 0, "99s: not yet")
    t += 1; k.tick(); check(k.coins == 1 && got == 1, "coin lands mid-session")
    t += 1500; k.tick(); check(k.coins == 2 && got == 2, "and every 25 minutes after")
    k.finish(); check(k.coins == 2 && got == 2, "logging doesn't pay twice")
    k.setMode(.pomo); k.start(room: 0); t += 9999; k.tick(); check(k.coins == 3 && got == 3, "a pomodoro pays once even if we're late")
    k.start(room: 0); t += 1499; k.tick(); check(k.coins == 3, "almost"); k.discard(); check(k.coins == 3 && got == 3, "discarded time doesn't pay")
    let treat = ShopItem(name: "Boba", price: 2), toy = ShopItem(name: "Game", price: 1, once: true), big = ShopItem(name: "Trip", price: 0)
    k.saveItem(treat); k.saveItem(toy); k.saveItem(big); check(k.shop[2].price == 1, "price is at least 1")
    check(k.buy(treat.id) && k.coins == 1 && k.shelf.count == 3, "buy, stays on the shelf")
    check(!k.buy(treat.id) && k.coins == 1, "can't overspend")
    check(k.buy(toy.id) && k.coins == 0 && !k.shelf.contains(toy) && !k.buy(toy.id), "one-time item leaves")
    let k2 = Store(directory: cd, now: { t }); check(k2.coins == 0 && k2.purchases.count == 2 && k2.shop == k.shop, "shop survives relaunch")
    k2.refund(k2.purchases[1].id); check(k2.coins == 1 && k2.shelf.contains(toy), "return brings it back")
    k2.removeItem(treat.id); check(k2.coins == 1 && k2.purchases.count == 1, "removing an item keeps what you spent")
    // typing doesn't hammer the disk
    let w0 = k2.writes; for i in 0..<50 { k2.draftNote = "note \(i)" }; check(k2.writes == w0, "no write per keystroke")
    k2.flush(); check(k2.writes == w0 + 1 && Store(directory: cd, now: { t }).draftNote == "note 49", "one write, nothing lost")
    // fast totals match the slow way
    let slow = k2.sessions.filter { cal.isDate($0.start, inSameDayAs: t) }.reduce(0) { $0 + $1.seconds }
    check(k2.total(on: t) == slow && k2.allTime == k2.sessions.reduce(0) { $0 + $1.seconds }, "indexed totals")
    // dances: everyone stays on stage, and nobody teleports in view
    for width in [500.0, 640, 940, 1500] { for mode in [StageMode.dance, .idle, .nap] { for hero in width == 640 ? Kind.allCases : [.tomato, .pill, .mushroom] {
        var last: [Kind: Double] = [:], lastY: [Kind: Double] = [:], bad = ""
        for k in 0..<(20 * 120) {
            let f = Dance.frame(mode, t: Double(k) / 20, hero: hero, width: width)
            if Set(f.actors.map(\.kind)).count != f.actors.count { bad = "duplicate at \(k)" }
            var x: [Kind: Double] = [:], ys: [Kind: Double] = [:]
            for a in f.actors {
                x[a.kind] = a.x; ys[a.kind] = a.y
                if !a.x.isFinite || a.y < -1 || a.y > 96 { bad = "\(a.kind) y \(a.y) at \(k)" }
                if let p = last[a.kind], abs(p - a.x) > max(34, width / 17), (0...width).contains(p), (0...width).contains(a.x) { bad = "\(a.kind) x jump \(p)->\(a.x) at \(Double(k) / 20)" }
                if let p = lastY[a.kind], abs(p - a.y) > 40 { bad = "\(a.kind) y jump at \(Double(k) / 20)" }
            }
            last = x; lastY = ys
        }
        check(bad.isEmpty, "\(Int(width)) \(mode) \(hero): \(bad)")
    } } }
    print("\(n - fails)/\(n) passed"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
