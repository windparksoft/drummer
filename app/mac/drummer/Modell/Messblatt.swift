import CoreGraphics
import Foundation

nonisolated enum Messblatt {
    static let werte = Array(stride(from: 10, through: 70, by: 5))
    static let spalten = 4, reihen = 4

    struct Muster: Sendable {
        let wert: Int
        let fx, fy: Int
        let luecken, linien: [Int]
        let aufloesung: Aufloesung

        var periode: Int { luecken.reduce(0, +) + linien.reduce(0, +) }

        func fein(_ s: Double) -> Double {
            let a = 25_400 / Double(aufloesung.x), b = 25_400 / Double(aufloesung.y)
            return min(1, (a + 2 * s) / (Double(fx) * a)) * min(1, (b + 2 * s) / (Double(fy) * b))
        }

        func grob(_ s: Double) -> Double {
            let b = 25_400 / Double(aufloesung.y)
            return 1 - luecken.reduce(0) { $0 + max(0, Double($1) * b - 2 * s) } / (Double(periode) * b)
        }

        var abweichung: (punkte: Double, um: Double) {
            let s = Double(wert), d = grob(s) - fein(s)
            let steigung = (fein(s + 0.5) - grob(s + 0.5)) - (fein(s - 0.5) - grob(s - 0.5))
            return (100 * d, d / steigung)
        }
    }

    private static let dichtBis = 35

    static func muster(_ wert: Int, _ a: Aufloesung) -> Muster {
        let dicht = wert <= dichtBis
        let quadratisch = a.x == a.y
        let fx = quadratisch ? (dicht ? 4 : 5) : (dicht ? 2 : 3)
        let fy = quadratisch ? (dicht ? 4 : 5) : (dicht ? 4 : 5)
        let b = 25_400 / Double(a.y)
        var beste: (fehler: Double, muster: Muster)?
        for n in 1...3 {
            for p in (20 * n)...(26 * n) {
                for w in (3 * n)..<p {
                    let l = p - w
                    guard Double(l / n) * b > 2 * Double(wert + 5) else { continue }
                    let linien = (0..<n).map { w / n + ($0 < w % n ? 1 : 0) }
                    let luecken = (0..<n).map { l / n + ($0 >= n - l % n ? 1 : 0) }
                    let m = Muster(wert: wert, fx: fx, fy: fy, luecken: luecken, linien: linien, aufloesung: a)
                    let f = abs(m.abweichung.punkte)
                    if beste == nil || f < beste!.fehler - 1e-9 { beste = (f, m) }
                }
            }
            if let b = beste, b.fehler < 0.1 { break }
        }
        return beste!.muster
    }

    struct Plan: Codable, Sendable {
        struct Feld: Codable, Sendable {
            let wert: Int
            let x, y, halbeBreite, hoehe: Int
            let fx, fy: Int
            let luecken, linien: [Int]
            let deckungFein, deckungGrob: Double
        }
        struct Block: Codable, Sendable {
            let waagrecht: Bool
            let px, um: Int
            let x, y, breite, hoehe: Int
            let lagen: [Int]
            let von, bis: Int
        }
        let xdpi, ydpi, breite, hoehe: Int
        var felder: [Feld] = []
        var bloecke: [Block] = []
    }

    static func bild(format f: Papierformat, aufloesung a: Aufloesung, fuss: String) -> (grau: Graubild, plan: Plan)? {
        guard let fl = Sonderblatt.Flaeche(format: f, aufloesung: a) else { return nil }
        func px(_ mm: Double) -> Int { Int((mm / 25.4 * Double(a.x)).rounded()) }
        func py(_ mm: Double) -> Int { Int((mm / 25.4 * Double(a.y)).rounded()) }
        let x0 = Int(((fl.bereich.minX - f.randLinksPt) * fl.sx).rounded(.up))
        let x1 = Int(((fl.bereich.maxX - f.randLinksPt) * fl.sx).rounded(.down))
        let y0 = Int((Double(fl.hoehe) - (fl.bereich.maxY - f.randUntenPt) * fl.sy).rounded(.up))
        let y1 = Int((Double(fl.hoehe) - (fl.bereich.minY - f.randUntenPt) * fl.sy).rounded(.down))

        let fs = 7.0
        fl.text(fuss, x: fl.bereich.minX, y: fl.bereich.minY, groesse: fs)
        let luftX = px(7), luftY = py(6), fussHoehe = py(6), schrift = py(8)
        let zb = (x1 - x0 - (spalten - 1) * luftX) / spalten
        let zh = (y1 - y0 - fussHoehe - (reihen - 1) * luftY) / reihen
        let einheit = a.x == a.y ? 20 : 6
        let halb = zb / 2 / einheit * einheit
        let fh = zh - schrift
        guard halb * 2 >= px(30), fh >= py(40) else { return nil }

        func zelle(_ i: Int) -> (x: Int, y: Int) {
            (x0 + i % spalten * (zb + luftX), y0 + i / spalten * (zh + luftY))
        }
        func unter(_ s: String, xm: Int, yo: Int, groesse: Double, fett: Bool = false) {
            let p = fl.pt(x: xm, y: yo)
            fl.text(s, x: p.x - Sonderblatt.textbreite(s, groesse: groesse, fett: fett) / 2,
                    y: p.y - groesse * 1.05, groesse: groesse, fett: fett)
        }

        var plan = Plan(xdpi: a.x, ydpi: a.y, breite: fl.breite, hoehe: fl.hoehe)
        for (i, wert) in werte.enumerated() {
            let z = zelle(i), m = muster(wert, a)
            plan.felder.append(.init(wert: wert, x: z.x + (zb - 2 * halb) / 2, y: z.y, halbeBreite: halb, hoehe: fh,
                                     fx: m.fx, fy: m.fy, luecken: m.luecken, linien: m.linien,
                                     deckungFein: m.fein(Double(wert)), deckungGrob: m.grob(Double(wert))))
            unter("\(wert) µm", xm: z.x + zb / 2, yo: z.y + fh + py(1.2), groesse: 15, fett: true)
        }

        func um(_ px: Int, _ dpi: Int) -> Int { Int((Double(px) * 25_400 / Double(dpi)).rounded()) }
        let w = zelle(werte.count), s = zelle(werte.count + 1)
        let luft = 3.0, n = 4
        let bh = (fh - (n - 1) * py(luft)) / n, bb = zb - px(15)
        for k in 1...n {
            let y = w.y + (k - 1) * (bh + py(luft))
            let lagen = (-1...1).map { y + bh / 2 + $0 * py(4.5) - k / 2 }
            plan.bloecke.append(.init(waagrecht: true, px: k, um: um(k, a.y), x: w.x, y: y, breite: bb, hoehe: bh,
                                      lagen: lagen, von: w.x + px(2), bis: w.x + bb - px(2)))
            let p = fl.pt(x: w.x + bb + px(1.5), y: y + bh / 2)
            fl.text("\(um(k, a.y)) µm", x: p.x, y: p.y - 3, groesse: 8.5)
        }
        let sb = (zb - (n - 1) * px(luft)) / n, sh = fh - py(5)
        for k in 1...n {
            let x = s.x + (k - 1) * (sb + px(luft))
            let lagen = (-1...1).map { x + sb / 2 + $0 * px(3.5) - k / 2 }
            plan.bloecke.append(.init(waagrecht: false, px: k, um: um(k, a.x), x: x, y: s.y, breite: sb, hoehe: sh,
                                      lagen: lagen, von: s.y + py(2), bis: s.y + sh - py(2)))
            unter("\(um(k, a.x)) µm", xm: x + sb / 2, yo: s.y + sh + py(0.8), groesse: 8.5)
        }
        unter(String(localized: "Weiße Linien, waagrecht"), xm: w.x + zb / 2, yo: w.y + fh + py(1.6), groesse: 9, fett: true)
        unter(String(localized: "Weiße Linien, senkrecht"), xm: s.x + zb / 2, yo: s.y + fh + py(1.6), groesse: 9, fett: true)

        let t = zelle(werte.count + 2)
        let o = fl.pt(x: t.x, y: t.y), u = fl.pt(x: t.x + zb, y: t.y + zh)
        let kopf = fl.absaetze(String(localized: "Farbzulauf messen"),
                               in: CGRect(x: o.x, y: u.y, width: u.x - o.x, height: o.y - u.y), groesse: 14, fett: true)
        fl.absaetze(anleitung, in: CGRect(x: o.x, y: u.y, width: u.x - o.x, height: o.y - u.y - kopf - 5), groesse: 9.5)

        guard var bild = fl.pixel() else { return nil }
        zeichnen(plan, in: &bild)
        return (Graubild(breite: fl.breite, hoehe: fl.hoehe, aufloesung: a, pixel: bild), plan)
    }

    static var anleitung: String {
        [String(localized: "Nach etwa 20 Kopien ablesen, bei Tageslicht und aus rund zwei Metern."),
         String(localized: "Links im Feld liegen feine Punkte, rechts dicke Linien. Ist links dunkler, läuft die Farbe weiter, als unter dem Feld steht; ist links heller, weniger weit. Wo die Grenze verschwindet, steht der Wert. Verschwindet sie zwischen zwei Feldern, gilt die Mitte."),
         String(localized: "Eintragen in drummer unter Einstellungen → Allgemein → Experimentell."),
         String(localized: "Gegenprobe mit den weißen Linien: Eine Linie ist zu, sobald der Zulauf halb so breit ist wie sie."),
         String(localized: "Der Wert gilt für diese Farbe, Dichte und Papiersorte."),
        ].joined(separator: "\n")
    }

    private static func zeichnen(_ plan: Plan, in bild: inout [UInt8]) {
        let zeile = plan.breite
        for f in plan.felder {
            let ax = (f.fx - 1) / 2, ay = (f.fy - 1) / 2
            let wechsel = zip(f.luecken, f.linien).flatMap { Array(repeating: false, count: $0) + Array(repeating: true, count: $1) }
            let versatz = f.luecken[0] / 2
            for y in 0..<f.hoehe {
                let z = (f.y + y) * zeile
                if y % f.fy == ay {
                    for x in stride(from: ax, to: f.halbeBreite, by: f.fx) { bild[z + f.x + x] = 0 }
                }
                if wechsel[(y + versatz) % wechsel.count] {
                    for x in 0..<f.halbeBreite { bild[z + f.x + f.halbeBreite + x] = 0 }
                }
            }
        }
        for b in plan.bloecke {
            for y in b.y..<(b.y + b.hoehe) {
                for x in b.x..<(b.x + b.breite) {
                    let quer = b.waagrecht ? y : x, laengs = b.waagrecht ? x : y
                    let weiss = laengs >= b.von && laengs < b.bis && b.lagen.contains { quer >= $0 && quer < $0 + b.px }
                    if !weiss { bild[y * zeile + x] = 0 }
                }
            }
        }
    }

    static func fusszeile(datum: Date, drucker: String, farbe: Farbauftrag, dichte: Int) -> String {
        Sonderblatt.fusszeile(datum: datum, drucker: drucker, dazu: [
            farbe.ink.name,
            dichte == 0 ? String(localized: "Dichte wie am Gerät") : String(localized: "Dichte \(dichte)"),
        ])
    }

    static func strom(_ r: Sonderblatt.Rahmen,
                      fortschritt: (Int, Int) -> Void = { _, _ in },
                      abbrechen: @escaping () -> Bool = { false },
                      punkte: ((Punktbild) throws -> Void)? = nil,
                      plan: ((Plan) throws -> Void)? = nil,
                      protokoll: Bool = false) throws -> Auftrag.Ergebnis {
        let t0 = Date()
        fortschritt(0, 1)
        guard let (bild, p) = bild(format: r.format, aufloesung: r.aufloesung, fuss: r.fuss) else {
            throw KernFehler.kern(String(localized: "Das Messblatt passt nicht auf \(r.format.name)."))
        }
        if protokoll {
            let d = r.eineKopie
            Protokoll.shared.schreib(.auftrag, "Messblatt: Format \(r.format.name) (\(r.format.ppd)), Gerät \(r.geraet.profil.name), "
                                     + "\(r.aufloesung), \(p.felder.count) Felder \(werte.first!) bis \(werte.last!) µm, Fußzeile „\(r.fuss)“, "
                                     + "Trommel: \(r.farbe.protokollText), Dichte \(d.dichte), Tempo \(d.tempo), Ablauf \(d.ablauf)")
        }
        let (lauf, pb) = try Sonderblatt.flaechig(bild.pixel, breite: bild.breite, hoehe: bild.hoehe, rahmen: r,
                                                  abbrechen: abbrechen, protokoll: protokoll)
        let ist = Sonderblatt.ausschnitt(pb, x: 0, y: 0, breite: pb.breite, hoehe: pb.zeilen)
        for y in 0..<pb.zeilen {
            guard ist[(y * pb.breite)..<((y + 1) * pb.breite)]
                .elementsEqual(bild.pixel[(y * bild.breite)..<(y * bild.breite + pb.breite)]) else {
                throw KernFehler.kern("Messblatt: Zeile \(y) weicht vom geplanten Muster ab")
            }
        }
        try punkte?(pb)
        try plan?(p)
        fortschritt(1, 1)
        return Sonderblatt.ergebnis(.messblatt, lauf: lauf, punkte: pb, seit: t0, protokoll: protokoll)
    }
}
