#!/usr/bin/env python3

import argparse
import math
import os
import struct
import sys

PLANES = 5
THRESH_LO = 2
THRESH_HI = 250


def write_hft(path, width, height, thresholds):
    if len(thresholds) != width * height:
        raise ValueError("Schwellwertfeld passt nicht zu %dx%d" % (width, height))
    block = struct.pack("<HHHH", width, height, 1, 1) + bytes(thresholds)
    table = b""
    body = b""
    off = 8 + PLANES * 12
    for i in range(PLANES):
        table += struct.pack("<HHII", i, 1, off + i * len(block), len(block))
        body += block
    with open(path, "wb") as fh:
        fh.write(b"tHsG" + struct.pack("<I", PLANES) + table + body)


def rational_lattice(lpi, angle, dpi, max_dots=400, lpi_tol=0.10):
    dx, dy = dpi
    if dy % dx:
        raise ValueError("dpi_y muss ein ganzes Vielfaches von dpi_x sein")
    rho = dy // dx

    angle = angle % 180.0
    swap = angle > 90.0
    if swap:
        angle = 180.0 - angle
    want = math.radians(angle)

    best = None
    for m in range(0, 40):
        for n in range(0, 40):
            if m == 0 and n == 0:
                continue
            if math.gcd(m, n) != 1:
                continue
            dots = m * m + n * n
            if dots > max_dots:
                continue
            r = math.sqrt(dots)
            ideal = dy / lpi * r
            for L in (rho * int(ideal / rho), rho * (int(ideal / rho) + 1)):
                if L <= 0:
                    continue
                lpi_is = dy * r / L
                if abs(lpi_is - lpi) / lpi > lpi_tol:
                    continue
                ang_is = math.atan2(n, m)
                W, H = L // rho, L
                cost = (abs(ang_is - want) * 400.0
                        + abs(lpi_is - lpi) / lpi * 4.0
                        + W * H / 400000.0)
                if best is None or cost < best[0]:
                    best = (cost, m, n, W, H, lpi_is, math.degrees(ang_is))
    if best is None:
        raise ValueError("kein Gitter fuer %g lpi / %g Grad gefunden" % (lpi, angle))

    _, m, n, W, H, lpi_is, ang_is = best
    if swap:
        n = -n
        ang_is = 180.0 - ang_is
    return m, n, W, H, lpi_is, ang_is


def am_centers(m, n, W, H, dpi):
    dx, dy = dpi
    rho = dy // dx
    dots = m * m + n * n
    P = dy / (dy * math.sqrt(dots) / H)
    s = P / math.sqrt(dots)
    ax, ay = s * m / rho, s * n
    return [((i * ax) % W, (i * ay) % H) for i in range(dots)]


def fm_centers(W, H, nx, ny, jitter=0.7, seed=20260909):
    rnd = _Rnd(seed)
    cw, ch = W / float(nx), H / float(ny)
    pts = []
    for j in range(ny):
        for i in range(nx):
            x = (i + 0.5 + (rnd.next_float() - 0.5) * jitter) * cw
            y = (j + 0.5 + (rnd.next_float() - 0.5) * jitter) * ch
            pts.append((x % W, y % H))
    return pts


class _Rnd:
    def __init__(self, seed):
        self.s = seed & 0xFFFFFFFF or 1

    def next_u32(self):
        s = self.s
        s ^= (s << 13) & 0xFFFFFFFF
        s ^= s >> 17
        s ^= (s << 5) & 0xFFFFFFFF
        self.s = s
        return s

    def next_float(self):
        return self.next_u32() / 4294967296.0


def build_thresholds(W, H, centers, dpi, phases=None):
    dx, dy = dpi
    rho = dy // dx

    cell = max(4, int(math.sqrt(W * H / max(1, len(centers)))) * 2)
    grid = {}
    for i, (cx, cy) in enumerate(centers):
        grid.setdefault((int(cx // cell), int(cy // cell)), []).append(i)
    gw = max(1, -(-W // cell))
    gh = max(1, -(-H // cell))

    owner = [0] * (W * H)
    dist = [0.0] * (W * H)
    for y in range(H):
        gy = int(y // cell)
        for x in range(W):
            gx = int(x // cell)
            best_i, best_d = -1, 1e18
            radius = 1
            while True:
                for j in range(gy - radius, gy + radius + 1):
                    for i in range(gx - radius, gx + radius + 1):
                        for k in grid.get((i % gw, j % gh), ()):
                            cx, cy = centers[k]
                            ex = abs(x + 0.5 - cx)
                            ex = min(ex, W - ex) * rho
                            ey = abs(y + 0.5 - cy)
                            ey = min(ey, H - ey)
                            d = ex * ex + ey * ey
                            if d < best_d:
                                best_i, best_d = k, d
                if best_i >= 0 or radius > max(gw, gh):
                    break
                radius += 1
            p = y * W + x
            owner[p] = best_i
            dist[p] = best_d

    members = [[] for _ in centers]
    for p in range(W * H):
        members[owner[p]].append(p)

    out = bytearray(W * H)
    span = THRESH_HI - THRESH_LO
    for d, ms in enumerate(members):
        if not ms:
            continue
        ms.sort(key=lambda p: (dist[p], p))
        n = len(ms)
        ph = phases[d] if phases else 0.0
        for r, p in enumerate(ms):
            v = THRESH_LO + int(round((r + ph) * span / n))
            out[p] = max(THRESH_LO, min(THRESH_HI, v))
    return bytes(out)


def parse_dpi(text):
    a, b = text.lower().replace("dpi", "").split("x")
    return int(a), int(b)


def make_am(lpi, angle, dpi):
    m, n, W, H, lpi_is, ang_is = rational_lattice(lpi, angle, dpi)
    centers = am_centers(m, abs(n), W, H, dpi)
    if n < 0:
        centers = [((W - cx) % W, cy) for cx, cy in centers]
    phases = None
    if len(centers) > 4:
        rnd = _Rnd(0xA5A5 + W * 8191 + H)
        phases = [rnd.next_float() for _ in centers]
    th = build_thresholds(W, H, centers, dpi, phases)
    info = dict(kind="am", W=W, H=H, dots=len(centers), m=m, n=n,
                lpi=lpi_is, angle=ang_is, levels=len(set(th)))
    return W, H, th, info


def make_fm(grain, dpi, jitter=0.7):
    dx, dy = dpi
    rho = dy // dx
    W = 64 * dx // 300
    H = W * rho
    nx = max(1, int(round(W / float(grain))))
    ny = max(1, int(round(H / float(grain * rho))))
    centers = fm_centers(W, H, nx, ny, jitter)
    rnd = _Rnd(0x5EED)
    phases = [rnd.next_float() for _ in centers]
    th = build_thresholds(W, H, centers, dpi, phases)
    spacing = math.sqrt(W * H / float(len(centers)) / (dx * dy))
    info = dict(kind="fm", W=W, H=H, dots=len(centers), grain=grain,
                nx=nx, ny=ny, lpi=1.0 / spacing, levels=len(set(th)))
    return W, H, th, info


def describe(info):
    if info["kind"] == "am":
        return ("AM  %2dx%-3d px  %3d Punkte (m=%d n=%d)  "
                "%.1f lpi  %.2f Grad  %d Stufen"
                % (info["W"], info["H"], info["dots"], info["m"], info["n"],
                   info["lpi"], info["angle"], info["levels"]))
    return ("FM  %2dx%-3d px  %4d Punkte (%dx%d)  Korn %g px  "
            "~%.0f lpi aequivalent  %d Stufen"
            % (info["W"], info["H"], info["dots"], info["nx"], info["ny"],
               info["grain"], info["lpi"], info["levels"]))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    for name in ("am", "plan"):
        p = sub.add_parser(name)
        p.add_argument("--lpi", type=float, required=True)
        p.add_argument("--angle", type=float, required=True)
        p.add_argument("--dpi", default="300x600")
        p.add_argument("-o", "--out")

    p = sub.add_parser("fm")
    p.add_argument("--grain", type=float, required=True,
                   help="Kantenlaenge des Korns in Pixeln der x-Achse")
    p.add_argument("--jitter", type=float, default=0.7,
                   help="0 = regelmaessiges Gitter, 1 = voll verwuerfelt")
    p.add_argument("--dpi", default="300x600")
    p.add_argument("-o", "--out", required=True)

    p = sub.add_parser("solid")
    p.add_argument("-o", "--out", required=True)

    a = ap.parse_args(argv)

    if a.cmd == "solid":
        write_hft(a.out, 8, 1, bytes([2] * 8))
        print("%-34s Flaeche (Schwelle 2)" % os.path.basename(a.out))
        return 0

    if a.cmd == "plan":
        _, _, _, info = make_am(a.lpi, a.angle, parse_dpi(a.dpi))
        print(describe(info))
        return 0

    if a.cmd == "am":
        W, H, th, info = make_am(a.lpi, a.angle, parse_dpi(a.dpi))
    else:
        W, H, th, info = make_fm(a.grain, parse_dpi(a.dpi), a.jitter)

    if not a.out:
        ap.error("-o fehlt")
    write_hft(a.out, W, H, th)
    print("%-34s %s" % (os.path.basename(a.out), describe(info)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
