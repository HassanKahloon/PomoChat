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
    // From here the clock starts at ten in the morning, so nothing below can run into midnight by accident.
    t = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 10))!
    // undo, edits and rooms reach the disk
    do {
        let d = tmp(), a = Store(directory: d, now: { t }); func reopened() -> Store { Store(directory: d, now: { t }) }
        a.upsert(Session(room: 1, start: t - 9000, seconds: 3000, note: "keep", doodle: "AQE=")); let one = a.sessions[0]
        a.delete(one.id); check(reopened().sessions.isEmpty, "a delete is saved")
        a.undoDelete(); check(reopened().sessions == [one], "undo survives a relaunch"); a.undoDelete(); check(a.sessions.count == 1, "undo works once")
        var e = one; e.room = 2; e.seconds = 1200; e.start = t - 86400 * 2; a.upsert(e)
        check(a.sessions == [e] && a.total(on: one.start) == 0 && a.total(on: e.start, room: 2) == 1200 && a.allTime == 1200 && a.coins == 0, "an edit replaces the session and its totals")
        check(reopened().sessions == [e], "and is saved")
        a.delete(e.id); a.closeRoom(2); check(a.room(2).closed, "a room with something to undo is only hidden"); a.undoDelete(); check(a.rooms(on: e.start) == [2: 1200], "so undo still has its room")
        a.start(room: 0); a.moveTimer(to: 3); check(reopened().timer.room == 3, "moving the timer is saved"); t += 1500; a.tick(); check(a.sessions.last?.room == 3, "and logs in the new room"); a.skipBreak()
        a.settings.dance = false; a.draftDoodle = "AgI="; a.flush(); let r = reopened(); check(!r.settings.dance && r.draftDoodle == "AgI=", "settings and the unsent doodle are saved")
    }
    // buttons that don't apply right now do nothing
    do {
        var ev: [Event] = []; let a = Store(directory: tmp(), now: { t }); a.onEvent = { ev.append($0) }
        func same(_ what: String, _ go: () -> Void) { ev = []; let before = a.timer; go(); check(a.timer == before && ev.isEmpty && a.sessions.isEmpty, "\(what) does nothing: \(ev)") }
        for (n, go) in [("pause", a.pause), ("resume", a.resume), ("finish", a.finish), ("discard", a.discard), ("skip", a.skipBreak), ("break", { a.startBreak() })] { same("idle: \(n)", go) }
        a.start(room: 1); same("running: resume", a.resume); same("running: start") { a.start(room: 2) }; same("running: skip", a.skipBreak); same("running: break") { a.startBreak() }; same("running: mode") { a.setMode(.stopwatch) }
        a.pause(); same("paused: pause", a.pause); same("paused: start") { a.start(room: 2) }
        // breaks can be paused, and finishing one never logs time
        a.resume(); t += 1500; a.tick(); let logged = a.sessions; a.startBreak(); t += 100; a.pause(); t += 5000; a.tick(); check(a.timer.phase == .rest && a.timer.elapsed(t) == 100, "a paused break waits")
        a.finish(); a.discard(); check(a.timer.phase == .rest, "a break can't be finished or tossed"); a.resume(); t += 200; a.tick(); check(a.timer.phase == .idle && a.sessions == logged, "a break isn't work")
    }
    // break lengths, and rounds start over each morning
    do {
        let a = Store(directory: tmp(), now: { t }); a.settings.shortMin = 3; a.settings.longMin = 20; a.settings.rounds = 2; a.settings.focusMin = 10
        a.start(room: 0); a.settings.focusMin = 50; t += 600; a.tick(); check(a.sessions.last?.seconds == 600, "changing the length doesn't touch a running session")
        check(a.timer.phase == .breakReady && a.timer.target == 180, "short break length"); a.skipBreak(); check(a.currentRound == 2, "second round")
        a.start(room: 0); t += 3000; a.tick(); check(a.timer.target == 1200, "long break length"); a.skipBreak()
        a.start(room: 0); t += 3000; a.tick(); a.skipBreak(); check(a.currentRound == 2, "mid-set"); t += 86400; check(a.currentRound == 1, "a new day starts at round one")
    }
    // coins after the log shrinks
    do {
        let a = Store(directory: tmp(), now: { t }); a.upsert(Session(room: 0, start: t - 9000, seconds: 3000)); let tea = ShopItem(name: "Tea", price: 2); a.saveItem(tea)
        check(a.buy(tea.id) && a.coins == 0, "spent"); a.delete(a.sessions[0].id); check(a.coins == -2 && !a.buy(tea.id) && a.purchases.count == 1, "a debt buys nothing")
        a.saveItem(ShopItem(name: "Car", price: 123_456)); check(a.shop.last?.price == 9999, "price has a ceiling"); check(!a.buy(UUID()), "unknown item")
    }
    // the clock, and a full log exactly as version 4.0 writes it
    check([0, 59, 60, 3599, 3600, 36061].map(Fmt.clock) == ["00:00", "00:59", "01:00", "59:59", "1:00:00", "10:01:01"], "clock text")
    check([0, 30, 60, 3600, 4800].map(Fmt.dur) == ["0m", "30s", "1m", "1h", "1h 20m"], "length text")
    do {
        let d = tmp(), id = "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"; try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        try! Data(#"{"version":3,"sessions":[{"id":"\#(id)","room":4,"start":700000000,"seconds":4500,"note":"hi 🍅","doodle":"AwI="}],"settings":{"name":"Ann","color":3,"focusMin":50,"shortMin":6,"longMin":25,"rounds":3,"goalMin":90,"sound":false,"autoBreak":true,"dance":false,"rooms":[{"id":0,"name":"Work","mascot":"egg","closed":true,"color":7},{"id":4,"name":"Guitar","mascot":"boba","closed":false,"color":12}]},"timer":{"phase":"focus","mode":"stopwatch","room":4,"target":3000,"accumulated":700,"round":1},"draftNote":"d","draftDoodle":"AQE=","shop":[{"id":"\#(id)","name":"Tea","price":2,"once":true}],"purchases":[{"id":"\#(id)","item":"\#(id)","name":"Tea","price":2,"date":700000000}]}"#.utf8).write(to: d.appendingPathComponent("log.json"))
        let a = Store(directory: d, now: { t }), s = a.settings
        check(a.loadNote == nil && a.saveError == nil, "a 4.0 log opens"); check(a.sessions.first?.note == "hi 🍅" && a.sessions.first?.doodle == "AwI=" && a.allTime == 4500, "its sessions")
        check(s.name == "Ann" && [s.color, s.focusMin, s.shortMin, s.longMin, s.rounds, s.goalMin] == [3, 50, 6, 25, 3, 90] && !s.sound && s.autoBreak && !s.dance, "its settings"); check(!s.dark && s.shades, "light mode, with sunglasses ready")
        check(s.rooms == [Room(id: 0, name: "Work", mascot: .egg, closed: true, color: 7), Room(id: 4, name: "Guitar", mascot: .boba, color: 12)], "its rooms")
        check(a.timer.mode == .stopwatch && a.timer.elapsed(t) == 700 && a.draftNote == "d" && a.draftDoodle == "AQE=", "its paused timer and draft")
        check(a.shop.first?.once == true && a.purchases.first?.price == 2 && a.shelf.isEmpty && a.coins == 1, "its shop, from before purchases said they were one-time")
    }
    // names the log depends on
    check(Set(["tomato", "strawberry", "orange", "banana", "blueberry", "watermelon", "grapes", "cherries", "pineapple", "avocado", "pill", "leaf", "mushroom", "cactus", "boba", "egg"]).isSubset(of: Kind.allCases.map(\.rawValue)), "saved character names still exist")
    check([Phase.idle, .focus, .breakReady, .rest].map(\.rawValue) == ["idle", "focus", "breakReady", "rest"] && [Mode.pomo, .stopwatch].map(\.rawValue) == ["pomo", "stopwatch"], "saved timer names")
    check(Room.colorOrder.sorted() == Array(0..<16), "every swatch is used once")
    // travelling: days are counted in the new time zone
    do {
        let home = NSTimeZone.default; defer { NSTimeZone.default = home }
        NSTimeZone.default = TimeZone(identifier: "America/New_York")!
        let late = Date(timeIntervalSince1970: 1_773_198_000), a = Store(directory: tmp(), now: { late + 7200 })   // 11 PM on 10 March there
        a.upsert(Session(room: 0, start: late, seconds: 600)); let was = Calendar(identifier: .gregorian).component(.day, from: late), total = a.total(on: late)
        NSTimeZone.default = TimeZone(identifier: "Asia/Tokyo")!; a.index()
        check(was == 10 && Calendar(identifier: .gregorian).component(.day, from: late) == 11, "the zone really changed"); check(total == 600 && a.total(on: late) == 600 && a.streak == 1, "time follows you to the new zone")
    }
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
