import SwiftUI
/// Forms, navigation, chat, drawing and art: everything between the timer's rules and the screens. Opens no windows.
@MainActor func run() {
    setvbuf(stdout, nil, _IOLBF, 0); _ = NSApplication.shared
    var fails = 0, n = 0
    func check(_ c: Bool, _ m: String, line: Int = #line) { n += 1; if !c { fails += 1; print("FAIL line \(line): \(m)") } }
    let cal = Calendar.current, western = Calendar(identifier: .gregorian)   // the Mac's own calendar may count years and days differently
    // The timer's clock starts at noon tomorrow and only moves when told to, so the hour these run at makes no difference.
    let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: Date())!)!; var t = noon
    func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("pomoapp-\(UUID())") }
    func open(_ d: URL? = nil) -> Console { let s = Store(directory: d ?? folder(), now: { t }); s.settings.sound = false; return Console(store: s) }
    func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }   // lets queued work run
    func said(_ c: Console, _ t: String) -> Int { c.notices.filter { $0.text.contains(t) }.count }
    func day(_ back: Int) -> Date { western.date(from: DateComponents(year: 2025, month: 6, day: 20 - back, hour: 12))! }   // long past, and away from clock changes

    // MARK: Logging past work
    do {
        let c = open(), s = c.store; c.enter(1); c.openForm()
        check(c.screen == .form && c.form.room == 1 && c.form.editing == nil && c.form.dur == "25m", "the form opens for the room you're in")
        check(c.form.problem(now: Date()) == nil && c.form.startDate! + 1500 <= Date(), "and is ready to send, ending in the past")
        for (start, dur, says) in [("", "45m", "time"), ("25:00", "45m", "time"), ("9:00", "", "length"), ("9:00", "soon", "length"), ("9:00", "0", "length")] {
            c.form.day = day(1); c.form.start = start; c.form.dur = dur
            check(c.form.problem(now: Date())?.contains(says) == true, "'\(start)' '\(dur)' asks for a \(says)"); c.sendForm()
        }
        c.form.day = Date(); c.form.start = Fmt.time(Date()); c.form.dur = "24h"; check(c.form.problem(now: Date())?.contains("future") == true, "no work from the future"); c.sendForm()
        check(s.sessions.isEmpty && c.screen == .form, "a form with a problem logs nothing")
        c.form.day = day(2); c.form.start = "9:00"; c.form.dur = "45m"; c.form.note = "  essay \n"; c.form.room = 2; c.sendForm()
        let want = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day(2))!
        check(s.sessions.count == 1 && s.sessions[0].start == want && s.sessions[0].seconds == 2700 && s.sessions[0].room == 2 && s.sessions[0].note == "essay", "logs what was typed")
        check(c.screen == .form && c.room == 2 && c.form.note.isEmpty && Fmt.parseTime(c.form.start) == 585 && cal.isDate(c.form.day, inSameDayAs: day(2)), "then waits for the next one, from where that ended")
        c.form.start = "23:30"; c.form.dur = "1h"; c.sendForm()
        check(s.sessions.count == 2 && Fmt.parseTime(c.form.start) == 30 && cal.isDate(c.form.day, inSameDayAs: day(1)), "past midnight the form moves to the next day")
    }
    // MARK: Editing
    do {
        let c = open(), s = c.store, odd = day(3) + 17.25; s.upsert(Session(room: 0, start: odd, seconds: 1514, note: "a", doodle: "AwI="))
        c.openForm(editing: s.sessions[0]); c.form.note = "b"; c.sendForm()
        check(s.sessions.count == 1 && s.sessions[0].start == odd && s.sessions[0].seconds == 1514 && s.sessions[0].note == "b" && s.sessions[0].doodle == "AwI=", "editing the note leaves the time exact")
        check(c.screen == .room && c.room == 0, "and goes back to the room")
        c.openForm(editing: s.sessions[0]); c.form.dur = "1h"; c.form.room = 3; c.sendForm(); check(s.sessions.count == 1 && s.sessions[0].seconds == 3600 && s.sessions[0].start == odd && s.sessions[0].room == 3 && c.room == 3, "a new length and room")
        c.openForm(editing: s.sessions[0]); c.form.day = day(5); c.sendForm(); check(cal.isDate(s.sessions[0].start, inSameDayAs: day(5)) && s.sessions[0].seconds == 3600, "a new day")
        let id = s.sessions[0].id; c.openForm(editing: s.sessions[0]); c.erase(id); check(s.sessions.isEmpty && c.screen == .room && s.lastDeleted?.id == id, "deleting from the form closes it and can be undone")
        s.undoDelete(); check(s.sessions.map(\.id) == [id], "undone")
        c.lobby(); c.erase(id); check(c.screen == .lobby, "deleting from elsewhere stays put")
    }
    // MARK: Getting around
    do {
        let c = open(), s = c.store
        for (from, home) in [(Screen.lobby, Screen.lobby), (.room, .room), (.settings, .lobby), (.shop, .lobby)] { c.screen = from; c.openForm(); c.openForm(); c.back(); check(c.screen == home, "back from a form opened in \(from) goes to \(home), not \(c.screen)") }
        c.openShop(); c.editItem(nil); c.back(); check(c.screen == .shop, "back from an item goes to the shop"); c.back(); check(c.screen == .lobby, "then to the rooms")
        c.screen = .settings; c.back(); check(c.screen == .lobby, "back from settings")
        c.toggleStats(); check(c.showStats, "stats open"); c.moveWeek(1); check(c.weekOffset == 0, "no weeks from the future"); c.moveWeek(-1); c.moveWeek(-1); c.moveWeek(1); check(c.weekOffset == -1, "a week back")
        c.toggleStats(); c.toggleStats(); check(c.showStats && c.weekOffset == 0, "stats reopen on this week")
        for (what, go) in [("a room", { c.enter(1) }), ("the rooms", c.lobby), ("the form", { c.openForm() }), ("the shop", c.openShop), ("a new room", c.newRoom), ("a room's form", { c.editRoom(1) }), ("an item's form", { c.editItem(nil) })] as [(String, () -> Void)] { c.showStats = true; go(); check(!c.showStats, "\(what) closes stats") }
        c.enter(2); c.enter(1); c.enter(2); check(c.screen == .room && c.room == 2 && c.notices.filter { $0.room == 2 && $0.text.hasPrefix("Now entering") }.count == 1, "one hello for each room")
        check(c.themeColor == s.room(2).color, "a room wears its color"); c.openForm(); c.form.room = 3; check(c.themeColor == s.room(3).color, "the form wears the color of its room"); c.lobby(); check(c.themeColor == s.settings.color, "the rest wears yours")
        for i in 0..<100 { c.say("\(i)", room: nil) }; check(c.notices.count == 60 && c.notices.last?.text == "99", "old chatter is dropped")
    }
    // MARK: Rooms
    do {
        let c = open(), s = c.store, used = Set(s.openRooms.map(\.mascot)), colors = Set(s.openRooms.map(\.color))
        c.newRoom(); check(c.screen == .editRoom && c.draftRoom.id < 0 && !used.contains(c.draftRoom.mascot) && !colors.contains(c.draftRoom.color), "a new room gets a free character and color")
        c.draftRoom.name = "   "; c.saveRoom(); check(s.openRooms.count == 4 && c.screen == .editRoom, "a room needs a name")
        c.draftRoom.name = " Guitar "; let look = c.draftRoom; c.saveRoom(); let id = c.room
        check(s.openRooms.count == 5 && s.room(id).name == "Guitar" && s.room(id).mascot == look.mascot && s.room(id).color == look.color && c.screen == .room, "made as drawn, and you're in it")
        c.editRoom(id); c.draftRoom.name = "Bass"; c.draftRoom.color = 3; c.back(); check(s.room(id).name == "Guitar", "Back keeps the old room")
        c.editRoom(id); c.draftRoom.name = "Bass"; c.draftRoom.color = 3; c.saveRoom(); check(s.openRooms.count == 5 && s.room(id).name == "Bass" && s.room(id).color == 3 && c.screen == .lobby, "changes are kept")
        s.upsert(Session(room: id, start: day(1), seconds: 600)); c.enter(id); c.editRoom(id); c.closeRoom()
        check(s.room(id).closed && c.room == s.openRooms[0].id && c.screen == .lobby && s.allTime == 600, "closing the room you're in moves you out and keeps its time")
        for r in s.openRooms.dropFirst() { c.editRoom(r.id); c.closeRoom() }; let last = s.openRooms[0].id; c.editRoom(last); c.closeRoom(); check(s.openRooms.map(\.id) == [last] && c.room == last, "the last room stays")
        s.updateRoom(Room(id: last, name: "  ")); check(c.roomName(last) == "Room \(last + 1)", "a nameless room still has a label")
    }
    // MARK: The timer button, and what everyone says about it
    do {
        let c = open(), s = c.store; c.enter(1); check(c.stageMode == .idle && c.hero == s.room(1).mascot, "waiting")
        c.timerButton(); check(s.timer.phase == .focus && s.timer.room == 1 && c.stageMode == .dance && c.notices.last?.who == s.room(1).mascot, "starts here, and they dance")
        c.enter(2); check(c.hero == s.room(1).mascot, "the working room keeps the stage")
        c.timerButton(); check(!s.timer.running && c.stageMode == .idle, "pauses"); c.timerButton(); check(s.timer.running, "resumes")
        s.draftDoodle = "AwI="; c.pad.load("AwI="); t += 1500; s.tick(); settle()
        check(s.sessions.count == 1 && s.sessions[0].doodle == "AwI=" && !c.pad.grid.contains { $0 != 0 }, "the doodle is logged and the pad is clean")
        check(c.party != nil && said(c, "Stretch your legs") == 1 && said(c, "You earned a coin! That's 1.") == 1 && c.scrollTo == s.sessions[0].id.uuidString, "a party, a coin and the new entry in view")
        c.timerButton(); check(s.timer.phase == .rest && c.stageMode == .nap && said(c, "Nap time") == 1, "break"); t += 300; s.tick(); check(s.timer.phase == .idle && said(c, "Break's over") == 1, "break over")
        s.start(room: 0); t += 30; s.finish(); check(said(c, "Under a minute") == 1 && s.sessions.count == 1, "too short"); s.start(room: 0); t += 200; s.discard(); check(said(c, "Tossed") == 1, "tossed")
        s.settings.goalMin = 30; s.setMode(.stopwatch); s.start(room: 0); t += 7200; s.finish(); settle(); check(said(c, "Daily goal reached") == 1 && said(c, "coins! That's") == 1, "the goal, and several coins at once")
        s.settings.rounds = 1; s.setMode(.pomo); s.start(room: 0); t += 1500; s.tick(); check(said(c, "full set") == 1, "long break")
        t = noon
    }
    // MARK: Opening the app again
    do {
        let d = folder(), a = open(d); a.enter(2); a.timerButton(); a.store.draftDoodle = "AwI="; a.store.flush()
        let b = open(d); check(b.screen == .room && b.room == 2 && b.store.timer.running, "opens in the room with the timer"); check(Doodle.encode(b.pad.grid).map(Doodle.decode) == Doodle.decode("AwI="), "with the unsent doodle")
        b.store.discard(); let x = open(d); check(x.screen == .lobby, "otherwise in the rooms")
        x.store.upsert(Session(room: 0, start: day(1), seconds: 600)); x.store.closeRoom(0); x.store.flush(); check(open(d).room == 1, "never in a closed room")
    }
    // MARK: The chat log
    do {
        let c = open(), s = c.store, late = cal.startOfDay(for: day(3)) + 85_800   // 23:50
        s.upsert(Session(room: 0, start: late, seconds: 3000)); s.upsert(Session(room: 0, start: day(2), seconds: 600)); s.upsert(Session(room: 0, start: day(2) + 3600, seconds: 600)); s.upsert(Session(room: 1, start: day(2), seconds: 600))
        c.notices = []; c.say("here", room: 0); c.say("there", room: 1); c.say("everywhere", room: nil)
        var days: [Date] = [], today: [Date] = [], seen: [Session] = [], texts: [String] = []; for e in c.entries(room: 0) { switch e { case .day(let d): days.append(d); case .msg(let m): seen.append(m); case .notice(let x): texts.append(x.text); today.append(cal.startOfDay(for: x.date)) } }
        check(seen.map(\.start) == [late, day(2), day(2) + 3600], "this room's work, in order"); check(texts == ["here", "everywhere"], "and its chatter")
        check(days == [3, 2].map { cal.startOfDay(for: day($0)) } + Set(today).sorted(), "one heading a day, and late work under the day it began")
        check(Set(c.entries(room: 0).map(\.id)).count == c.entries(room: 0).count, "no two rows share an id")
    }
    // MARK: Travelling with the app open
    do {
        let home = NSTimeZone.default; defer { NSTimeZone.default = home }
        NSTimeZone.default = TimeZone(identifier: "America/New_York")!
        let c = open(), s = c.store, late = Date(timeIntervalSince1970: 1_749_610_800)   // 11 PM on 10 June there
        s.upsert(Session(room: 0, start: late, seconds: 600)); NSTimeZone.default = TimeZone(identifier: "Asia/Tokyo")!
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil); settle()
        check(Calendar(identifier: .gregorian).component(.day, from: late) == 11 && s.total(on: late) == 600, "totals move to the new time zone's days")
    }
    // MARK: Shop
    do {
        let c = open(), s = c.store; c.openShop(); c.editItem(nil); c.draftItem.name = " "; c.saveItem(); check(s.shop.isEmpty && c.screen == .editItem, "an item needs a name")
        c.draftItem.name = " Tea "; c.draftItem.price = 1; c.saveItem(); check(s.shop.map(\.name) == ["Tea"] && c.screen == .shop, "added")
        c.editItem(s.shop[0]); c.draftItem.price = 2; c.saveItem(); check(s.shop.count == 1 && s.shop[0].price == 2, "edited, not copied")
        c.buy(s.shop[0]); check(s.purchases.isEmpty && c.party == nil, "can't afford it yet"); s.upsert(Session(room: 0, start: day(1), seconds: 3000)); c.buy(s.shop[0]); check(s.purchases.count == 1 && s.coins == 0 && c.party != nil && said(c, "bought Tea") == 1, "bought, with a party")
    }
    // MARK: Doodles. They're saved in the log, so the format can't change.
    do {
        let size = Doodle.w * Doodle.h; var x: UInt64 = 88172645463325252; func r(_ n: Int) -> Int { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Int(x % UInt64(n)) }
        check(size == 208 * 56 && Doodle.colors.count == 8, "size and pens"); check(Doodle.encode(Array(repeating: 0, count: size)) == nil, "blank is nothing")
        var bad = 0; for _ in 0..<50 { var g: [UInt8] = []; while g.count < size { g += Array(repeating: UInt8(r(8)), count: min(size - g.count, r(3) == 0 ? r(900) + 1 : r(4) + 1)) }; if g.contains(where: { $0 != 0 }), Doodle.decode(Doodle.encode(g)) != g { bad += 1 } }; check(bad == 0, "\(bad) doodles changed when saved")
        let g = Doodle.decode(Data([3, 2, 2, 0, 1, 7]).base64EncodedString()); check(Array(g.prefix(7)) == [2, 2, 2, 0, 0, 7, 0] && g.count == size, "old doodles still read the same")
        for s in ["", "%%%", "AQ==", "AAAA", Data([255, 200]).base64EncodedString(), Data(Array(repeating: 255, count: 600)).base64EncodedString()] { let g = Doodle.decode(s); check(g.count == size && Doodle.image(g) != nil, "damaged doodle '\(s.prefix(8))' is harmless") }
        check(Doodle.image(g, trim: true)?.height == 1 && Doodle.image(Doodle.decode(nil), trim: true) == nil, "trimmed to what's drawn")
    }
    do {
        let p = Pad(); func ink() -> Int { p.grid.filter { $0 != 0 }.count }; func at(_ x: Int, _ y: Int) -> UInt8 { p.grid[y * Doodle.w + x] }
        p.drag(to: CGPoint(x: 10, y: 10)); p.drag(to: CGPoint(x: 110, y: 10)); check(ink() == 51 && (5...55).allSatisfy { at($0, 5) == 1 }, "a fast stroke has no gaps, got \(ink())")
        p.lift(); p.drag(to: CGPoint(x: 10, y: 80)); check(ink() == 52, "lifting the pen starts a new stroke"); p.lift()
        p.tool = .eraser; p.drag(to: CGPoint(x: 10, y: 80)); check(at(5, 40) == 0 && ink() == 51, "eraser"); p.lift()
        p.clear(); p.tool = .pen; p.fat = true; p.drag(to: CGPoint(x: 100, y: 50)); check(ink() == 9, "thick line"); p.lift()
        p.clear(); p.fat = false; p.tool = .rainbow; p.drag(to: CGPoint(x: 0, y: 50)); p.drag(to: CGPoint(x: 400, y: 50)); check(Set(p.grid).subtracting([0]) == Set(2...7), "rainbow uses the six colors"); p.lift()
        p.clear(); p.drag(to: CGPoint(x: -500, y: -500)); p.drag(to: CGPoint(x: 9999, y: 9999)); check(p.grid.count == Doodle.w * Doodle.h, "drawing off the edge is safe")
    }
    // MARK: Undo runs out
    do {
        let c = open(), s = c.store; func pause(_ x: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: x)) }
        for i in 1...2 { s.upsert(Session(room: 0, start: day(i), seconds: 600)) }
        let ids = s.sessions.map(\.id); c.erase(ids[0]); pause(5); c.erase(ids[1]); pause(5)   // the first one's 8 seconds are up, the second one's aren't
        check(s.lastDeleted?.id == ids[1], "each delete gets its own time to undo"); pause(6); check(s.lastDeleted == nil && s.sessions.isEmpty, "then the offer goes away")
    }
    // MARK: Art and colors
    check(Pal.swatches == [0x61829A, 0xBA4900, 0xFB0018, 0xFB8AFB, 0xFB9200, 0xF3E300, 0xAAFB00, 0x00FB00, 0x00A238, 0x49DB8A, 0x30BAF3, 0x0059F3, 0x000092, 0x8A00D3, 0xD300EB, 0xFB0092], "room colors are saved by number, so they keep their order")
    check(Pal.swatchNames.count == 16, "every color has a name")
    for k in Kind.allCases {
        guard let a = Sprites.art[k] else { check(false, "\(k) has no picture"); continue }
        check(a.rows.count == 16 && a.rows.allSatisfy { $0.count == 16 && $0.allSatisfy { $0 == "." || Sprites.colors[$0] != nil } }, "\(k) is 16 by 16 in known colors")
        check(Art.image(k, .awake).width == 18 && Art.body(k).left < Art.body(k).right, "\(k) can be drawn")
    }
    print("App \(Locale.current.identifier) \(TimeZone.current.identifier): \(n - fails)/\(n) passed"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
