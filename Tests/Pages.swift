import SwiftUI
import ApplicationServices

/// Reads what the pages really say, the way VoiceOver does, and uses the menus, shortcuts and text fields.
extension UITests {
    struct Seen { let el: AXUIElement, role: String, label: String, value: String, help: String, on: Bool }
    static func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
    /// Digits from any script as 0-9, without the invisible marks that keep right-to-left text in order.
    static func plain(_ s: String) -> String {
        String(s.filter { !("\u{2066}"..."\u{2069}").contains($0) }.map { c in c.isASCII ? c : c.wholeNumberValue.flatMap { (0...9).contains($0) ? Character("\($0)") : nil } ?? c })
    }
    /// Everything under one part of the app ("AXWindows", "AXMenuBar" or "AXExtrasMenuBar"), in reading order.
    static func seen(_ part: String = "AXWindows") -> [Seen] {
        var out: [Seen] = []
        func walk(_ e: AXUIElement, _ depth: Int) {
            func text(_ k: String) -> String { plain(attr(e, k) as? String ?? "") }
            out.append(Seen(el: e, role: text("AXRole"), label: text("AXDescription").isEmpty ? text("AXTitle") : text("AXDescription"), value: text("AXValue"), help: text("AXHelp"), on: attr(e, "AXEnabled") as? Bool ?? false))
            if depth < 60 { for c in attr(e, "AXChildren") as? [AXUIElement] ?? [] { walk(c, depth + 1) } }
        }
        guard let top = attr(AXUIElementCreateApplication(getpid()), part) else { return [] }
        for x in top as? [AXUIElement] ?? [top as! AXUIElement] { walk(x, 0) }
        return out
    }
    static func texts() -> [String] { seen().filter { $0.role == "AXStaticText" }.map(\.value) }
    static func labels() -> [String] { seen().map(\.label) }

    /// Gives a slow Mac up to three seconds to get there.
    static func soon(_ ok: () -> Bool) async -> Bool { for _ in 0..<30 { if ok() { return true }; try? await Task.sleep(for: .seconds(0.1)) }; return ok() }
    static func expect(_ ok: @autoclosure () -> Bool, _ what: String, line: Int = #line) async { check(await soon(ok), "line \(line): \(what)") }
    /// Both sides are worked out again on every try, so midnight can pass in between.
    static func same<T: Equatable>(_ got: @autoclosure () -> T, _ want: @autoclosure () -> T, _ what: String, line: Int = #line) async {
        let ok = await soon { got() == want() }; check(ok, "line \(line): \(what): got \(got()), not \(want())")
    }
    static func rest() async { try? await Task.sleep(for: .seconds(0.25)) }
    static func use(_ part: String, _ what: String, _ line: Int, _ pick: (Seen) -> Bool) async {
        guard await soon({ seen(part).contains { pick($0) && $0.on } }), let x = seen(part).first(where: { pick($0) && $0.on }) else { check(false, "line \(line): no working '\(what)'"); return }
        check(AXUIElementPerformAction(x.el, "AXPress" as CFString) == .success, "line \(line): '\(what)' can be pressed"); await rest()
    }
    static func press(_ label: String, line: Int = #line) async { await use("AXWindows", label, line) { $0.role == "AXButton" && $0.label == label } }
    static func pick(_ item: String, line: Int = #line) async { await use("AXMenuBar", item, line) { $0.role == "AXMenuItem" && $0.label == item } }
    static func pickExtra(_ item: String, line: Int = #line) async { await use("AXExtrasMenuBar", item, line) { $0.role == "AXMenuItem" && $0.label == item } }

    // MARK: Stats, and the numbers in the lobby and the shop

    static func stats(_ con: Console, _ w: NSWindow) async {
        let s = con.store, cal = Calendar.current, rooms = ["Work", "Study", "Projects", "Life stuff", "Guitar", "Attic"]
        w.setContentSize(NSSize(width: 900, height: 860)); await rest()
        /// Noon some days ago. Noon exists every day, even when the clocks change.
        func noon(_ ago: Int) -> Date { cal.date(byAdding: .day, value: -ago, to: cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!)! }
        let began = noon(0)
        // Everything below is worked out from this list alone: days ago, room, seconds.
        var work: [(ago: Int, room: Int, secs: Int)] = []
        func log(_ ago: Int, _ room: Int, _ secs: Int, at: Date? = nil) { work.append((ago, room, secs)); s.upsert(Session(room: room, start: at ?? cal.date(byAdding: .day, value: -ago, to: began)!, seconds: secs)) }
        func done(_ days: ClosedRange<Int>, _ room: Int? = nil) -> Int {
            let later = cal.dateComponents([.day], from: began, to: noon(0)).day!   // 1 if midnight has passed since
            return work.filter { days.contains($0.ago + later) && (room == nil || $0.room == room) }.reduce(0) { $0 + $1.secs }
        }
        func long(_ secs: Int) -> String { let h = secs / 3600, m = secs % 3600 / 60; return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(m)m" }
        func date(_ ago: Int) -> String {
            let f = DateFormatter(), d = noon(ago); f.setLocalizedDateFormatFromTemplate(cal.component(.year, from: d) == cal.component(.year, from: Date()) ? "EEEMMMd" : "EEEMMMdyyyy"); return plain(f.string(from: d))
        }
        func after(_ t: String) -> String { let all = texts(); return all.firstIndex(of: t).flatMap { $0 + 1 < all.count ? all[$0 + 1] : nil } ?? "nothing" }
        /// The list beside the chart: names and times, in order.
        func list() -> [String] {
            let all = texts(); guard let a = all.firstIndex(of: "These 7 days"), let b = all.firstIndex(of: "Streak"), a < b else { return [] }
            return stride(from: a + 1, to: b - 1, by: 2).map { "\(all[$0]) \(all[$0 + 1])" }
        }
        /// Checks the whole page for the week that ended this many weeks ago.
        func page(_ back: Int, closed: Set<Int> = [], line: Int = #line) async {
            let at = "\(back) weeks back", first = back * 7, days = first...(first + 6)
            await same(texts().first { $0.contains(" – ") } ?? "", "\(date(first + 6)) – \(date(first))", "\(at): the dates", line: line)
            await same(texts().first { $0.hasSuffix(" total") } ?? "", "\(long(done(days))) total", "\(at): the week's total", line: line)
            for ago in days.reversed() {
                func want() -> String { "\(date(ago)), \(long(done(ago...ago)))" + (0..<rooms.count).filter { done(ago...ago, $0) > 0 }.enumerated().map { ($0 == 0 ? ". " : ", ") + "\(rooms[$1]) \(long(done(ago...ago, $1)))" }.joined() }
                await same(labels().first { $0.hasPrefix(date(ago) + ",") }?.trimmingCharacters(in: [" ", "."]) ?? "", want(), "\(at): the day \(ago) days ago", line: line)
            }
            // Most time first. Rooms with none come last, in any order, unless they're closed.
            func busy() -> [String] { (0..<rooms.count).filter { done(days, $0) > 0 }.sorted { done(days, $0) > done(days, $1) }.map { "\(rooms[$0]) \(long(done(days, $0)))" } }
            func idle() -> [String] { (0..<rooms.count).filter { done(days, $0) == 0 && !closed.contains($0) }.map { "\(rooms[$0]) 0m" }.sorted() }
            await same(Array(list().prefix(busy().count)), busy(), "\(at): the rooms, most time first", line: line)
            await same(list().dropFirst(busy().count).sorted(), idle(), "\(at): then the rooms with none", line: line)
            await same(after("All time"), long(work.reduce(0) { $0 + $1.secs }), "\(at): all time", line: line)
        }
        for r in 4...5 { check(s.addRoom(name: rooms[r], mascot: .boba) == r, "a room for \(rooms[r])") }

        // Nothing logged yet
        await expect(texts().contains("Hi Ann! Pick a room.") && labels().contains("Daily goal, 0 percent"), "an empty lobby says hello")
        await press("Stats"); await page(0); await same(after("Streak"), "0 days", "no streak yet")
        await press("Shop"); await expect(labels().contains("0 coins") && texts().contains("25 more minutes of work to your next coin"), "an empty purse")

        // Today only, with a few seconds left over that the page should drop
        log(0, 0, 3020); log(0, 1, 1500); await press("Stats"); await same(after("Streak"), "1 day", "a streak of one")
        // Then yesterday, a gap, and three weeks around it, each edge included
        log(1, 2, 4500); await same(after("Streak"), "2 days", "a streak of two")
        for (ago, room, secs) in [(3, 4, 2400), (3, 1, 5100), (3, 0, 600), (6, 2, 5400), (7, 5, 3600), (8, 1, 1200), (13, 5, 900), (13, 0, 2100), (14, 3, 7200)] { log(ago, room, secs) }
        log(5, 3, 2700, at: cal.date(bySettingHour: 23, minute: 30, second: 0, of: cal.date(byAdding: .day, value: -5, to: began)!)!)   // ends at 0:15 the next day
        for r in 4...5 { s.closeRoom(r) }; check(s.closedRooms.map(\.id) == [4, 5], "two closed rooms: one with time this week, one with none")
        await page(0, closed: [4, 5]); await same(after("Streak"), "2 days", "the gap ends the streak")
        await press("Previous week"); await page(1, closed: [4, 5]); await press("Previous week"); await page(2, closed: [4, 5])
        await press("Next week"); await page(1, closed: [4, 5]); await press("Next week"); await page(0, closed: [4, 5])

        // The lobby: today against the goal
        func goal(_ mins: Int) -> (String, String) { let t = done(0...0); return (t == 0 ? "Hi Ann! Pick a room." : "\(long(t)) today, goal is \(long(mins * 60))", "Daily goal, \(min(100, t * 100 / (mins * 60))) percent") }
        await press("Rooms")
        for mins in [120, 45] {   // on the way, and past it
            s.settings.goalMin = mins; await expect(texts().contains(goal(mins).0), "the lobby should say '\(goal(mins).0)'"); await expect(labels().contains(goal(mins).1), "the bar should say '\(goal(mins).1)'")
        }
        for r in 0..<4 { await expect(labels().contains { $0.hasPrefix("\(rooms[r]), " + (done(0...0, r) == 0 ? "Empty" : long(done(0...0, r)))) }, "\(rooms[r])'s card shows its own time today") }

        // Coins: one for every 1500 seconds, and the minutes left are rounded up
        let all = work.reduce(0) { $0 + $1.secs }, left = (1500 - all % 1500 + 59) / 60
        check(all / 1500 == 26 && left == 5, "the list should make 26 coins with 4 minutes 40 left")
        await press("Shop"); await expect(labels().contains("26 coins") && texts().contains("5 more minutes of work to your next coin"), "the purse")
        con.enter(0); await expect(labels().contains("Next coin in 5 minutes"), "the room counts down to the same coin")
    }

    // MARK: Menus and shortcuts

    static func menus(_ con: Console, _ w: NSWindow) async {
        let s = con.store, cal = Calendar.current
        w.setContentSize(NSSize(width: 900, height: 860)); await rest()
        func item(_ name: String) -> Seen? { seen("AXMenuBar").first { $0.role == "AXMenuItem" && $0.label == name } }
        func can(_ name: String) -> Bool { item(name)?.on == true }
        func cannot(_ name: String) -> Bool { item(name)?.on == false }
        /// The menus get the key press as the Mac would send it, from wherever that key is on this keyboard.
        func keys(_ k: String, shift: Bool = false) async {
            func event(_ code: CGKeyCode, _ f: CGEventFlags) -> NSEvent? { let c = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true); c?.flags = f; return c.flatMap { NSEvent(cgEvent: $0) } }
            guard let code = (0..<CGKeyCode(52)).first(where: { event($0, .maskCommand)?.characters == k }), let e = event(code, shift ? [.maskCommand, .maskShift] : .maskCommand) else { check(false, "no key for '\(k)'"); return }
            _ = NSApp.mainMenu?.performKeyEquivalent(with: e); await rest()
        }

        // The Timer menu, through a whole session and its break
        con.enter(1); await expect(can("Start or Pause") && cannot("Finish and Log") && cannot("Skip Break"), "idle: nothing to finish or skip")
        await pick("Start or Pause"); await expect(s.timer.phase == .focus && s.timer.running && s.timer.room == 1, "the menu starts the room you're in"); await expect(can("Finish and Log") && cannot("Skip Break"), "working: only finishing")
        await pick("Start or Pause"); await expect(s.timer.phase == .focus && !s.timer.running, "pauses"); await expect(can("Finish and Log") && cannot("Skip Break"), "paused: only finishing")
        await pick("Start or Pause"); await expect(s.timer.running, "resumes"); s.clockMoved(by: -700)   // stands in for waiting
        await pick("Finish and Log"); await expect(s.timer.phase == .idle && s.sessions.count == 1 && s.sessions[0].room == 1 && (700...730).contains(s.sessions[0].seconds), "finishes and logs")
        s.start(room: 1); s.clockMoved(by: -1500); s.tick(); await expect(s.timer.phase == .breakReady && cannot("Finish and Log") && can("Skip Break"), "break ready: only skipping")
        await pick("Start or Pause"); await expect(s.timer.phase == .rest && cannot("Finish and Log") && can("Skip Break"), "on a break: only skipping"); await pick("Skip Break"); await expect(s.timer.phase == .idle && s.sessions.count == 2, "skips the break")

        // Its rooms, first by name and then by number
        let names = ["Work", "Study", "Projects", "Life stuff"]; con.lobby()
        for r in [2, 0, 3, 1] { await pick("Go to \(names[r])"); await expect(con.screen == .room && con.room == r, "goes to \(names[r])") }
        con.lobby(); for r in [2, 0, 3, 1] { await keys("\(r + 1)"); await expect(con.screen == .room && con.room == r, "⌘\(r + 1) goes to \(names[r])") }
        s.closeRoom(1); await expect(item("Go to Study") == nil, "a closed room leaves the menu"); await keys("2"); await expect(con.room == 2, "and the rest move up")
        let extra = (0..<7).map { s.addRoom(name: "Extra \($0)", mascot: .egg) }; await expect(can("Go to Extra 5") && item("Go to Extra 6") == nil, "nine rooms at most"); await keys("9"); await expect(con.room == extra[5], "⌘9 is the ninth")
        for r in extra { s.closeRoom(r) }; s.reopenRoom(1); await expect(item("Go to Extra 0") == nil && can("Go to Study"), "back to four rooms")

        // The other menu items, and every shortcut
        for (name, key, shift, screen) in [("Shop", "b", false, Screen.shop), ("New Room", "n", true, .editRoom), ("Settings", ",", false, .settings), ("Log Past Work", "n", false, .form)] {
            con.lobby(); await pick(name); await expect(con.screen == screen, "the menu's \(name)"); con.lobby(); await keys(key, shift: shift); await expect(con.screen == screen, "the shortcut for \(name)")
        }
        con.lobby(); await pick("Stats"); await expect(con.showStats, "the menu's Stats"); await pick("Stats"); await expect(!con.showStats, "and closes them"); await keys("t"); await expect(con.showStats, "the shortcut for Stats"); await pick("Settings"); await expect(!con.showStats && con.screen == .settings, "Settings closes stats")
        con.enter(2); let had = s.sessions.count; await keys("\r"); await expect(s.timer.phase == .idle && s.sessions.count == had, "⌘Return waits for something to finish")
        await keys("p"); await expect(s.timer.running && s.timer.room == 2, "⌘P starts"); await keys("p"); await expect(s.timer.phase == .focus && !s.timer.running, "⌘P pauses"); await keys("p"); s.clockMoved(by: -700); await keys("\r"); await expect(s.timer.phase == .idle && s.sessions.count == had + 1 && s.sessions.last?.room == 2, "⌘Return finishes")

        // The menu bar
        for x in s.sessions { s.delete(x.id) }; s.forgetDeleted()
        func bar() -> [String] { seen("AXExtrasMenuBar").filter { $0.role == "AXMenuItem" && !$0.label.isEmpty }.map(\.label) }
        func title() -> String { seen("AXExtrasMenuBar").first { $0.role == "AXMenuBarItem" }?.label ?? "" }
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!; func today(_ t: String) -> String { cal.isDateInToday(noon) ? t : "0m" }
        con.enter(3); await same(title(), "🍅", "just a tomato when idle"); await same(bar(), ["0m today, 0 coins", "Start in Life stuff", "Open PomoChat", "Quit"], "the menu bar when idle")
        s.upsert(Session(room: 0, start: noon, seconds: 1500)); await same(bar().first ?? "", "\(today("25m")) today, 1 coin", "one coin")
        s.upsert(Session(room: 1, start: noon, seconds: 2400)); await same(bar().first ?? "", "\(today("1h 5m")) today, 2 coins", "two coins")
        await pickExtra("Start in Life stuff"); await expect(s.timer.phase == .focus && s.timer.running && s.timer.room == 3, "the menu bar starts the room you're in"); await same(Array(bar().dropFirst()), ["Pause", "Finish and Log", "Open PomoChat", "Quit"], "the menu bar while working")
        s.clockMoved(by: -600); await pickExtra("Pause"); await expect(s.timer.phase == .focus && !s.timer.running, "and pauses it"); let left = Int((1500 - s.timer.accumulated).rounded(.up)); check((870...900).contains(left), "about fifteen minutes left, got \(left)s")
        await same(title(), "🍅 " + String(format: "%02d:%02d", left / 60, left % 60) + " paused", "the time left, beside the tomato")
        await pickExtra("Resume"); await expect(s.timer.running, "resumes"); await pickExtra("Finish and Log"); await expect(s.timer.phase == .idle && s.sessions.count == 3 && s.sessions.contains { $0.room == 3 && (600...660).contains($0.seconds) }, "finishes and logs")
        s.start(room: 3); s.clockMoved(by: -1500); s.tick(); await same(Array(bar().dropFirst()), ["Start Break", "Open PomoChat", "Quit"], "the menu bar when a break is due"); await pickExtra("Start Break"); await expect(s.timer.phase == .rest, "starts the break"); await same(Array(bar().dropFirst()), ["Pause", "Open PomoChat", "Quit"], "a break can't be logged"); s.skipBreak()

        // The menu bar brings the window back
        func open() -> Bool { NSApp.windows.contains { $0.styleMask.contains(.titled) && $0.isVisible } }
        w.close(); await expect(!open(), "the window closes"); await pickExtra("Open PomoChat"); await expect(open(), "and the menu bar brings it back")
    }

    // MARK: The running timer, right-clicking and typing

    static func typing(_ con: Console, _ w: NSWindow) async {
        let s = con.store, cal = Calendar.current, noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        w.setContentSize(NSSize(width: 900, height: 860)); await rest()
        // The timer beside the coins leads back to its room
        s.start(room: 1); s.pause()
        for (from, go) in [("the rooms", con.lobby), ("another room", { con.enter(2) }), ("the shop", con.openShop), ("settings", { con.screen = .settings }), ("stats over its own room", { con.enter(1); con.toggleStats() })] as [(String, () -> Void)] {
            go(); await use("AXWindows", "the running timer", #line) { $0.role == "AXButton" && $0.help == "Go to Study" }; await expect(con.screen == .room && con.room == 1 && !con.showStats, "from \(from) to the timer's room")
        }
        s.moveTimer(to: 3); await use("AXWindows", "the running timer", #line) { $0.role == "AXButton" && $0.help == "Go to Life stuff" }; await expect(con.room == 3, "and it follows the timer"); s.discard(); await expect(!seen().contains { $0.help.hasPrefix("Go to") }, "nothing to go to when idle")

        // Sound, only from on to off so nothing plays
        con.screen = .settings; s.settings.sound = true; await press("✓ Sound"); await expect(!s.settings.sound && labels().contains("Sound off"), "sound off")

        // Right-clicking an entry
        let past = cal.date(byAdding: .day, value: -2, to: noon)!
        for (i, note) in ["first", "second", "third"].enumerated() { s.upsert(Session(room: 0, start: past + Double(i) * 3600, seconds: 600, note: note)) }
        func rightClick(_ note: String, _ choice: String, line: Int = #line) async {
            func row() -> Seen? { seen().first { $0.help == "Edit this session" && $0.label.contains(note) } }
            guard await soon({ row() != nil }), let e = row()?.el, let p = attr(e, "AXPosition"), let z = attr(e, "AXSize") else { check(false, "line \(line): no entry '\(note)'"); return }
            var at = CGPoint.zero, size = CGSize.zero; AXValueGetValue(p as! AXValue, .cgPoint, &at); AXValueGetValue(z as! AXValue, .cgSize, &size)
            let spot = w.convertPoint(fromScreen: NSPoint(x: at.x + size.width / 2, y: NSScreen.screens[0].frame.height - at.y - size.height / 2))
            let click = NSEvent.mouseEvent(with: .rightMouseDown, location: spot, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            guard let m = w.contentView?.menu(for: click), let i = m.items.firstIndex(where: { $0.title == choice }) else { check(false, "line \(line): right-clicking '\(note)' doesn't offer \(choice)"); return }
            m.performActionForItem(at: i); await rest()
        }
        con.enter(0); await rest(); await rightClick("second", "Delete"); await expect(s.sessions.map(\.note) == ["first", "third"] && con.screen == .room, "deletes the entry you clicked, and only that")
        await press("Undo"); await expect(s.sessions.map(\.note) == ["first", "second", "third"], "which can be undone"); await rightClick("third", "Edit"); await expect(con.screen == .form && con.form.editing?.note == "third", "Edit opens the entry you clicked"); con.back()

        // Typing, and Return
        func field(_ label: String) -> Seen? { seen().first { $0.role == "AXTextField" && $0.label == label } }
        func type(_ text: String, _ label: String, line: Int = #line) async {
            guard await soon({ field(label) != nil }), let f = field(label) else { check(false, "line \(line): no field '\(label)'"); return }
            await rest(); AXUIElementSetAttributeValue(f.el, "AXFocused" as CFString, kCFBooleanTrue); await rest()
            guard let e = w.firstResponder as? NSTextView else { check(false, "line \(line): can't type in '\(label)'"); return }
            e.selectAll(nil); e.insertText(text, replacementRange: e.selectedRange()); await same(field(label)?.value ?? "", text, "'\(label)' takes what's typed", line: line)
        }
        /// Return, in whichever field was typed in last.
        func enter(line: Int = #line) async {
            guard let e = w.firstResponder as? NSTextView else { check(false, "line \(line): nothing to press Return in"); return }
            e.doCommand(by: #selector(NSResponder.insertNewline(_:))); await rest()
        }
        func ready(_ label: String) -> Bool { seen().contains { $0.role == "AXButton" && $0.label == label && $0.on } }

        con.openShop(); con.editItem(nil); await type("Tea", "Item name"); await expect(ready("Put in shop"), "a name is enough, at the usual price")
        for bad in ["0", "abc", "-5", "1.5", ""] {
            await type(bad, "Price in coins"); await expect(texts().contains("Type a number from 1 to 9999") && !ready("Put in shop"), "'\(bad)' isn't a price")
            await enter(); await expect(s.shop.isEmpty && con.screen == .editItem, "and Return doesn't take '\(bad)'")
        }
        await type("12", "Price in coins"); await expect(texts().contains("5h of work") && ready("Put in shop"), "12 coins is 5 hours"); await enter(); await expect(s.shop.map(\.name) == ["Tea"] && s.shop.map(\.price) == [12] && con.screen == .shop, "Return in the price puts it in the shop")
        con.editItem(s.shop.first); await type("9999", "Price in coins"); await type("Trip", "Item name"); await enter(); await expect(s.shop.map(\.name) == ["Trip"] && s.shop.map(\.price) == [9999] && con.screen == .shop, "Return in the name saves both")

        let count = s.openRooms.count; con.lobby(); con.newRoom(); await type("  ", "Room name"); await enter(); await expect(s.openRooms.count == count && con.screen == .editRoom, "Return doesn't make a room without a name")
        await type("Guitar", "Room name"); await enter(); await expect(s.openRooms.count == count + 1 && s.openRooms.last?.name == "Guitar" && con.screen == .room, "Return makes the room")
        con.editRoom(con.room); await type("Bass", "Room name"); await enter(); await expect(s.openRooms.count == count + 1 && s.openRooms.last?.name == "Bass" && con.screen == .lobby, "Return keeps its new name")

        for x in s.sessions { s.delete(x.id) }; s.forgetDeleted(); con.openForm(); con.form.day = past; con.form.room = 2
        await type("nope", "Started"); await enter(); await expect(s.sessions.isEmpty && con.screen == .form && !ready("Add to log"), "Return doesn't send a bad time")
        await type("9:00", "Started"); await type("45m", "Worked"); await type("essay", "Note"); await enter()
        await expect(s.sessions.count == 1 && s.sessions[0].start == cal.date(bySettingHour: 9, minute: 0, second: 0, of: past) && s.sessions[0].seconds == 2700 && s.sessions[0].note == "essay" && s.sessions[0].room == 2, "Return in the note sends what was typed")
        await type("1h", "Worked"); await enter(); await expect(s.sessions.count == 2 && s.sessions.last?.seconds == 3600, "Return in the length"); await type("15:00", "Started"); await enter(); await expect(s.sessions.count == 3 && s.sessions.last?.start == cal.date(bySettingHour: 15, minute: 0, second: 0, of: past), "Return in the time")
        if let x = s.sessions.first { con.openForm(editing: x) }; await type("report", "Note"); await enter(); await expect(s.sessions.map(\.note) == ["report", "", ""] && con.screen == .room, "Return keeps an edit")

        // One of each: a coin, an item's price and a minute to go
        for x in s.shop { s.removeItem(x.id) }; for x in s.sessions { s.delete(x.id) }; s.forgetDeleted()
        s.upsert(Session(room: 0, start: noon, seconds: 2940)); con.openShop(); await expect(labels().contains("1 coin") && labels().contains("1 coin, open shop") && texts().contains("1 more minute of work to your next coin"), "one coin and one minute, without an s")
        s.saveItem(ShopItem(name: "Gum", price: 1)); s.saveItem(ShopItem(name: "Tea", price: 2)); await expect(labels().filter { $0 == "1 coin" }.count == 2 && labels().contains("1 more coin for Tea"), "nor on the shelf")
    }

    // MARK: A log that can't be read

    static func damaged(_ con: Console, _ folder: String) async {
        func warning() -> String? { texts().first { $0.hasPrefix("Couldn't read your log.") } }
        /// The set-aside log, if it's exactly what samples.py wrote.
        func kept() -> String? { (try? FileManager.default.contentsOfDirectory(atPath: folder))?.first { $0.hasPrefix("log-unreadable-") && FileManager.default.contents(atPath: "\(folder)/\($0)") == Data("not a log".utf8) } }
        await expect(kept() != nil, "a log that can't be read is set aside, unchanged"); await same(warning(), "Couldn't read your log. It's safe as \(kept() ?? "?")", "and the window says where")
        await press("OK"); await expect(warning() == nil && con.store.loadNote == nil, "OK puts the message away"); con.store.save(); check(kept() != nil, "and the old log is still there after saving")
    }
}
