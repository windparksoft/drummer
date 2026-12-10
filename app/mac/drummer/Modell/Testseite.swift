import CoreGraphics
import CoreText
import Foundation

nonisolated enum Testseite {
    struct Feld: Sendable {
        let name: String
        let raster: Rasterwahl
    }

    static let formatPPD = "RA3"

    static func format(profil: Geraeteprofil) -> Papierformat? {
        profil.erlaubt(formatPPD) ? Papierformat.mit(ppd: formatPPD) : nil
    }

    static let spalten = 4

    static var felder: [Feld] {
        func gekoernt(_ v: Kornverfahren, _ korn: Int, _ k: Tonkurve = .foto) -> Rasterwahl {
            var r = Rasterwahl()
            r.kurve = k
            r.halbton = .gekoernt
            r.verfahren = v
            r.korn = korn
            return r
        }
        func form(_ f: Rasterform) -> Feld {
            var r = Rasterwahl()
            r.form = f
            return Feld(name: "\(f.name) · \(r.lpi) lpi · \(r.winkel)°", raster: r)
        }
        let foto = Vorlage.fotoGerastert.raster
        var text = Rasterwahl()
        text.kurve = .linie
        var smiley = Rasterwahl()
        smiley.form = .smiley
        smiley.smiley = .fein
        let fs = gekoernt(.floydSteinberg, 1)
        let verfahren = Kornverfahren.allCases.filter { $0 != .floydSteinberg }.map {
            let r = gekoernt($0, 1)
            return Feld(name: r.kornText, raster: r)
        }
        let koerner = [2, 3, 4].map {
            let r = gekoernt(.floydSteinberg, $0)
            return Feld(name: r.kornText, raster: r)
        }
        return [
            Feld(name: "\(String(localized: "Foto gerastert")) · \(foto.lpi) lpi · \(foto.winkel)°", raster: foto),
            Feld(name: "\(String(localized: "Text gerastert")) · \(text.winkel)°", raster: text),
            form(.superzelle),
            Feld(name: "\(String(localized: "Smiley")) · \(Smileygroesse.fein.name)", raster: smiley),
            form(.xm),
            form(.spekta),
            Feld(name: "\(String(localized: "Foto gekörnt")) · \(fs.kornText)", raster: fs),
            Feld(name: "\(String(localized: "Text gekörnt")) · \(fs.kornText)",
                 raster: gekoernt(.floydSteinberg, 1, .linie)),
        ] + verfahren + koerner + [
            Feld(name: Vorlage.flaechig.name, raster: Vorlage.flaechig.raster),
        ]
    }

    static func fusszeile(datum: Date, drucker: String) -> String {
        [datum.formatted(date: .numeric, time: .omitted), datum.formatted(date: .omitted, time: .shortened), drucker]
            .joined(separator: " · ")
    }

    static func drucker(erkennung: Geraeteprofil.Erkennung?, profil: Geraeteprofil) -> String {
        let name: String
        if case .erkannt(_, let mdl, _)? = erkennung { name = mdl } else { name = profil.name }
        return name.uppercased().hasPrefix("RISO") ? name : "RISO " + name
    }

    static func bild(format f: Papierformat, aufloesung a: Aufloesung,
                     fuss: String) -> (grau: Graubild, schnitte: [CGRect])? {
        let (w, h) = f.rastermass(a)
        guard let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        cg.setFillColor(gray: 1, alpha: 1)
        cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
        cg.interpolationQuality = .high
        cg.setShouldAntialias(false)
        cg.setShouldSmoothFonts(false)
        let sx = Double(a.x) / 72, sy = Double(a.y) / 72
        cg.scaleBy(x: sx, y: sy)
        cg.translateBy(x: -f.randLinksPt, y: -f.randUntenPt)

        let oben = f.randUntenPt + Double(h) / sy
        let bereich = CGRect(x: f.randLinksPt, y: oben - Double(f.bildZeilen) * 72 / Raster.ydpi,
                             width: Double(f.bildBreite) * 72 / Raster.xdpi,
                             height: Double(f.bildZeilen) * 72 / Raster.ydpi)
            .insetBy(dx: 4 * Raster.mm, dy: 4 * Raster.mm)
        guard bereich.width > 20, bereich.height > 20 else { return nil }

        let fs = min(7, max(4, bereich.width / 110))
        text(cg, fuss, x: bereich.minX, y: bereich.minY, groesse: fs)
        let gitter = CGRect(x: bereich.minX, y: bereich.minY + 2.6 * fs,
                            width: bereich.width, height: bereich.height - 2.6 * fs)

        let liste = felder
        let spalten = Self.spalten, reihen = (liste.count + spalten - 1) / spalten
        let gx = max(3 * Raster.mm, gitter.width * 0.035), gy = max(4 * Raster.mm, gitter.height * 0.03)
        let fw = (gitter.width - Double(spalten - 1) * gx) / Double(spalten)
        let fh = (gitter.height - Double(reihen - 1) * gy) / Double(reihen)
        let ls = min(9, max(4, fw / 24))
        let motive = Motive()
        var schnitte: [CGRect] = []
        for (i, feld) in liste.enumerated() {
            let s = i % spalten, r = i / spalten
            let x0 = gitter.minX + Double(s) * (fw + gx)
            let y1 = gitter.maxY - Double(r) * (fh + gy)
            text(cg, feld.name, x: x0, y: y1 - ls, groesse: ls, fett: true, breite: fw)
            let motiv = CGRect(x: x0, y: y1 - fh, width: fw, height: fh - 1.7 * ls)
            zeichnen(cg, motive, in: motiv)
            let rand = min(1.5 * Raster.mm, gx / 3, gy / 3)
            let aus = CGRect(x: motiv.minX - rand, y: motiv.minY - rand,
                             width: motiv.width + 2 * rand, height: motiv.height + rand + 0.3 * ls)
            let px0 = max(0, Int(((aus.minX - f.randLinksPt) * sx).rounded(.down)))
            let px1 = min(w, Int(((aus.maxX - f.randLinksPt) * sx).rounded(.up)))
            let py0 = max(0, Int((Double(h) - (aus.maxY - f.randUntenPt) * sy).rounded(.down)))
            let py1 = min(h, Int((Double(h) - (aus.minY - f.randUntenPt) * sy).rounded(.up)))
            schnitte.append(CGRect(x: px0, y: py0, width: max(0, px1 - px0), height: max(0, py1 - py0)))
        }
        cg.flush()
        guard let daten = cg.data else { return nil }
        let pixel = [UInt8](UnsafeBufferPointer(start: daten.assumingMemoryBound(to: UInt8.self),
                                                count: cg.bytesPerRow * h))
        let zeile = cg.bytesPerRow
        let dicht = zeile == w ? pixel : (0..<h).flatMap { pixel[$0 * zeile ..< $0 * zeile + w] }
        return (Graubild(breite: w, hoehe: h, aufloesung: a, pixel: dicht), schnitte)
    }

    private static func zeichnen(_ cg: CGContext, _ m: Motive, in r: CGRect) {
        cg.saveGState()
        cg.clip(to: r)
        let luft = r.height * 0.012
        let groessen = [6.0, 8.0, 11.0, 16.0]
        let zeilen = groessen.reduce(0) { $0 + $1 * 1.15 } + groessen[2] * 1.3
        let linien = 4 * 3.0 + 3 * luft
        var k = min(1, r.width / 150)
        if zeilen * k + linien > r.height * 0.4 { k = max(0.4, (r.height * 0.4 - linien) / zeilen) }
        let oben = r.height - zeilen * k - linien
        let anteile = 0.13 + 0.09 + 0.09 + 0.12
        let kante = min(oben * (1 - anteile) - 5 * luft, r.width * 0.42)
        let streifenHoehe = (oben - kante - 5 * luft) / anteile
        var y = r.maxY
        func streifen(_ anteil: Double) -> CGRect {
            let h = streifenHoehe * anteil
            y -= h
            defer { y -= luft }
            return CGRect(x: r.minX, y: y, width: r.width, height: h)
        }
        cg.draw(m.verlauf, in: streifen(0.13))
        cg.draw(m.lichter, in: streifen(0.09))
        cg.draw(m.tiefen, in: streifen(0.09))
        let st = streifen(0.12)
        let stufen = [5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95]
        let sw = st.width / Double(stufen.count)
        for (i, p) in stufen.enumerated() {
            cg.setFillColor(gray: 1 - Double(p) / 100, alpha: 1)
            cg.fill(CGRect(x: st.minX + Double(i) * sw, y: st.minY, width: sw, height: st.height))
        }
        y -= kante
        cg.draw(m.kugel, in: CGRect(x: r.minX, y: y, width: kante, height: kante))
        cg.draw(m.wolken, in: CGRect(x: r.minX + kante + luft * 2, y: y,
                                     width: r.width - kante - luft * 2, height: kante))
        y -= luft

        func probe(_ g: Double) -> String {
            let ganz = "Hamburgefonstiv 0123456789"
            return breite(ganz, groesse: g) <= r.width ? ganz : "Hamburgefonstiv 01234"
        }
        for g in groessen {
            y -= g * k * 1.15
            text(cg, probe(g * k), x: r.minX, y: y, groesse: g * k)
        }
        y -= groessen[2] * k * 1.3
        text(cg, probe(groessen[2] * k), x: r.minX, y: y, groesse: groessen[2] * k, grau: 0.5)

        y -= luft * 2
        cg.setStrokeColor(gray: 0, alpha: 1)
        for b in [0.1, 0.25, 0.5, 1.0] {
            y -= 3
            cg.setLineWidth(b)
            cg.move(to: CGPoint(x: r.minX, y: y))
            cg.addLine(to: CGPoint(x: r.maxX, y: y))
            cg.strokePath()
        }
        cg.restoreGState()
    }

    private static func breite(_ s: String, groesse: Double) -> Double {
        let font = CTFontCreateWithName("Helvetica" as CFString, groesse, nil)
        let attr = [kCTFontAttributeName: font] as [CFString: Any]
        let zeile = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attr as CFDictionary))
        return CTLineGetTypographicBounds(zeile, nil, nil, nil)
    }

    private static func text(_ cg: CGContext, _ s: String, x: Double, y: Double, groesse: Double,
                             fett: Bool = false, grau: Double = 0, breite: Double? = nil) {
        let font = CTFontCreateWithName((fett ? "Helvetica-Bold" : "Helvetica") as CFString, groesse, nil)
        let attr = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true] as [CFString: Any]
        let zeile = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attr as CFDictionary))
        cg.saveGState()
        if let breite { cg.clip(to: CGRect(x: x, y: y - groesse, width: breite, height: groesse * 3)) }
        cg.setFillColor(gray: grau, alpha: 1)
        cg.textMatrix = .identity
        cg.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(zeile, cg)
        cg.restoreGState()
    }

    private struct Motive {
        let verlauf, lichter, tiefen, kugel, wolken: CGImage

        init() {
            verlauf = Self.bild(1024, 1, Self.verlauf(0, 1))
            lichter = Self.bild(1024, 1, Self.verlauf(0, 0.25))
            tiefen = Self.bild(1024, 1, Self.verlauf(0.75, 1))
            kugel = Self.bild(320, 320, Self.kugel(320))
            wolken = Self.bild(480, 320, Self.wolken(480, 320))
        }

        static func verlauf(_ von: Double, _ bis: Double, n: Int = 1024) -> [UInt8] {
            (0..<n).map { i in UInt8((255 * (1 - (von + (bis - von) * Double(i) / Double(n - 1)))).rounded()) }
        }

        static func kugel(_ n: Int) -> [UInt8] {
            var aus = [UInt8](repeating: 0, count: n * n)
            for y in 0..<n {
                for x in 0..<n {
                    let u = (Double(x) + 0.5) / Double(n) * 2 - 1, v = (Double(y) + 0.5) / Double(n) * 2 - 1
                    let r2 = u * u + v * v
                    var g: Double
                    if r2 < 0.72 {
                        let z = (0.72 - r2).squareRoot()
                        let licht = max(0, (-0.45 * u - 0.55 * v + 0.70 * z) / 0.72.squareRoot())
                        g = 0.06 + 0.92 * pow(licht, 1.3)
                    } else {
                        g = 0.92 - 0.55 * (Double(y) / Double(n))
                        let d = hypot(u - 0.25, v - 0.80)
                        g -= 0.35 * exp(-(d * d) / 0.05)
                    }
                    aus[y * n + x] = UInt8(max(0, min(255, (255 * g).rounded())))
                }
            }
            return aus
        }

        static func wolken(_ w: Int, _ h: Int) -> [UInt8] {
            var aus = [UInt8](repeating: 0, count: w * h)
            for y in 0..<h {
                for x in 0..<w {
                    let u = Double(x) / Double(w), v = Double(y) / Double(h)
                    let g = 0.50 + 0.22 * sin(2 * .pi * (1.1 * u + 0.35 * v))
                        + 0.16 * sin(2 * .pi * (0.6 * v - 0.9 * u) + 1.3)
                        + 0.10 * sin(2 * .pi * (2.3 * u * v) + 0.4)
                    aus[y * w + x] = UInt8(max(0, min(255, (255 * g).rounded())))
                }
            }
            return aus
        }

        static func bild(_ w: Int, _ h: Int, _ px: [UInt8]) -> CGImage {
            let anbieter = CGDataProvider(data: Data(px) as CFData)!
            return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                           provider: anbieter, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        }
    }

    static func strom(format f: Papierformat, druck: Druckwahl, farbe: Farbauftrag, geraet: Geraetebestimmung,
                      fuss: String, jobname: String, host: String, langcode: Int32,
                      screens: String = rasterVerzeichnis(),
                      fortschritt: (Int, Int) -> Void = { _, _ in },
                      abbrechen: @escaping () -> Bool = { false },
                      punkte: ((Punktbild) throws -> Void)? = nil,
                      protokoll: Bool = false) throws -> Auftrag.Ergebnis {
        let t0 = Date()
        let a = geraet.profil.rechenaufloesung
        var d = druck
        d.kopien = 1
        d.zweifarbig = false
        let liste = felder
        let gesamt = liste.count + 1
        if protokoll {
            Protokoll.shared.schreib(.auftrag, "Testseite: Format \(f.name) (\(f.ppd)), Gerät \(geraet.profil.name), \(a), "
                                     + "\(liste.count) Felder, Fußzeile „\(fuss)“, Trommel: \(farbe.protokollText), "
                                     + "Dichte \(d.dichte), Tempo \(d.tempo), Ablauf \(d.ablauf)")
        }
        guard let (bild, schnitte) = bild(format: f, aufloesung: a, fuss: fuss) else {
            throw KernFehler.kern(String(localized: "Die Testseite passt nicht auf \(f.name)."))
        }
        var px = bild.pixel
        for (i, feld) in liste.enumerated() {
            if abbrechen() { throw KernFehler.abgebrochen }
            fortschritt(i, gesamt)
            let o = riso_optionen.aus(raster: feld.raster, druck: d, langcode: langcode, aufloesung: a, farbe: farbe)
            let lauf = try KernLauf(optionen: o, rasterdatei: feld.raster.rasterdatei(a), jobname: "", host: "", zeit: "",
                                    screens: screens, mitStrom: false)
            lauf.abbrechen = abbrechen
            let pb = try lauf.seite(bild, format: f, vorschauNummer: 1)
            einsetzen(pb, in: &px, breite: bild.breite, schnitt: schnitte[i])
            if protokoll {
                Protokoll.shared.schreib(.auftrag, String(format: "  Feld %d „%@“: Raster %@, Deckung %.2f %%",
                                                          i + 1, feld.name, lauf.rastername, pb.deckung))
            }
        }
        if abbrechen() { throw KernFehler.abgebrochen }
        fortschritt(liste.count, gesamt)
        let flaechig = Vorlage.flaechig.raster
        let o = riso_optionen.aus(raster: flaechig, druck: d, langcode: langcode, aufloesung: a, farbe: farbe)
        let lauf = try KernLauf(optionen: o, rasterdatei: flaechig.rasterdatei(a), jobname: jobname, host: host,
                                zeit: zeitstempel(), screens: screens, mitStrom: true, protokoll: protokoll)
        lauf.abbrechen = abbrechen
        let komposit = Graubild(breite: bild.breite, hoehe: bild.hoehe, aufloesung: a, pixel: px)
        let pb = try lauf.seite(komposit, format: f)
        try lauf.ende()
        for (i, s) in schnitte.enumerated() where !gleich(pb, px, breite: bild.breite, schnitt: s) {
            throw KernFehler.kern("Testseite: Feld \(i + 1) weicht nach dem Zusammensetzen ab")
        }
        try punkte?(pb)
        fortschritt(gesamt, gesamt)
        if protokoll {
            Protokoll.shared.schreib(.auftrag, String(
                format: "Strom: %d Byte (%@), Testseite, Deckung %.2f %%, Raster je Feld, zusammengesetzt mit %@, gerechnet in %.1f s",
                lauf.strom.count, Protokoll.mb(lauf.strom.count), pb.deckung, lauf.rastername, Date().timeIntervalSince(t0)))
            Protokoll.shared.schreib(.auftrag, "Strom zerlegt wie tools/rincdump.py, Bildzeilen zusammengefasst:")
            Protokoll.shared.schreib(.strom, StromZerlegung.zeilen(lauf.strom).joined(separator: "\n"))
        }
        return Auftrag.Ergebnis(strom: lauf.strom, deckung: [pb.deckung], trommeln: [pb.trommel],
                                raster: String(localized: "Testseite"),
                                meldungen: lauf.meldungen.filter { $0.stufe >= 1 }.map(\.text))
    }

    private static func einsetzen(_ pb: Punktbild, in px: inout [UInt8], breite: Int, schnitt s: CGRect) {
        pb.bits.withUnsafeBytes { q in
            let b = q.bindMemory(to: UInt8.self)
            for y in Int(s.minY)..<Int(s.maxY) {
                for x in Int(s.minX)..<Int(s.maxX) {
                    let tinte = y < pb.zeilen && x < pb.breite && b[y * pb.bpl + (x >> 3)] & (0x80 >> (x & 7)) != 0
                    px[y * breite + x] = tinte ? 0 : 255
                }
            }
        }
    }

    private static func gleich(_ pb: Punktbild, _ px: [UInt8], breite: Int, schnitt s: CGRect) -> Bool {
        pb.bits.withUnsafeBytes { q in
            let b = q.bindMemory(to: UInt8.self)
            for y in Int(s.minY)..<min(Int(s.maxY), pb.zeilen) {
                for x in Int(s.minX)..<min(Int(s.maxX), pb.breite) {
                    let tinte = b[y * pb.bpl + (x >> 3)] & (0x80 >> (x & 7)) != 0
                    if tinte != (px[y * breite + x] == 0) { return false }
                }
            }
            return true
        }
    }
}
