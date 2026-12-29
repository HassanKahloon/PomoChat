"""Draws the 16x16 cast and writes Sources/Sprites.swift. Faces, arms and legs are added at runtime."""
import math, os, sys
def grid(): return [["."]*16 for _ in range(16)]
def E(g, cx, cy, rx, ry, c, only=lambda x, y: True):
    for y in range(16):
        for x in range(16):
            if ((x+.5-cx)/rx)**2+((y+.5-cy)/ry)**2 <= 1 and only(x, y): g[y][x] = c
def P(g, x0, y0, *rows):
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch not in ". " and 0 <= y0+y < 16 and 0 <= x0+x < 16: g[y0+y][x0+x] = ch
def R(g, x, y, w, h, c): P(g, x, y, *[c*w]*h)
def shade(g, c, d):
    s = [r[:] for r in g]
    for y in range(16):
        for x in range(16):
            if s[y][x] == c and (y == 15 or s[y+1][x] == "." or x == 15 or (s[y][x+1] == "." and y > 7)): g[y][x] = d
def text(*rows): g = grid(); P(g, 0, 0, *rows); return g
S = {}
S["tomato"] = (4, 8, text(".......gg.......", "...gg.gg.gg.....", "....gggggggg....", "..rrrggggggrrr..", ".rrwrrrggrrrrrr.",
  "rrwwrrrrrrrrrrrr", "rrwrrrrrrrrrrrrr", *["r"*16]*5, "drrrrrrrrrrrrrrd", ".ddrrrrrrrrrrdd.", "..dddrrrrrrddd..", "....dddddddd...."))
S["strawberry"] = (4, 7, text(".......gg.......", "...gg.gGg.gg....", "..gggggGgggggg..", "..rrggrggrggrr..", ".rrrrgrrrrgrrrr.", ".rwrrrrrrrrrrrr.",
  ".rwryrrrrrryrrr.", ".rrrrrrrrrrrrrr.", ".rrrrrrrrrrrrrr.", ".ryrrrrrrrrrryd.", "..rrrrrrrrrrrd..", "..drrrrrrrrrrd..", "...drryrryrrd...", "....drrrrrrd....", ".....ddrrdd.....", ".......dd......."))
g = grid(); E(g, 8, 9, 7.4, 7, "o"); shade(g, "o", "O"); P(g, 3, 4, ".ww", "ww.", "w.."); P(g, 7, 0, "n.GGG", "nGGg.", "n...")
for x, y in ((12, 5), (13, 8), (3, 12), (11, 13), (7, 14)): g[y][x] = "O"
S["orange"] = (4, 7, g)
S["banana"] = (6, 7, text("..........nn....", "..........yy....", ".........yyyy...", ".........ycyyy..", "........yycyyy..", "........yyyyyyy.", ".......yyyyyyyy.", ".......yyyyyyyY.",
  "......yyyyyyyyY.", ".....yyyyyyyyyY.", "....yyyyyyyyyyY.", "..yyyyyyyyyyyY..", ".nyyyyyyyyyyYY..", ".nyyyyyyyyYYY...", "..YYYYYYYYY.....", "................"))
g = grid(); E(g, 8, 9, 7.4, 7, "u"); shade(g, "u", "U"); P(g, 3, 5, ".i", "ii", "i."); P(g, 5, 1, "U.UU.U", "UUUUUU", ".UUUU.")
S["blueberry"] = (4, 7, g)
g = grid()
for r, c in ((1, "g"), (.86, "c"), (.77, "r")): E(g, 8, 2, 8*r, 13.5*r, c, lambda x, y: y >= 2)
for x, y in ((3, 4), (7, 4), (12, 4), (5, 10), (10, 10)): g[y][x] = "k"
S["watermelon"] = (4, 5, g)
g = grid()
for cx, cy in ((3, 6), (8, 5), (13, 6), (5.3, 10), (10.7, 10), (8, 13.2)): E(g, cx, cy, 3, 3, "P"); E(g, cx-.4, cy-.4, 2.6, 2.6, "p"); g[int(cy)-2][int(cx)-1] = "q"
R(g, 5, 6, 6, 5, "p"); P(g, 6, 0, ".n.GG", ".nGGg", ".n...")
S["grapes"] = (4, 6, g)
g = grid(); E(g, 12, 11, 4, 4, "d"); E(g, 6, 10.6, 6, 5.4, "r"); shade(g, "r", "d"); P(g, 2, 7, ".w", "w.")
P(g, 6, 0, "..nGGGG", "..nnGg.", ".n..n..", ".n...n.", ".n...n.", "n.....n", "......n")
S["cherries"] = (2, 9, g)
g = grid(); E(g, 8, 10.4, 6.4, 5.6, "y"); shade(g, "y", "Y")
for y in range(5, 16):
    for x in range(16):
        if g[y][x] == "y" and ((x+y) % 4 == 0 and (x-y) % 4 == 0): g[y][x] = "Y"
P(g, 3, 0, "..g..G..g.", "g.gg.G.gg.g", ".g.gGGGg.g.", "..ggGGGgg..", "...gGGGg...")
S["pineapple"] = (4, 8, g)
g = grid()
for k, c in ((1, "D"), (.83, "L")): E(g, 8, 10, 7*k, 6*k, c); E(g, 8, 5.2, 4.8*k, 5.2*k, c)
E(g, 8, 13, 2.4, 1.6, "n"); g[12][7] = "o"
S["avocado"] = (4, 6, g)
g = grid(); E(g, 8, 4.8, 5, 4.8, "u"); E(g, 8, 11.2, 5, 4.8, "w"); R(g, 3, 4, 10, 3, "u"); R(g, 3, 7, 10, 5, "w"); shade(g, "w", "C"); P(g, 4, 2, ".i", "i.", "i."); R(g, 12, 3, 1, 4, "U"); R(g, 3, 6, 10, 1, "U")
S["pill"] = (4, 9, g)
g = grid()
for deg, ln, wd in ((118, 6, 1.5), (-118, 6, 1.5), (80, 8.2, 1.7), (-80, 8.2, 1.7), (42, 10.5, 1.9), (-42, 10.5, 1.9), (0, 12.5, 2.1)):
    a = math.radians(deg); dx, dy = math.sin(a), -math.cos(a)
    for y in range(16):
        for x in range(16):
            px, py = x+.5-8, y+.5-12.4; al = px*dx+py*dy; ac = abs(px*dy-py*dx)
            if 0 <= al <= ln:
                w = wd*math.sin(math.pi*min(1, (al/ln)*.8+.2))
                if ac <= w: g[y][x] = "g" if ac > w-.55 else "G"
E(g, 8, 10.2, 4.6, 3, "G"); R(g, 7, 13, 2, 3, "D")
S["leaf"] = (4, 8, g)
g = grid(); E(g, 8, 11.5, 4.7, 4.4, "c"); R(g, 4, 8, 8, 4, "c"); shade(g, "c", "C"); E(g, 8, 7.6, 7.9, 7.4, "r", lambda x, y: y < 8); R(g, 1, 7, 14, 1, "d")
P(g, 3, 3, ".ww", "www", "ww."); P(g, 9, 1, "ww", "ww"); P(g, 11, 4, "ww.", "www")
S["mushroom"] = (4, 9, g)
g = grid(); E(g, 8, 6, 4.6, 4.6, "G"); R(g, 4, 6, 8, 10, "G"); P(g, 0, 5, ".GG", "GGG", "GGG", "GGGGG", ".GGGG"); P(g, 11, 3, "..GG.", "..GGG", "..GGG", "GGGGG", "GGGG.")
shade(g, "G", "g"); [g[y].__setitem__(8, "g") for y in (4, 13, 14)]; P(g, 5, 0, ".ss.ss", "ssyyss", ".ssss.")
S["cactus"] = (4, 7, g)
g = grid(); P(g, 9, 0, "..ss", ".ss.", ".ss."); R(g, 2, 3, 12, 2, "c")
for y in range(5, 16):
    i = 0 if y < 11 else 1; R(g, 3+i, y, 10-2*i, 1, "t")
R(g, 3, 5, 1, 6, "c"); R(g, 12, 5, 1, 6, "T"); R(g, 11, 11, 1, 5, "T")
for x, y in ((5, 12), (8, 12), (10, 12), (6, 14), (9, 14)): g[y][x] = "N"
S["boba"] = (4, 6, g)
g = grid(); E(g, 8, 9.5, 7.9, 6, "w"); E(g, 4, 6, 3.5, 3, "w"); E(g, 12.5, 12, 3, 3, "w"); shade(g, "w", "C"); E(g, 8, 8.6, 5.2, 4.8, "y"); P(g, 5, 5, ".c", "c.")
S["egg"] = (4, 7, g)
COL = dict(g=0x2E9E4A, G=0x6CCB52, D=0x23753A, L=0xE4EE9A, r=0xEF4B41, d=0xC2322F, w=0xFFFFFF, k=0x2A1B1E, o=0xFF9A2E, O=0xE0761A, y=0xFFD93B, Y=0xE5AE22,
           n=0x8A5A34, N=0x4A2D1C, p=0xA678E8, P=0x7547BE, q=0xD3B8FF, u=0x6C93F0, U=0x3F61C0, i=0xBCD0FF, c=0xFFF1D6, C=0xE3CDA6, s=0xFF8FB3, t=0xE0AE7C, T=0xC48F5E)
for k, (_, _, g) in S.items(): assert len(g) == 16 and all(len(r) == 16 for r in g) and all(c in COL or c == "." for r in g for c in r), k
if __name__ == "__main__":
    out = "// Generated by Tools/sprites.py. Edit that file, not this one.\n\nenum Sprites {\n    static let colors: [Character: UInt32] = [" + ", ".join(f'"{c}": 0x{v:06X}' for c, v in COL.items()) + "]\n"
    out += "    /// Face position, then 16 rows of 16 pixels.\n    static let art: [Kind: (fx: Int, fy: Int, rows: [String])] = [\n"
    for k, (x, y, g) in S.items(): out += f"        .{k}: ({x}, {y}, [\n" + "".join(f'            "{"".join(r)}",\n' for r in g) + "        ]),\n"
    open(sys.argv[1], "w").write(out + "    ]\n}\n")
