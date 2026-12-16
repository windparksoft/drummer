import CoreGraphics
import Foundation

nonisolated enum RasterProbe {
    static let zeile: Double = 1
    static let zeilen = 96
    static let hoechstensMM = 250.0
    private static let luft = 2.0

    struct Bild: @unchecked Sendable {
        let bild: CGImage
        let aufloesung: Aufloesung
    }

    static func rechnen(_ r: Rasterwahl, spalten: Int, aufloesung a: Aufloesung) async -> Bild? {
        await withCheckedContinuation { fortsetzung in
            DispatchQueue.global(qos: .userInitiated).async {
                let b = try? bild(r, spalten: spalten, zeilen: zeilen, aufloesung: a)
                fortsetzung.resume(returning: b.map { Bild(bild: $0, aufloesung: a) })
            }
        }
    }

    static func spalten(breite: Double, aufloesung a: Aufloesung) -> Int {
        let jeSpalte = zeile * Double(a.y) / Double(a.x)
        let hoechstens = Int(hoechstensMM / 25.4 * Double(a.x))
        return min(hoechstens, max(0, Int((breite / jeSpalte).rounded(.down))))
    }

    static func bild(_ r: Rasterwahl, spalten: Int, zeilen: Int, aufloesung a: Aufloesung) throws -> CGImage {
        func mm(_ punkte: Int, _ dpi: Int) -> Double { Double(punkte) * 25.4 / Double(dpi) }
        let b = (mm(spalten, a.x) + 2 * luft + 10).rounded(.up)
        let l = (mm(zeilen, a.y) + 2 * luft + 10).rounded(.up)
        guard spalten > 0, zeilen > 0, let f = Papierformat.frei(breite: max(b, 10), laenge: max(l, 10)) else {
            throw KernFehler.kern("Probe: kein freies Maß für \(spalten) × \(zeilen) Punkte")
        }
        let (w, h) = f.rastermass(a)
        let x0 = Int((luft / 25.4 * Double(a.x)).rounded()), y0 = Int((luft / 25.4 * Double(a.y)).rounded())
        guard x0 + spalten <= w, y0 + zeilen <= h else {
            throw KernFehler.kern("Probe: \(spalten) × \(zeilen) Punkte passen nicht in \(w) × \(h)")
        }
        var px = [UInt8](repeating: 255, count: w * h)
        let m = motiv(spalten: spalten, zeilen: zeilen, aufloesung: a)
        for y in 0..<zeilen {
            let z = (y0 + y) * w + x0
            px.replaceSubrange(z..<(z + spalten), with: m[(y * spalten)..<((y + 1) * spalten)])
        }
        let o = riso_optionen.aus(raster: r, druck: Druckwahl(), langcode: 1, aufloesung: a)
        let lauf = try KernLauf(optionen: o, rasterdatei: r.rasterdatei(a), jobname: "", host: "", zeit: "",
                                screens: rasterVerzeichnis(), mitStrom: false)
        let pb = try lauf.seite(Graubild(breite: w, hoehe: h, aufloesung: a, pixel: px), format: f, vorschauNummer: 1)
        guard x0 + spalten <= pb.breite, y0 + zeilen <= pb.zeilen,
              let bild = Bildbau.ausschnitt(pb, nil, ink1: .schwarz, ink2: .schwarz,
                                            ausschnitt: CGRect(x: x0, y: y0, width: spalten, height: zeilen))
        else {
            throw KernFehler.kern("Probe: Punktbild \(pb.breite) × \(pb.zeilen) zu klein")
        }
        return bild
    }

    static func motiv(spalten: Int, zeilen: Int, aufloesung a: Aufloesung) -> [UInt8] {
        let h = Double(zeilen)
        let jeSpalte = Double(a.y) / Double(a.x)
        let kachel = min(1.3 * h, Double(spalten) * jeSpalte / 2)
        let radius = 0.39 * h, kx = 0.5 * h, ky = 0.45 * h
        let v0 = Int((kachel / jeSpalte).rounded(.up))
        let vn = Double(max(1, spalten - 1 - v0))
        var px = [UInt8](repeating: 255, count: spalten * zeilen)
        for y in 0..<zeilen {
            let py = Double(y) + 0.5
            for x in 0..<spalten {
                let ton: Double
                if x >= v0 {
                    ton = Double(x - v0) / vn
                } else {
                    let qx = (Double(x) + 0.5) * jeSpalte
                    let u = (qx - kx) / radius, v = (py - ky) / radius
                    let r2 = u * u + v * v
                    if r2 < 1 {
                        let z = (1 - r2).squareRoot()
                        let licht = max(0, -0.45 * u - 0.55 * v + 0.70 * z)
                        ton = 1 - (0.08 + 0.84 * pow(licht, 1.3))
                    } else {
                        let du = (qx - 0.80 * h) / (0.40 * h), dv = (py - 0.89 * h) / (0.09 * h)
                        let s = 0.5 * exp(-1.6 * (du * du + dv * dv))
                        ton = s > 0.03 ? s : 0
                    }
                }
                px[y * spalten + x] = UInt8(max(0, min(255, (255 * (1 - ton)).rounded())))
            }
        }
        return px
    }
}
