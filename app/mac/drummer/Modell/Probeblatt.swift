import CoreGraphics
import Foundation

nonisolated enum Probeblatt {
    static let anzahl = 6

    static func vorbelegt(aktuell r: Rasterwahl) -> [Rasterwahl] {
        var basis = Rasterwahl()
        basis.kurve = r.kurve
        basis.winkel = r.winkel
        basis.winkel2 = r.winkel2
        basis.zulauf = r.zulauf
        func mit(_ aendern: (inout Rasterwahl) -> Void) -> Rasterwahl {
            var n = basis
            aendern(&n)
            return n
        }
        func gekoernt(_ v: Kornverfahren, _ korn: Int = 1, zeichnung: Int = 0) -> Rasterwahl {
            mit { $0.halbton = .gekoernt; $0.verfahren = v; $0.korn = korn; $0.zeichnung = zeichnung }
        }
        let andere = [
            mit { $0.lpi = 71 },
            mit { $0.form = .superzelle; $0.lpi = 106 },
            gekoernt(.floydSteinberg),
            gekoernt(.zulauf),
            gekoernt(.zulauf, zeichnung: 50),
            gekoernt(.stucki, 2),
        ].filter { $0.punktgleich != r.punktgleich }
        return [r] + andere.prefix(anzahl - 1)
    }

    static func name(_ r: Rasterwahl, trommel: Int = 1) -> String {
        let v = Rasterwahl()
        var t: [String] = []
        switch r.halbton {
        case .gerastert:
            t.append(r.form.name)
            if r.smileyWirkt { t.append(r.smiley.name) }
            if r.lpiWirkt { t.append("\(r.lpi) lpi") }
            if r.winkelWirkt { t.append("\(trommel == 2 ? r.winkel2 : r.winkel)°") }
        case .gekoernt:
            t.append(r.kornText)
            if r.rauschenWirkt && r.rauschen != v.rauschen { t.append(String(localized: "Rauschen \(r.rauschen) %")) }
            if r.zulauf != v.zulauf { t.append(String(localized: "Zulauf \(r.zulauf) µm")) }
            if r.zeichnung != 0 { t.append(String(localized: "Zeichnung \(r.zeichnung) %")) }
        case .flaechig:
            t.append(r.halbton.name)
        }
        t.append(r.kurve.name)
        return t.joined(separator: " · ")
    }

    struct Anordnung: Sendable {
        let format: Papierformat
        let aufloesung: Aufloesung
        let drehung: Int
        let spalten, reihen: Int
        let breite, hoehe: Int
        let ecken: [(x: Int, y: Int)]
        fileprivate let felder: [CGRect]
        fileprivate let aufsBlatt: CGAffineTransform
        fileprivate let fuss: CGPoint
        fileprivate let schrift: Double

        var mm: CGSize {
            let b = Double(breite) * 25.4 / Double(aufloesung.x), h = Double(hoehe) * 25.4 / Double(aufloesung.y)
            return drehung % 180 != 0 ? CGSize(width: h, height: b) : CGSize(width: b, height: h)
        }

        func ausschnitt(mitte m: CGPoint, punkte pb: Punktbild) -> (x: Int, y: Int) {
            let x = Int((m.x / 25.4 * Double(aufloesung.x)).rounded()) - pb.xoff - breite / 2
            let y = Int((m.y / 25.4 * Double(aufloesung.y)).rounded()) - pb.yoff - hoehe / 2
            return (min(max(0, x), max(0, pb.breite - breite)), min(max(0, y), max(0, pb.zeilen - hoehe)))
        }

        func mitte(x: Int, y: Int, punkte pb: Punktbild) -> CGPoint {
            CGPoint(x: Double(x + breite / 2 + pb.xoff) * 25.4 / Double(aufloesung.x),
                    y: Double(y + hoehe / 2 + pb.yoff) * 25.4 / Double(aufloesung.y))
        }
    }

    static func anordnung(format f: Papierformat, aufloesung a: Aufloesung, drehung: Int) -> Anordnung? {
        guard let bereich = druckbereich(f, a) else { return nil }
        let quer = drehung % 180 != 0
        let g0 = quer ? CGSize(width: f.laengePt, height: f.breitePt) : CGSize(width: f.breitePt, height: f.laengePt)
        let t = switch drehung {
        case 90: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: g0.width)
        case 180: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: g0.width, ty: g0.height)
        case 270: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: g0.height, ty: 0)
        default: CGAffineTransform.identity
        }
        let b = bereich.applying(t.inverted())
        let spalten = g0.width > g0.height ? 3 : 2, reihen = anzahl / spalten
        let fs = min(7, max(4, b.width / 110))
        let gx = max(3 * Raster.mm, b.width * 0.02), gy = max(2 * Raster.mm, b.height * 0.012)
        let gitter = CGRect(x: b.minX, y: b.minY + 2.2 * fs, width: b.width, height: b.height - 2.2 * fs)
        let fw = (gitter.width - Double(spalten - 1) * gx) / Double(spalten)
        let ls = min(10, max(5, fw / 26))
        let zh = (gitter.height - Double(reihen - 1) * gy) / Double(reihen)
        let fh = zh - 1.6 * ls
        guard fw >= 15 * Raster.mm, fh >= 15 * Raster.mm else { return nil }
        let sx = Double(a.x) / 72, sy = Double(a.y) / 72
        let breite = Int(((quer ? fh : fw) * sx).rounded(.down)), hoehe = Int(((quer ? fw : fh) * sy).rounded(.down))
        let h = Double(f.rastermass(a).hoehe)
        var felder: [CGRect] = [], ecken: [(Int, Int)] = []
        for i in 0..<anzahl {
            let r = CGRect(x: gitter.minX + Double(i % spalten) * (fw + gx),
                           y: gitter.maxY - Double(i / spalten) * (zh + gy) - zh, width: fw, height: fh)
            let q = r.applying(t)
            felder.append(r)
            ecken.append((Int(((q.minX - f.randLinksPt) * sx).rounded()), Int((h - (q.maxY - f.randUntenPt) * sy).rounded())))
        }
        return Anordnung(format: f, aufloesung: a, drehung: drehung, spalten: spalten, reihen: reihen,
                         breite: breite, hoehe: hoehe, ecken: ecken, felder: felder, aufsBlatt: t,
                         fuss: CGPoint(x: b.minX, y: b.minY), schrift: ls)
    }

    private static func druckbereich(_ f: Papierformat, _ a: Aufloesung) -> CGRect? {
        let oben = f.randUntenPt + Double(f.rastermass(a).hoehe) * 72 / Double(a.y)
        let hoch = Double(f.bildZeilen) * 72 / Raster.ydpi
        let r = CGRect(x: f.randLinksPt, y: oben - hoch, width: Double(f.bildBreite) * 72 / Raster.xdpi, height: hoch)
        let innen = r.insetBy(dx: 4 * Raster.mm, dy: 4 * Raster.mm)
        return innen.isNull || innen.width <= 20 || innen.height <= 20 ? nil : innen
    }

    struct Auswahl: Sendable {
        let felder: [Rasterwahl]
        let mitte: CGPoint
        let drehung: Int
        let position: Int
        let seitenfarbe: Farbauftrag

        var winkeltrommel: Int { seitenfarbe.zweifarbig && position % 2 == 0 ? 2 : 1 }
    }

    static func blattfarbe(_ f: Farbauftrag, druck: Druckwahl, position: Int) -> (farbe: Farbauftrag, druck: Druckwahl) {
        guard f.zweifarbig else { return (f, druck) }
        let t = position % 2 == 0 ? 2 : 1
        var d = druck
        d.dichte = t == 2 ? druck.dichte2 : druck.dichte
        d.zweifarbig = false
        return (Farbauftrag(trommel: t, ink: f.ink(trommel: t)), d)
    }

    struct Plan: Codable, Sendable {
        struct Feld: Codable, Sendable {
            let name: String
            let x, y: Int
            let raster: Rasterwahl
        }
        let breite, hoehe: Int
        let ausschnittX, ausschnittY: Int
        let felder: [Feld]
    }

    static func strom(_ r: Sonderblatt.Rahmen, grau: Graubild, auswahl w: Auswahl,
                      fortschritt: (Int, Int) -> Void = { _, _ in },
                      abbrechen: @escaping () -> Bool = { false },
                      punkte: ((Punktbild) throws -> Void)? = nil,
                      plan: ((Plan) throws -> Void)? = nil,
                      protokoll: Bool = false) throws -> Auftrag.Ergebnis {
        let t0 = Date()
        let a = r.aufloesung, f = r.format
        guard let an = anordnung(format: f, aufloesung: a, drehung: w.drehung),
              let fl = Sonderblatt.Flaeche(format: f, aufloesung: a) else {
            throw KernFehler.kern(String(localized: "Auf \(f.name) ist kein Platz für sechs Felder."))
        }
        let namen = w.felder.map { name($0, trommel: w.winkeltrommel) }
        if protokoll {
            let d = r.eineKopie
            Protokoll.shared.schreib(.auftrag, "Probeblatt: Format \(f.name) (\(f.ppd)), Gerät \(r.geraet.profil.name), \(a), "
                                     + String(format: "Ausschnitt %.0f × %.0f mm, ", an.mm.width, an.mm.height)
                                     + "\(an.spalten) × \(an.reihen) Felder, Fußzeile „\(r.fuss)“, Trommel: \(r.farbe.protokollText), "
                                     + "Dichte \(d.dichte), Tempo \(d.tempo), Ablauf \(d.ablauf)")
        }
        let gesamt = w.felder.count + 1

        fl.cg.saveGState()
        fl.cg.concatenate(an.aufsBlatt)
        fl.text(r.fuss, x: an.fuss.x, y: an.fuss.y, groesse: min(7, an.schrift))
        for (i, feld) in an.felder.enumerated() where i < namen.count {
            let nr = "\(i + 1)", luft = an.schrift * 0.6
            let x = feld.minX + Sonderblatt.textbreite(nr, groesse: an.schrift * 1.2, fett: true) + luft
            let voll = Sonderblatt.textbreite(namen[i], groesse: an.schrift)
            let passend = an.schrift * min(1, (feld.maxX - x) / max(1, voll))
            let y = feld.maxY + an.schrift * 0.45
            fl.text(nr, x: feld.minX, y: y, groesse: an.schrift * 1.2, fett: true)
            fl.text(namen[i], x: x, y: y, groesse: passend)
        }
        fl.cg.restoreGState()
        guard var px = fl.pixel() else { throw KernFehler.rastern(0) }

        var teile: [[UInt8]] = []
        var ort = (x: 0, y: 0)
        for (i, raster) in w.felder.enumerated() {
            if abbrechen() { throw KernFehler.abgebrochen }
            fortschritt(i, gesamt)
            let pb = try Auftrag.vorschau(grau: grau, format: f, raster: raster, farbe: w.seitenfarbe,
                                          position: w.position, screens: r.screens, abbrechen: abbrechen)
            ort = an.ausschnitt(mitte: w.mitte, punkte: pb)
            let teil = Sonderblatt.ausschnitt(pb, x: ort.x, y: ort.y, breite: an.breite, hoehe: an.hoehe)
            Sonderblatt.einsetzen(teil, breite: an.breite, in: &px, zeile: fl.breite, x: an.ecken[i].x, y: an.ecken[i].y)
            teile.append(teil)
            if protokoll {
                let tinte = teil.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
                Protokoll.shared.schreib(.auftrag, String(format: "  Feld %d „%@“: Deckung im Ausschnitt %.2f %%",
                                                          i + 1, namen[i], 100 * Double(tinte) / Double(max(1, teil.count))))
            }
        }
        if abbrechen() { throw KernFehler.abgebrochen }
        fortschritt(w.felder.count, gesamt)
        let (lauf, pb) = try Sonderblatt.flaechig(px, breite: fl.breite, hoehe: fl.hoehe, rahmen: r,
                                                  abbrechen: abbrechen, protokoll: protokoll)
        for (i, e) in an.ecken.enumerated() where i < teile.count {
            guard Sonderblatt.ausschnitt(pb, x: e.x, y: e.y, breite: an.breite, hoehe: an.hoehe) == teile[i] else {
                throw KernFehler.kern("Probeblatt: Feld \(i + 1) weicht nach dem Zusammensetzen ab")
            }
        }
        try punkte?(pb)
        try plan?(Plan(breite: an.breite, hoehe: an.hoehe, ausschnittX: ort.x, ausschnittY: ort.y,
                       felder: w.felder.indices.map { .init(name: namen[$0], x: an.ecken[$0].x, y: an.ecken[$0].y,
                                                            raster: w.felder[$0]) }))
        fortschritt(gesamt, gesamt)
        return Sonderblatt.ergebnis(.probeblatt, lauf: lauf, punkte: pb, seit: t0, protokoll: protokoll)
    }
}

nonisolated struct LetztesProbeblatt: Codable, Hashable, Sendable {
    var zeit: Date
    var geraet: String
    var spalten: Int
    var trommel = 1
    var felder: [Rasterwahl]

    static let schluessel = "letztesProbeblatt"

    static func geladen() -> LetztesProbeblatt? {
        guard !Einstellungssatz.nurImSpeicher, let d = UserDefaults.standard.data(forKey: schluessel),
              var p = try? JSONDecoder().decode(LetztesProbeblatt.self, from: d),
              !p.felder.isEmpty, (1...Probeblatt.anzahl).contains(p.spalten) else { return nil }
        p.felder = p.felder.map(\.geprueft)
        return p
    }

    func sichern() {
        if Einstellungssatz.nurImSpeicher { return }
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.schluessel) }
    }
}
