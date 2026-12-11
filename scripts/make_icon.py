"""Rasteriza o ícone da espada (sem dependências) em PNG 1024x1024.
Coordenadas no grid de 108 do ícone adaptativo; o PNG mostra a janela 14..94."""
import struct, sys, zlib

BG = (0x0A, 0x0F, 0x14)
FG = (0x7D, 0xB9, 0xE8)
N = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
X0, SPAN = 14.0, 80.0
ROUND = sys.argv[3] == 'round' if len(sys.argv) > 3 else False

BLADE = [(54, 22), (57.5, 30), (57.5, 64), (50.5, 64), (50.5, 30)]

def in_poly(x, y, pts):
    c = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]; xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            c = not c
        j = i
    return c

def in_rrect(x, y, l, t, r, b, rad):
    if x < l or x > r or y < t or y > b:
        return False
    cx = min(max(x, l + rad), r - rad); cy = min(max(y, t + rad), b - rad)
    return (x - cx) ** 2 + (y - cy) ** 2 <= rad * rad

def sword(x, y):
    if 21 < y < 65 and 50 < x < 58 and in_poly(x, y, BLADE):
        return True
    if in_rrect(x, y, 41, 64, 67, 68, 2):
        return True
    if in_rrect(x, y, 52, 68, 56, 79, 1):
        return True
    return (x - 54) ** 2 + (y - 81.5) ** 2 <= 3.2 ** 2

def inside_bg(px, py):
    if not ROUND:
        return True
    # cantos arredondados (ícone legado do Android)
    return in_rrect(px, py, 0, 0, N, N, N * 0.22)

S = 3
rows = []
for py in range(N):
    row = bytearray([0])
    for px in range(N):
        cov = bgc = 0
        for sy in range(S):
            for sx in range(S):
                fx = px + (sx + .5) / S; fy = py + (sy + .5) / S
                if not inside_bg(fx, fy):
                    continue
                bgc += 1
                if sword(X0 + fx / N * SPAN, X0 + fy / N * SPAN):
                    cov += 1
        t = cov / bgc if bgc else 0
        col = [round(BG[k] + (FG[k] - BG[k]) * t) for k in range(3)]
        a = round(255 * bgc / (S * S))
        row += bytes(col + [a] if ROUND else col)
    rows.append(bytes(row))

def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)

png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', N, N, 8, 6 if ROUND else 2, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(b''.join(rows), 9)) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
