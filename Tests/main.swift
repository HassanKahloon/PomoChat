import Foundation
@MainActor func run() {
    var fails = 0, n = 0
    func check(_ c: Bool, _ m: String, line: Int = #line) { n += 1; if !c { fails += 1; print("FAIL line \(line): \(m)") } }
    func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("pomotest-\(UUID())") }
    let cal = Calendar.current
    var t = cal.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 10))!
    let dir = tmp(); var ev: [Event] = []
    let s = Store(directory: dir, now: { t }); s.onEvent = { ev.append($0) }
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
    print("\(n - fails)/\(n) passed"); exit(fails == 0 ? 0 : 1)
}
MainActor.assumeIsolated { run() }
