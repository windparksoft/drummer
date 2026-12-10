#!/usr/bin/env python3

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import screen
import punktraster
import neuraster

ANGLES = [0, 15, 30, 60, 75]
SCREEN_LPI = (43, 71, 106)
LINE_LPI = 71


def win(dst, name, lpi, angle, zeige, aufl="3x6"):
    W, H, th = punktraster.hft_zelle(lpi, angle, aufl=aufl)
    screen.write_hft(os.path.join(dst, name + ".hft"), W, H, th)
    print("   %-22s %s" % (zeige, punktraster.beschreibung(lpi, angle, aufl)))


def main(argv):
    if len(argv) != 2:
        print("Aufruf: tools/build-screens.py ZIELORDNER", file=sys.stderr)
        return 2
    dst = argv[1]
    os.makedirs(dst, exist_ok=True)

    n = 0
    for aufl in ("3x6", "6x6"):
        print("== %s" % {"3x6": "300 x 600 dpi (EZ, MZ)", "6x6": "600 x 600 dpi (SF)"}[aufl])
        for angle in ANGLES:
            print("%2d Grad" % angle)
            for lpi in SCREEN_LPI:
                win(dst, "ht1_%s_%d_%d" % (aufl, lpi, angle), lpi, angle, "ht1 %3d lpi" % lpi, aufl)
                n += 1
            win(dst, "ht5_%s_%d" % (aufl, angle), LINE_LPI, angle, "ht5 (Linie)", aufl)
            n += 1

        print("45 Grad, Rueckfall (%s)" % ("nur wenn RISOs Dateien fehlen" if aufl == "3x6"
                                           else "immer, RISOs Dateien gibt es nur im Pruefstand"))
        for lpi in SCREEN_LPI:
            win(dst, "ht1_%s_%d_45_eigen" % (aufl, lpi), lpi, 45, "ht1 %3d lpi" % lpi, aufl)
            n += 1
        win(dst, "ht5_%s_45_eigen" % aufl, LINE_LPI, 45, "ht5 (Linie)", aufl)
        n += 1

    screen.write_hft(os.path.join(dst, "ht6.hft"), 8, 1, bytes([2] * 8))
    print("Flaechig\n   %-22s Schwelle 2, 8x1 px" % "ht6")
    n += 1

    print("Neue Raster")
    n += neuraster.schreiben(dst)
    print("Neue Raster, 600 x 600 dpi")
    n += neuraster.schreiben(dst, aufl="6x6")

    groesse = sum(os.path.getsize(os.path.join(dst, f)) for f in os.listdir(dst)
                  if f.endswith(".hft"))
    print("\n%d Rasterdateien in %s (%d kB)" % (n, dst, round(groesse / 1024)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
