"""Draws the app icon (four of the cast in a chat bubble) as a 1024px PNG."""
import struct, sys, zlib
from sprites import S, COL
N = 1024; M = 100; R = 185; img = [[None]*N for _ in range(N)]
def inside(x, y):
    a, b = M, N-M-1
    if not (a <= x <= b and a <= y <= b): return False
    dx = max(a+R-x, x-(b-R), 0); dy = max(a+R-y, y-(b-R), 0)
    return dx*dx+dy*dy <= R*R
def rect(x, y, w, h, c):
    for j in range(y, y+h): img[j][x:x+w] = [c]*w
for y in range(N):
    for x in range(N):
        if inside(x, y): img[y][x] = 0x1C74D8 if (y//32) % 2 else 0x2380E6
def bubble(i, c):
    x0, y0, w, h = 196+i, 176+i, 632-2*i, 600-2*i; s = 32
    rect(x0+s, y0, w-2*s, h, c); rect(x0, y0+s, w, h-2*s, c)
bubble(0, 0x2C3440); rect(290, 776, 128, 64, 0x2C3440); rect(290, 840, 64, 32, 0x2C3440)
bubble(32, 0xFBFCFD); rect(322, 744, 64, 64, 0xFBFCFD)
FACE = [".k....k.", ".k....k.", "b..kk..b"]
for n, name in enumerate(["tomato", "mushroom", "leaf", "pill"]):
    fx, fy, g = S[name]; ox, oy, u = 248+(n%2)*272, 214+(n//2)*264, 16
    for y in range(16):
        for x in range(16):
            if g[y][x] != ".": rect(ox+x*u, oy+y*u, u, u, COL[g[y][x]])
    for y, r in enumerate(FACE):
        for x, c in enumerate(r):
            if c != ".": rect(ox+(fx+x)*u, oy+(fy+y)*u, u, u, 0x2A1B1E if c == "k" else 0xFF8C8C)
raw = b"".join(b"\0"+b"".join(b"\0\0\0\0" if c is None else bytes((c>>16, c>>8&255, c&255, 255)) for c in row) for row in img)
def ch(t, d): return struct.pack(">I", len(d))+t+d+struct.pack(">I", zlib.crc32(t+d))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n"+ch(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0))+ch(b"IDAT", zlib.compress(raw))+ch(b"IEND", b""))
