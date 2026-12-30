import SwiftUI
import ApplicationServices

/// Runs inside a test build of the app (see run.sh). Walks every screen at many window sizes,
/// measures every control through the accessibility tree, and saves pictures to look at.
@MainActor enum UITests {
    static var n = 0, fails = 0, begun = false
    static func check(_ ok: Bool, _ what: String) { n += 1; if !ok { fails += 1; print("FAIL \(what)") } }
    static var win: NSWindow? { NSApp.windows.first { $0.styleMask.contains(.titled) } }

    struct Item: Sendable { let role: NSAccessibility.Role, sub: String, label: String, frame: CGRect }
    /// Asks the way VoiceOver does. On the main thread, where macOS answers it too: colors that differ in dark mode can't be worked out anywhere else.
    static func items(_ w: NSWindow) -> [Item] {
        let top = NSScreen.screens[0].frame.height, at = CGPoint(x: w.frame.minX, y: top - w.frame.maxY)
        func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
        var out: [Item] = []
        func walk(_ e: AXUIElement, _ depth: Int, _ clip: CGRect) {
            guard depth < 60, out.count < 4000 else { return }
            var p = CGPoint.zero, z = CGSize.zero
            if let v = get(e, "AXPosition") { AXValueGetValue(v as! AXValue, .cgPoint, &p) }
            if let v = get(e, "AXSize") { AXValueGetValue(v as! AXValue, .cgSize, &z) }
            let label = [get(e, "AXDescription"), get(e, "AXTitle"), get(e, "AXRole") as? String == "AXTextField" ? get(e, "AXPlaceholderValue") : nil].compactMap { $0 as? String }.first { !$0.isEmpty } ?? ""
            // What a scroll area hides isn't on screen, so only measure what shows.
            let role = get(e, "AXRole") as? String ?? "", full = CGRect(x: p.x - at.x, y: p.y - at.y, width: z.width, height: z.height)
            let seen = depth == 0 ? full : CGRect(x: full.minX, y: max(full.minY, clip.minY), width: full.width, height: max(0, min(full.maxY, clip.maxY) - max(full.minY, clip.minY)))
            out.append(Item(role: .init(rawValue: get(e, "AXRole") as? String ?? ""), sub: get(e, "AXSubrole") as? String ?? "", label: label, frame: seen))
            for c in get(e, "AXChildren") as? [AXUIElement] ?? [] { walk(c, depth + 1, role == "AXScrollArea" ? full : clip) }
        }
        for x in get(AXUIElementCreateApplication(getpid()), "AXWindows") as? [AXUIElement] ?? [] { walk(x, 0, .infinite) }
        return out
    }

    static func screens(_ con: Console) -> [(String, () -> Void)] {
        let s = con.store, r = s.openRooms[min(1, s.openRooms.count - 1)].id
        func calm() { con.showStats = false; if s.timer.phase == .focus { s.discard() }; s.skipBreak() }
        return [("lobby", { calm(); con.lobby() }), ("room", { calm(); s.setMode(.pomo); con.enter(r) }), ("form", { con.openForm() }),
                ("stats", { con.lobby(); con.toggleStats() }), ("shop", { con.openShop() }), ("new item", { con.editItem(nil) }),
                ("edit item", { con.editItem(s.shop.first) }), ("edit room", { con.editRoom(r) }), ("new room", { con.newRoom() }),
                ("settings", { con.showStats = false; con.screen = .settings }),
                ("running", { con.enter(r); s.start(room: r) }), ("paused", { s.pause() })]
    }

    static func go(_ con: Console) {
        guard !begun else { return }; begun = true
        let env = ProcessInfo.processInfo.environment
        setvbuf(stdout, nil, _IOLBF, 0)
        Task {
            for _ in 0..<60 where win == nil { try? await Task.sleep(for: .seconds(0.1)) }
            try? await Task.sleep(for: .seconds(1))
            guard let w = win else { print("FAIL no window"); exit(1) }
            con.store.settings.sound = false
            if env["UITEST"] == "live" { await live(con, w) } else if env["UITEST"] == "clicks" { await clicks(con, w) }
            else if env["UITEST"] == "stats" { await stats(con, w) } else if env["UITEST"] == "menus" { await menus(con, w) }
            else if env["UITEST"] == "typing" { await typing(con, w) } else if env["UITEST"] == "damaged" { await damaged(con, env["POMOCHAT_DATA"] ?? "") } else { await layout(con, w, env) }
            print("\(env["NAME"] ?? "") \(n - fails)/\(n) passed"); exit(fails == 0 ? 0 : 1)
        }
    }

    static func layout(_ con: Console, _ w: NSWindow, _ env: [String: String]) async {
        let out = env["SHOTS"], v = w.contentView!, dark = env["NAME"] == "dark"
        if dark { // switched on while running, so anything that doesn't redraw shows up
            con.lobby(); try? await Task.sleep(for: .seconds(0.3)); con.store.settings.dark = true; try? await Task.sleep(for: .seconds(0.5))
            check(w.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, "the window went dark")
        }
        for sz in (env["SIZES"] ?? "640x754").split(separator: ",").map({ $0.split(separator: "x").map { CGFloat(Double($0)!) } }) {
            w.setContentSize(NSSize(width: sz[0], height: sz[1]))
            var shots: [NSBitmapImageRep] = []
            for (name, show) in screens(con) {
                show(); try? await Task.sleep(for: .seconds(name == "running" ? 1.6 : 0.3))
                let b = v.bounds, at = "\(Int(sz[0]))x\(Int(sz[1])) \(name)", all = items(w)
                let ctl = all.filter { [.button, .textField, .checkBox, .popUpButton].contains($0.role) && $0.frame.height > 0 && !$0.sub.contains("Page") }
                check(ctl.count >= 6, "\(at): only \(ctl.count) controls found")
                for c in ctl {
                    check(c.frame.minX >= -1 && c.frame.maxX <= b.width + 1, "\(at): '\(c.label)' runs off the side \(c.frame)")
                    check(!c.sub.isEmpty || !c.label.isEmpty, "\(at): unnamed \(c.role.rawValue) \(c.frame)")
                }
                // The button each screen is for has to be in reach without scrolling.
                let main: [String: String] = ["room": "Start", "form": "Add to log", "new item": "Put in shop", "edit room": "Save changes", "new room": "Create room", "settings": "Done", "running": "Pause", "paused": "Resume"]
                if let m = main[name] { check(ctl.contains { $0.label == m && $0.frame.height >= 30 && $0.frame.maxY <= b.height + 1 }, "\(at): '\(m)' isn't in view") }
                // Controls shouldn't sit on each other, except an Edit button inside its card.
                for i in ctl.indices { for j in ctl.indices where j > i {
                    let x = ctl[i].frame.intersection(ctl[j].frame)
                    guard !x.isNull, x.width > 3, x.height > 3, !ctl[i].frame.contains(ctl[j].frame), !ctl[j].frame.contains(ctl[i].frame) else { continue }
                    check(false, "\(at): '\(ctl[i].label)' overlaps '\(ctl[j].label)'")
                } }
                if out != nil, let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width), pixelsHigh: Int(b.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                    v.cacheDisplay(in: b, to: r); shots.append(r)
                    let l = glow(r); check(dark ? l < 0.4 : l > 0.4, "\(at): brightness \(l) is wrong for \(dark ? "dark" : "light") mode")
                }
            }
            if let out { sheet(shots, "\(out)/\(env["NAME"] ?? "")-\(Int(sz[0]))x\(Int(sz[1])).png") }
        }
    }
    /// Average brightness, 0 to 1, from a grid of samples.
    static func glow(_ r: NSBitmapImageRep) -> Double {
        var sum = 0.0, n = 0.0
        for y in stride(from: 3, to: r.pixelsHigh, by: 9) { for x in stride(from: 3, to: r.pixelsWide, by: 9) {
            guard let c = r.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            sum += 0.3 * c.redComponent + 0.59 * c.greenComponent + 0.11 * c.blueComponent; n += 1
        } }
        return sum / max(1, n)
    }
    static func sheet(_ shots: [NSBitmapImageRep], _ path: String) {
        guard let f = shots.first else { return }
        let cols = 4, g = 8, k = min(1, 640 / Double(f.pixelsWide)), W = Int(Double(f.pixelsWide) * k), H = Int(Double(f.pixelsHigh) * k), rows = (shots.count + cols - 1) / cols
        guard let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cols * (W + g), pixelsHigh: rows * (H + g), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
        NSColor.gray.setFill(); NSRect(x: 0, y: 0, width: r.pixelsWide, height: r.pixelsHigh).fill()
        for (i, s) in shots.enumerated() { s.draw(in: NSRect(x: (i % cols) * (W + g), y: (rows - 1 - i / cols) * (H + g), width: W, height: H)) }
        NSGraphicsContext.restoreGraphicsState()
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Real clocks, real windows: the timer was saved 4 seconds short of a coin, and 20 short of finishing.
    static func live(_ con: Console, _ w: NSWindow) async {
        func nap(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        let s = con.store; w.level = .floating; w.orderFrontRegardless(); await nap(0.5)
        var ticks = 0; let bag = con.clock.$now.dropFirst().sink { _ in ticks += 1 }
        var menu = 0; let bag2 = con.menuClock.$now.dropFirst().sink { _ in menu += 1 }
        let had = s.coins, wait = Double(s.toNextCoin)
        check(con.visible, "window counts as visible"); check(con.stageMode == .dance, "dancing while working")
        check(wait <= 7, "coin due in \(wait)s")
        await nap(wait + 0.6)
        check(s.coins == had + 1, "coin landed live: \(had) -> \(s.coins)")
        check(con.notices.contains { $0.text.hasPrefix("You earned a coin") }, "and the chat said so")
        ticks = 0; await nap(3); check((2...5).contains(ticks), "about one tick a second, got \(ticks) in 3s")
        // hidden: the window's clock stops, the menu bar's doesn't, and the timer still finishes
        w.miniaturize(nil); await nap(1.5); check(!con.visible, "minimised counts as hidden")
        ticks = 0; menu = 0; await nap(2); check(ticks == 0, "window clock is still while hidden, got \(ticks)"); check((1...3).contains(menu), "menu bar keeps counting, got \(menu)")
        var tries = 0; while s.timer.phase == .focus, tries < 100 { await nap(0.1); tries += 1 }
        check(s.timer.phase == .breakReady, "finished while hidden"); check(s.sessions.count == 1 && s.sessions[0].seconds == 1514, "and logged it")
        w.deminiaturize(nil); await nap(1.5); check(con.visible, "visible again")
        // idle: no wake-ups at all
        s.skipBreak(); await nap(0.5); ticks = 0; menu = 0; await nap(2); check(ticks == 0 && menu == 0, "nothing ticks when idle, got \(ticks), \(menu)")
        // dark screen, then back
        s.start(room: 0); await nap(0.3)
        let ws = NSWorkspace.shared.notificationCenter
        ws.post(name: NSWorkspace.screensDidSleepNotification, object: nil); await nap(0.3); ticks = 0; menu = 0; await nap(2)
        check(ticks == 0 && menu == 0, "nothing ticks with the screen asleep, got \(ticks), \(menu)")
        ws.post(name: NSWorkspace.screensDidWakeNotification, object: nil); await nap(0.3); ticks = 0; await nap(2); check(ticks >= 1, "ticks again after waking")
        // closed, then reopened
        w.close(); await nap(0.5); check(!con.visible, "closed counts as hidden")
        w.makeKeyAndOrderFront(nil); await nap(1.5); check(con.visible, "reopened counts as visible"); ticks = 0; await nap(2); check(ticks >= 1, "ticks after reopening")
        // typing is saved after a pause
        let before = s.writes; for i in 0..<20 { s.draftNote = "live \(i)" }; check(s.writes == before, "typing doesn't write"); await nap(1.4); check(s.writes == before + 1, "one write after a pause")
        withExtendedLifetime((bag, bag2)) {}
    }
}
