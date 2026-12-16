import CoreGraphics
import Foundation

nonisolated enum Bildbau {
    static func uebersicht(_ pb: Punktbild) -> CGImage? {
        uebersichtsdaten(pb).flatMap(bild)
    }

    struct Uebersicht: Sendable {
        let breite, hoehe: Int
        let grau: [UInt8]
    }

    static func bild(_ u: Uebersicht) -> CGImage? {
        guard let quelle = CGDataProvider(data: Data(u.grau) as CFData) else { return nil }
        return CGImage(width: u.breite, height: u.hoehe, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: u.breite,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: quelle,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func uebersichtsdaten(_ pb: Punktbild, zulauf: Int?) -> Uebersicht? {
        let f = Feinraster(pb.aufloesung, zulauf: zulauf)
        guard f.r > 0 else { return uebersichtsdaten(pb) }
        let kx = f.sx * max(1, pb.aufloesung.x / 100), ky = f.sy * max(1, pb.aufloesung.y / 100)
        return kastendaten(pb, x0: 0, y0: 0, breite: (pb.breite * f.sx + kx - 1) / kx,
                           hoehe: (pb.zeilen * f.sy + ky - 1) / ky, kx: kx, ky: ky, fein: f)
    }

    static func uebersicht(_ pb: Punktbild, zulauf: Int?) -> CGImage? {
        uebersichtsdaten(pb, zulauf: zulauf).flatMap(bild)
    }

    struct Feinraster: Sendable, Equatable {
        let sx, sy, r: Int
        private static let dpi = 4800

        init(_ a: Aufloesung, zulauf: Int?) {
            let zelle = 25_400.0 / Double(Self.dpi)
            let r = Int((Double(zulauf ?? 0) / zelle).rounded())
            guard r > 0 else { sx = 1; sy = 1; self.r = 0; return }
            self.r = r
            sx = max(1, Int((Double(Self.dpi) / Double(a.x)).rounded()))
            sy = max(1, Int((Double(Self.dpi) / Double(a.y)).rounded()))
        }
    }

    static func kastendaten(_ pb: Punktbild, x0: Int, y0: Int, breite w: Int, hoehe h: Int,
                            kx: Int, ky: Int, fein f: Feinraster) -> Uebersicht? {
        guard w > 0, h > 0, kx > 0, ky > 0 else { return nil }
        let sx = f.sx, sy = f.sy, r = f.r
        let rx = (r + sx - 1) / sx, ry = (r + sy - 1) / sy
        let spA = max(0, x0 / sx - rx), spB = min(pb.breite, (x0 + w * kx + sx - 1) / sx + rx)
        let ursprung = spA * sx
        let feinBreite = max(0, spB - spA) * sx
        let woerter = max(1, (feinBreite + 63) / 64)
        let feinZeilen = pb.zeilen * sy

        let passtInsWort = sx < 64 && 64 % sx == 0
        let punktmaske: UInt64 = passtInsWort ? (1 << UInt64(sx)) - 1 : 0

        var zeilen: [Int: [UInt64]] = [:]
        func zeile(_ y: Int, _ b: UnsafeBufferPointer<UInt8>) -> [UInt64] {
            if let z = zeilen[y] { return z }
            var z = [UInt64](repeating: 0, count: woerter)
            if spB > spA {
                let basis = y * pb.bpl
                var c = spA
                while c < spB {
                    let byte = b[basis + c >> 3]
                    if byte == 0 { c = (c | 7) + 1; continue }
                    if byte & (0x80 >> UInt8(c & 7)) != 0 {
                        let i0 = (c - spA) * sx
                        if passtInsWort {
                            z[i0 >> 6] |= punktmaske << UInt64(i0 & 63)
                        } else {
                            for i in i0..<(i0 + sx) { z[i >> 6] |= 1 << UInt64(i & 63) }
                        }
                    }
                    c += 1
                }
                var rest = r, stueck = sx
                while rest > 0 {
                    let k = min(rest, stueck, 63)
                    let q = z
                    for j in 0..<woerter {
                        let hoch = q[j] << UInt64(k) | (j > 0 ? q[j - 1] >> UInt64(64 - k) : 0)
                        let tief = q[j] >> UInt64(k) | (j + 1 < woerter ? q[j + 1] << UInt64(64 - k) : 0)
                        z[j] |= hoch | tief
                    }
                    rest -= k
                    stueck += 2 * k
                }
            }
            zeilen[y] = z
            return z
        }

        var aus = [UInt8](repeating: 255, count: w * h)
        var zaehler = [Int](repeating: 0, count: w)
        var feld = [UInt64](repeating: 0, count: woerter)
        var jeZeile = [Int](repeating: 0, count: w)
        var davor: ClosedRange<Int>?
        pb.bits.withUnsafeBytes { roh in
            let b = roh.bindMemory(to: UInt8.self)
            for zy in 0..<h {
                for i in 0..<w { zaehler[i] = 0 }
                let ta = y0 + zy * ky, tb = ta + ky
                for t in ta..<tb {
                    let ga = max(0, t - r), gb = min(feinZeilen - 1, t + r)
                    guard ga <= gb, spB > spA else { continue }
                    let zeilenHier = (ga / sy)...(gb / sy)
                    if zeilenHier != davor {
                        davor = zeilenHier
                        for j in 0..<woerter { feld[j] = 0 }
                        for y in zeilenHier {
                            let z = zeile(y, b)
                            for j in 0..<woerter { feld[j] |= z[j] }
                        }
                        for i in 0..<w {
                            let a = max(0, x0 + i * kx - ursprung), e = min(feinBreite, x0 + (i + 1) * kx - ursprung)
                            jeZeile[i] = a < e ? Self.bits(feld, von: a, bis: e) : 0
                        }
                    }
                    for i in 0..<w { zaehler[i] += jeZeile[i] }
                }
                let bleibt = max(0, (y0 + (zy + 1) * ky - r) / sy)
                for y in zeilen.keys where y < bleibt { zeilen[y] = nil }
                let zeilenImKasten = max(1, min(tb, feinZeilen) - ta)
                let flaeche = zeilenImKasten * kx
                let basis = zy * w
                for i in 0..<w {
                    aus[basis + i] = UInt8(max(0, 255 - min(zaehler[i], flaeche) * 255 / flaeche))
                }
            }
        }
        return Uebersicht(breite: w, hoehe: h, grau: aus)
    }

    private static func bits(_ f: [UInt64], von a: Int, bis e: Int) -> Int {
        var n = 0, i = a
        while i < e {
            let j = i >> 6, o = i & 63
            let k = min(64 - o, e - i)
            let maske: UInt64 = k == 64 ? ~0 : ((1 << UInt64(k)) - 1) << UInt64(o)
            n += (f[j] & maske).nonzeroBitCount
            i += k
        }
        return n
    }

    static func uebersichtsdaten(_ pb: Punktbild) -> Uebersicht? {
        let bx = max(1, pb.aufloesung.x / 100), by = max(1, pb.aufloesung.y / 100)
        let w = (pb.breite + bx - 1) / bx, h = (pb.zeilen + by - 1) / by
        guard w > 0, h > 0 else { return nil }
        var aus = [UInt8](repeating: 255, count: w * h)
        var zaehler = [UInt16](repeating: 0, count: w)
        pb.bits.withUnsafeBytes { roh in
            let bits = roh.bindMemory(to: UInt8.self)
            for zy in 0..<h {
                for i in 0..<w { zaehler[i] = 0 }
                let y0 = zy * by, y1 = min(y0 + by, pb.zeilen)
                for y in y0..<y1 {
                    let zeile = y * pb.bpl
                    for i in 0..<pb.bpl {
                        var b = bits[zeile + i]
                        while b != 0 {
                            let j = b.leadingZeroBitCount
                            b &= ~(0x80 >> UInt8(j))
                            let x = i * 8 + j
                            if x < pb.breite { zaehler[x / bx] += 1 }
                        }
                    }
                }
                let flaeche = (y1 - y0) * bx
                let basis = zy * w
                for i in 0..<w {
                    aus[basis + i] = UInt8(255 - Int(zaehler[i]) * 255 / flaeche)
                }
            }
        }
        return Uebersicht(breite: w, hoehe: h, grau: aus)
    }

    private static func anteile(_ ink: Ink) -> (Double, Double, Double) { (ink.r, ink.g, ink.b) }

    private static func rgbBild(_ px: [UInt8], breite: Int, hoehe: Int, glatt: Bool) -> CGImage? {
        guard let quelle = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: breite, height: hoehe, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: breite * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: quelle, decode: nil, shouldInterpolate: glatt, intent: .defaultIntent)
    }

    static func farbig(_ u1: Uebersicht, _ u2: Uebersicht?, ink1: Ink, ink2: Ink) -> CGImage? {
        let w = u1.breite, h = u1.hoehe
        let (r1, g1, b1) = anteile(ink1), (r2, g2, b2) = anteile(ink2)
        func tafel(_ k: Double) -> [Double] { (0...255).map { 1 - (1 - Double($0) / 255) * (1 - k) } }
        let t1 = [tafel(r1), tafel(g1), tafel(b1)], t2 = [tafel(r2), tafel(g2), tafel(b2)]
        var px = [UInt8](repeating: 255, count: w * h * 4)
        let zwei = u2.flatMap { $0.breite == w && $0.hoehe == h ? $0.grau : nil }
        for i in 0..<(w * h) {
            let a = Int(u1.grau[i]), b = zwei.map { Int($0[i]) } ?? 255
            for c in 0..<3 {
                px[i * 4 + c] = UInt8((t1[c][a] * t2[c][b] * 255).rounded())
            }
        }
        return rgbBild(px, breite: w, hoehe: h, glatt: true)
    }

    static func ausschnitt(_ p1: Punktbild, _ p2: Punktbild?, ink1: Ink, ink2: Ink,
                                   ausschnitt a: CGRect) -> CGImage? {
        let x0 = max(0, Int(a.minX)), y0 = max(0, Int(a.minY))
        let w = min(Int(a.width), p1.breite - x0), h = min(Int(a.height), p1.zeilen - y0)
        guard w > 0, h > 0 else { return nil }
        let f1 = anteile(ink1), f2 = anteile(ink2)
        let farben: [[UInt8]] = [
            [255, 255, 255],
            [UInt8(f1.0 * 255), UInt8(f1.1 * 255), UInt8(f1.2 * 255)],
            [UInt8(f2.0 * 255), UInt8(f2.1 * 255), UInt8(f2.2 * 255)],
            [UInt8(f1.0 * f2.0 * 255), UInt8(f1.1 * f2.1 * 255), UInt8(f1.2 * f2.2 * 255)],
        ].map { $0 }
        let zwei = p2.flatMap { $0.breite == p1.breite && $0.zeilen == p1.zeilen ? $0 : nil }
        var px = [UInt8](repeating: 255, count: w * h * 4)
        p1.bits.withUnsafeBytes { q1 in
            let b1 = q1.bindMemory(to: UInt8.self)
            (zwei?.bits ?? Data()).withUnsafeBytes { q2 in
                let b2 = q2.bindMemory(to: UInt8.self)
                for y in 0..<h {
                    let z1 = (y0 + y) * p1.bpl
                    let z2 = (y0 + y) * (zwei?.bpl ?? 0)
                    for x in 0..<w {
                        let sx = x0 + x
                        let m = UInt8(0x80) >> UInt8(sx & 7)
                        var k = b1[z1 + sx >> 3] & m != 0 ? 1 : 0
                        if zwei != nil, b2[z2 + sx >> 3] & m != 0 { k |= 2 }
                        if k == 0 { continue }
                        let o = (y * w + x) * 4
                        px[o] = farben[k][0]; px[o + 1] = farben[k][1]; px[o + 2] = farben[k][2]
                    }
                }
            }
        }
        return rgbBild(px, breite: w, hoehe: h, glatt: false)
    }

}
