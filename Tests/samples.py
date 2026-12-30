"""Sample logs for the visual tests: a normal week, extremes, a new user, some to click through, one that can't be read, and a timer about to pay out."""
import json, os, sys, time, uuid
out = sys.argv[1]; now = time.time() - 978307200
day = now - (time.time() - time.mktime((*time.localtime()[:3], 0, 0, 0, 0, 0, -1)))   # midnight
u = lambda: str(uuid.uuid4()).upper()
kinds = "tomato strawberry leaf mushroom orange banana blueberry watermelon grapes cherries pineapple avocado pill cactus boba egg".split()
def room(i, n, **k): return dict(id=i, name=n, mascot=kinds[i % 16], closed=False, **k)
def ses(r, start, mins, note=""): return dict(id=u(), room=r, start=start, seconds=int(mins * 60), note=note)
def write(name, sessions, settings, timer=None, **k):
    os.makedirs(f"{out}/{name}", exist_ok=True)
    t = dict(phase="idle", mode="pomo", room=0, target=1500, accumulated=0, round=0); t.update(timer or {})
    json.dump(dict(version=3, sessions=sorted(sessions, key=lambda s: s["start"] + s["seconds"]), settings=dict(sound=False, **settings), timer=t, draftNote="", **k), open(f"{out}/{name}/log.json", "w"))
for name in ("normal", "dark"): write(name, [ses((d + k) % 4, day - 86400 * d + 3600 * (9 + 2 * k), 25 + 10 * k + 5 * d, "Essay draft") for d in range(1, 9) for k in range(3)],
      dict(rooms=[room(i, n) for i, n in enumerate(["Work", "Study", "Projects", "Life stuff", "Guitar"])]),
      shop=[dict(id=u(), name="Boba", price=4, once=False), dict(id=u(), name="New game", price=60, once=True)], purchases=[])
W = "W" * 16
boba = u()
write("extreme", [ses(i % 30, day - 86400 * (i % 7 + 1) + 3000 * (i % 20), 590, "A very long note that keeps going and going " * 4) for i in range(400)],
      dict(name="W" * 12, goalMin=10, focusMin=180, rounds=12, rooms=[room(i, W) for i in range(30)]),
      shop=[dict(id=boba, name="W" * 30, price=9999, once=False), dict(id=u(), name="M" * 30, price=1, once=True)],
      purchases=[dict(id=u(), item=boba, name="W" * 30, price=1234, date=now - 86400 * 400)])
write("empty", [], dict(rooms=[room(0, "Work")]))
for name in ("clicks", "stats", "menus", "typing"): write(name, [], dict(name="Ann", rooms=[room(i, n) for i, n in enumerate(["Work", "Study", "Projects", "Life stuff"])]))
os.makedirs(f"{out}/damaged", exist_ok=True); open(f"{out}/damaged/log.json", "w").write("not a log")
write("live", [], dict(rooms=[room(0, "Work"), room(1, "Study")], focusMin=25), dict(phase="focus", mode="pomo", target=1514, startedAt=now - 1490, resumedAt=now + 1.5, accumulated=1494, room=0))
