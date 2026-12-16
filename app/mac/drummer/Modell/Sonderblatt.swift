import CoreGraphics
import CoreText
import Foundation

nonisolated enum Sonderblatt {
    enum Art: String, Codable, Sendable {
        case testseite, probeblatt, messblatt

        var name: String {
            switch self {
            case .testseite: String(localized: "Testseite")
            case .probeblatt: String(localized: "Probeblatt")
            case .messblatt: String(localized: "Messblatt")
            }
        }

        var rechnet: String {
            switch self {
            case .testseite: String(localized: "Rechne die Testseite …")
            case .probeblatt: String(localized: "Rechne das Probeblatt …")
            case .messblatt: String(localized: "Rechne das Messblatt …")
            }
        }
    }

    struct Rahmen: Sendable {
        let format: Papierformat
        let druck: Druckwahl
        let farbe: Farbauftrag
        let geraet: Geraetebestimmung
        let fuss: String
        let jobname: String
        let host: String
        let langcode: Int32
        var screens = rasterVerzeichnis()

        var aufloesung: Aufloesung { geraet.profil.rechenaufloesung }
        var eineKopie: Druckwahl {
            var d = druck
            d.kopien = 1
            d.zweifarbig = false
            return d
        }
    }

    struct Flaeche {
        let cg: CGContext
        let format: Papierformat
        let aufloesung: Aufloesung
        let breite, hoehe: Int
        let sx, sy: Double
        let bereich: CGRect

        init?(format f: Papierformat, aufloesung a: Aufloesung) {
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
            self.cg = cg
            format = f
            aufloesung = a
            breite = w
            hoehe = h
            self.sx = sx
            self.sy = sy
            self.bereich = bereich
        }

        func pixel() -> [UInt8]? {
            cg.flush()
            guard let daten = cg.data else { return nil }
            let zeile = cg.bytesPerRow
            let px = [UInt8](UnsafeBufferPointer(start: daten.assumingMemoryBound(to: UInt8.self), count: zeile * hoehe))
            return zeile == breite ? px : (0..<hoehe).flatMap { px[$0 * zeile ..< $0 * zeile + breite] }
        }

        func pt(x: Int, y: Int) -> CGPoint {
            CGPoint(x: format.randLinksPt + Double(x) / sx, y: format.randUntenPt + Double(hoehe - y) / sy)
        }

        func text(_ s: String, x: Double, y: Double, groesse: Double,
                  fett: Bool = false, grau: Double = 0, breite: Double? = nil) {
            let zeile = Sonderblatt.zeile(s, groesse: groesse, fett: fett)
            cg.saveGState()
            if let breite { cg.clip(to: CGRect(x: x, y: y - groesse, width: breite, height: groesse * 3)) }
            cg.setFillColor(gray: grau, alpha: 1)
            cg.textMatrix = .identity
            cg.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(zeile, cg)
            cg.restoreGState()
        }

        @discardableResult
        func absaetze(_ s: String, in r: CGRect, groesse: Double, fett: Bool = false) -> Double {
            let font = CTFontCreateWithName((fett ? "Helvetica-Bold" : "Helvetica") as CFString, groesse, nil)
            var abstand = groesse * 0.45
            let stil = withUnsafeMutablePointer(to: &abstand) { p -> CTParagraphStyle in
                var e = [CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: p)]
                return CTParagraphStyleCreate(&e, 1)
            }
            let attr = [kCTFontAttributeName: font, kCTParagraphStyleAttributeName: stil,
                        kCTForegroundColorFromContextAttributeName: true] as [CFString: Any]
            let setzer = CTFramesetterCreateWithAttributedString(
                CFAttributedStringCreate(nil, s as CFString, attr as CFDictionary))
            let hoch = CTFramesetterSuggestFrameSizeWithConstraints(setzer, CFRange(), nil, r.size, nil).height
            cg.saveGState()
            cg.setFillColor(gray: 0, alpha: 1)
            cg.textMatrix = .identity
            CTFrameDraw(CTFramesetterCreateFrame(setzer, CFRange(), CGPath(rect: r, transform: nil), nil), cg)
            cg.restoreGState()
            return hoch
        }
    }

    private static func zeile(_ s: String, groesse: Double, fett: Bool) -> CTLine {
        let font = CTFontCreateWithName((fett ? "Helvetica-Bold" : "Helvetica") as CFString, groesse, nil)
        let attr = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true] as [CFString: Any]
        return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, s as CFString, attr as CFDictionary))
    }

    static func textbreite(_ s: String, groesse: Double, fett: Bool = false) -> Double {
        CTLineGetTypographicBounds(zeile(s, groesse: groesse, fett: fett), nil, nil, nil)
    }

    static func fusszeile(datum: Date, drucker: String, dazu: [String] = []) -> String {
        ([datum.formatted(date: .numeric, time: .omitted), datum.formatted(date: .omitted, time: .shortened), drucker]
            + dazu).joined(separator: " · ")
    }

    static func drucker(erkennung: Geraeteprofil.Erkennung?, profil: Geraeteprofil) -> String {
        let name: String
        if case .erkannt(_, let mdl, _)? = erkennung { name = mdl } else { name = profil.name }
        return name.uppercased().hasPrefix("RISO") ? name : "RISO " + name
    }

    static func ausschnitt(_ pb: Punktbild, x x0: Int, y y0: Int, breite: Int, hoehe: Int) -> [UInt8] {
        var aus = [UInt8](repeating: 255, count: breite * hoehe)
        pb.bits.withUnsafeBytes { q in
            let b = q.bindMemory(to: UInt8.self)
            for y in max(0, -y0)..<max(0, -y0, min(hoehe, pb.zeilen - y0)) {
                for x in max(0, -x0)..<max(0, -x0, min(breite, pb.breite - x0)) {
                    let sx = x0 + x
                    if b[(y0 + y) * pb.bpl + (sx >> 3)] & (0x80 >> (sx & 7)) != 0 { aus[y * breite + x] = 0 }
                }
            }
        }
        return aus
    }

    static func einsetzen(_ teil: [UInt8], breite w: Int, in px: inout [UInt8], zeile: Int, x: Int, y: Int) {
        guard w > 0 else { return }
        for j in 0..<(teil.count / w) {
            let ziel = (y + j) * zeile + x
            px.replaceSubrange(ziel..<(ziel + w), with: teil[(j * w)..<((j + 1) * w)])
        }
    }

    static func flaechig(_ px: [UInt8], breite: Int, hoehe: Int, rahmen r: Rahmen,
                         abbrechen: @escaping () -> Bool, protokoll: Bool) throws -> (lauf: KernLauf, punkte: Punktbild) {
        let a = r.aufloesung
        let raster = Vorlage.flaechig.raster
        let o = riso_optionen.aus(raster: raster, druck: r.eineKopie, langcode: r.langcode, aufloesung: a, farbe: r.farbe)
        let lauf = try KernLauf(optionen: o, rasterdatei: raster.rasterdatei(a), jobname: r.jobname, host: r.host,
                                zeit: zeitstempel(), screens: r.screens, mitStrom: true, protokoll: protokoll)
        lauf.abbrechen = abbrechen
        let pb = try lauf.seite(Graubild(breite: breite, hoehe: hoehe, aufloesung: a, pixel: px), format: r.format)
        try lauf.ende()
        return (lauf, pb)
    }

    static func ergebnis(_ art: Art, lauf: KernLauf, punkte pb: Punktbild, seit t0: Date,
                         protokoll: Bool) -> Auftrag.Ergebnis {
        if protokoll {
            Protokoll.shared.schreib(.auftrag, String(
                format: "Strom: %d Byte (%@), %@, Deckung %.2f %%, zusammengesetzt mit %@, gerechnet in %.1f s",
                lauf.strom.count, Protokoll.mb(lauf.strom.count), art.rawValue.capitalized, pb.deckung,
                lauf.rastername, Date().timeIntervalSince(t0)))
            Protokoll.shared.schreib(.auftrag, "Strom zerlegt wie tools/rincdump.py, Bildzeilen zusammengefasst:")
            Protokoll.shared.schreib(.strom, StromZerlegung.zeilen(lauf.strom).joined(separator: "\n"))
        }
        return Auftrag.Ergebnis(strom: lauf.strom, deckung: [pb.deckung], trommeln: [pb.trommel], raster: art.name,
                                meldungen: lauf.meldungen.filter { $0.stufe >= 1 }.map(\.text))
    }
}
