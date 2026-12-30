import SwiftUI
import ApplicationServices

/// Presses the real buttons, the way VoiceOver does, and checks what each one did.
extension UITests {
    static func clicks(_ con: Console, _ w: NSWindow) async {
        let s = con.store
        /// Gives a slow Mac up to three seconds to get there.
        func soon(_ ok: () -> Bool) async -> Bool { for _ in 0..<30 { if ok() { return true }; try? await Task.sleep(for: .seconds(0.1)) }; return ok() }
        func check(_ ok: @autoclosure () -> Bool, _ what: String) async { UITests.check(await soon(ok), what) }
        func rest() async { try? await Task.sleep(for: .seconds(0.25)) }
        func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
        func find(_ label: String, _ e: AXUIElement, _ depth: Int = 0) -> AXUIElement? {
            if get(e, "AXRole") as? String == "AXButton", get(e, "AXDescription") as? String == label || get(e, "AXTitle") as? String == label { return e }
            guard depth < 60 else { return nil }
            for c in get(e, "AXChildren") as? [AXUIElement] ?? [] { if let f = find(label, c, depth + 1) { return f } }
            return nil
        }
        func button(_ label: String) -> AXUIElement? { for x in get(AXUIElementCreateApplication(getpid()), "AXWindows") as? [AXUIElement] ?? [] { if let f = find(label, x) { return f } }; return nil }
        func enabled(_ label: String) -> Bool { button(label).flatMap { get($0, "AXEnabled") as? Bool } ?? false }
        func press(_ label: String, line: Int = #line) async {
            guard await soon({ enabled(label) }), let b = button(label) else { UITests.check(false, "line \(line): no working button '\(label)' on \(con.screen)"); return }
            UITests.check(AXUIElementPerformAction(b, "AXPress" as CFString) == .success, "line \(line): '\(label)' can be pressed"); await rest()
        }
        w.setContentSize(NSSize(width: 900, height: 860)); await rest()

        // Settings: every stepper changes its own number, by its own step, and stops at its limit.
        await press("Settings"); await check(con.screen == .settings, "Settings opens")
        await check(!enabled("✓ Sunglasses"), "no sunglasses in light mode"); await press("Dark mode off"); await check(s.settings.dark, "dark mode on")
        await press("✓ Sunglasses"); await check(!s.settings.shades, "sunglasses off"); await press("Sunglasses off"); await check(s.settings.shades, "and on")
        await press("✓ Dark mode"); await check(!s.settings.dark && s.settings.shades && !enabled("✓ Sunglasses"), "light again, and the sunglasses wait")
        await press("✓ Dancing"); await check(!s.settings.dance, "dancing off"); await press("Dancing off"); await check(s.settings.dance, "and on")
        await press("Navy"); await check(s.settings.color == 12, "app color"); await press("Sky")
        await press("Timer")
        let nums: [(String, WritableKeyPath<Settings, Int>, Int, Int, Int)] = [("Focus", \.focusMin, 5, 5, 180), ("Short break", \.shortMin, 1, 1, 60), ("Long break", \.longMin, 5, 5, 90), ("Rounds before long break", \.rounds, 1, 1, 10), ("Daily goal", \.goalMin, 15, 15, 960)]
        for (name, key, step, low, high) in nums {
            let all = nums.map { s.settings[keyPath: $0.1] }, was = s.settings[keyPath: key]
            await press("More \(name)"); await check(s.settings[keyPath: key] == was + step, "More \(name)"); await press("Less \(name)"); await check(nums.map { s.settings[keyPath: $0.1] } == all, "Less \(name) undoes it, and nothing else moved")
            s.settings[keyPath: key] = low; await rest(); await check(!enabled("Less \(name)") && enabled("More \(name)"), "\(name) stops at \(low)")
            s.settings[keyPath: key] = high; await rest(); await check(enabled("Less \(name)") && !enabled("More \(name)"), "\(name) stops at \(high)"); s.settings[keyPath: key] = was; await rest()
        }
        await press("Auto-start breaks"); await check(s.settings.autoBreak, "auto-start"); await press("✓ Auto-start breaks"); await check(!s.settings.autoBreak, "and off")
        await press("Done"); await check(con.screen == .lobby, "Done")

        // Rooms
        await press("New room"); await check(!enabled("Create room"), "a room needs a name"); con.draftRoom.name = "Guitar"; await rest()
        await press("Boba"); await press("Red"); await press("Create room"); let id = con.room
        await check(s.room(id).name == "Guitar" && s.room(id).mascot == .boba && s.room(id).color == 2 && con.screen == .room, "made as picked")
        await press("Rooms"); await press("Edit Guitar"); await press("Lime"); await press("Save changes"); await check(s.room(id).color == 6 && con.screen == .lobby, "a room's changes are kept"); con.enter(id); await rest()

        // Timer
        await press("Stopwatch"); await check(s.timer.mode == .stopwatch, "stopwatch"); await press("Pomodoro"); await check(s.timer.mode == .pomo, "and back")
        let mins = s.settings.focusMin; await press("Start"); await check(s.timer.phase == .focus && s.timer.room == id && s.timer.target == Double(mins * 60), "Start"); await press("Pause"); await check(!s.timer.running, "Pause"); await press("Resume"); await check(s.timer.running, "Resume")
        await press("Rooms"); await press("Edit Guitar"); await check(!enabled("Close room"), "can't close a room that's working"); await press("Back")
        con.enter(s.openRooms[0].id); await rest(); await press("Bring it here"); await check(s.timer.room == s.openRooms[0].id, "Bring it here"); con.enter(id); await rest(); await press("Go there"); await check(con.room == s.timer.room, "Go there")
        await press("Pause"); await press("Discard"); await check(s.timer.phase == .idle && s.sessions.isEmpty, "Discard")
        await press("Five minutes more"); await check(s.settings.focusMin == mins + 5, "a longer session"); await press("Five minutes less"); await check(s.settings.focusMin == mins, "and back")
        // Moving the clock stands in for waiting.
        await press("Start"); s.clockMoved(by: -700); await press("Finish"); await check(s.timer.phase == .idle && s.sessions.count == 1 && s.sessions.first.map { (700...730).contains($0.seconds) } == true, "Finish logs what was done")
        await press("Start"); s.clockMoved(by: -Double(mins * 60)); s.tick(); await rest(); await check(s.timer.phase == .breakReady && s.sessions.count == 2, "a full session")
        await press("Start break"); await check(s.timer.phase == .rest && s.timer.running, "Start break"); await press("Pause"); await check(!s.timer.running, "a break pauses"); await press("Resume"); await press("Skip break"); await check(s.timer.phase == .idle, "Skip break")
        for x in s.sessions { s.delete(x.id) }; s.forgetDeleted(); await rest()

        // Drawing tools
        await press("Rainbow pen"); await check(con.pad.tool == .rainbow, "rainbow"); await press("Eraser"); await check(con.pad.tool == .eraser, "eraser"); await press("Pen"); await check(con.pad.tool == .pen, "pen")
        await press("Thin line"); await check(con.pad.fat, "thick"); await press("Thick line"); await check(!con.pad.fat, "thin")
        con.pad.drag(to: CGPoint(x: 50, y: 50)); con.pad.lift(); s.draftDoodle = Doodle.encode(con.pad.grid); await press("Clear doodle"); await check(s.draftDoodle == nil && !con.pad.grid.contains { $0 != 0 }, "cleared")

        // Logging, editing, deleting and undoing
        await press("Log past work"); await check(con.screen == .form, "the form")
        con.form.day = Date(); await rest(); await check(!enabled("Next day"), "no tomorrow")   // just after midnight the form opens on yesterday
        let today = con.form.day, yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        await press("Previous day"); await press("Previous day"); await press("Next day"); await check(Calendar.current.isDate(con.form.day, inSameDayAs: yesterday), "days")
        await press("Today"); await check(Calendar.current.isDate(con.form.day, inSameDayAs: Date()), "Today"); await press("Previous day")
        await press("Room, Work"); await press("Study"); await check(con.form.room == 1, "another room"); await press("Room, Study"); await press("Work"); await check(con.form.room == 0, "and back")
        con.form.start = "9:00"; await rest(); await press("Start five minutes later"); await check(Fmt.parseTime(con.form.start) == 545, "later"); await press("Start five minutes earlier"); await check(Fmt.parseTime(con.form.start) == 540, "earlier")
        await press("50m"); await press("Five minutes more"); await check(con.form.dur == "55m", "more"); await press("Five minutes less"); await check(con.form.dur == "50m", "less")
        con.form.start = "nope"; await rest(); await check(!enabled("Add to log"), "can't send a bad time"); con.form.start = "9:00"; await rest()
        await press("Add to log"); await check(s.sessions.count == 1 && s.sessions.first?.seconds == 3000 && s.coins == 2, "logged")
        if let x = s.sessions.first { con.openForm(editing: x); await rest() }
        await press("1h"); await press("Save changes"); await check(s.sessions.count == 1 && s.sessions.first?.seconds == 3600, "edited")
        if let x = s.sessions.first { con.openForm(editing: x); await rest() }
        await press("Delete"); await check(s.sessions.isEmpty, "deleted"); await press("Undo"); await check(s.sessions.count == 1 && button("Undo") == nil, "undone")

        // Stats and shop
        await press("Stats"); await check(con.showStats && !enabled("Next week"), "stats"); await press("Previous week"); await check(con.weekOffset == -1, "last week"); await press("Next week"); await check(con.weekOffset == 0, "this week")
        await press("Shop"); await check(con.screen == .shop && !con.showStats, "Shop"); await press("Rooms"); await check(con.screen == .lobby, "Rooms"); await press("2 coins, open shop"); await check(con.screen == .shop, "the coins open the shop")
        s.saveItem(ShopItem(name: "Car", price: 3)); await rest(); await check(button("1 more coins for Car") != nil && !enabled("1 more coins for Car") && button("Buy Car") == nil, "can't buy what you can't afford"); s.removeItem(s.shop[0].id); await rest()
        await press("New item"); await check(!enabled("Put in shop"), "an item needs a name"); con.draftItem.name = "Tea"; await rest()
        await press("One coin less"); await press("One coin less"); await press("One coin more"); await press("One coin less"); await check(con.draftItem.price == 2, "price, got \(con.draftItem.price)"); await press("Just once"); await press("Can buy again"); await check(!con.draftItem.once, "can buy again"); await press("Just once"); await press("Put in shop")
        await check(s.shop.count == 1 && s.shop.first?.price == 2 && s.shop.first?.once == true, "on the shelf"); await press("Buy Tea"); await check(s.coins == 0 && s.shelf.isEmpty, "bought"); await press("Return Tea"); await check(s.coins == 2 && s.shelf.count == 1, "returned")
        await press("Edit Tea"); await press("One coin more"); await press("Save changes"); await check(s.shop.map(\.price) == [3] && con.screen == .shop, "an item's changes are kept")
        await press("Edit Tea"); await press("Remove"); await check(s.shop.isEmpty && con.screen == .shop, "removed")

        // Closing and reopening a room
        s.upsert(Session(room: id, start: Date() - 90_000, seconds: 600)); await press("Rooms"); await press("Edit Guitar"); await press("Close room"); await check(s.room(id).closed && s.allTime == 4200, "closed, time kept")
        await press("Reopen"); await check(!s.room(id).closed, "reopened")
    }
}
