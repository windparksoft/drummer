import CoreGraphics
import Foundation

nonisolated struct Auftrag: @unchecked Sendable {
    let dokument: CGPDFDocument
    let seiten: [Int]
    let format: Papierformat
    let layout: Layout
    let raster: Rasterwahl
    let druck: Druckwahl
    let geraet: Geraetebestimmung
    var rasterdatei: String? = nil
    var rasterdatei2: String? = nil
    var farbe: Farbauftrag = .vorgabe
    var trommel1Leer = false
    var wahlen: [Auszugwahl?]? = nil
    var auszuege: Auszugdokument? = nil
    var analyse: Farbanalyse? = nil
    let jobname: String
    let host: String
    let langcode: Int32

    static func automatischesFormat(_ doc: CGPDFDocument, seite: Int, layout: Layout,
                                    profil: Geraeteprofil) -> (format: Papierformat, genau: Bool)? {
        guard let p = doc.page(at: seite) else { return nil }
        let formate = profil.formate
        let g = Raster.gedrehteGroesse(p, drehung: layout.automatischDrehen ? 0 : layout.drehung)
        if layout.nutzen.einfach { return Papierformat.zurSeite(g, aus: formate) }
        let gitter = Raster.gittergroesse(seite: g, nutzen: layout.nutzen)
        if let f = Papierformat.zurSeite(gitter, aus: formate) { return f }
        let quer = gitter.width > gitter.height
        return formate
            .filter { ($0.breite100 > $0.laenge100) == quer }
            .max { $0.breite100 * $0.laenge100 < $1.breite100 * $1.laenge100 }
            .map { ($0, false) }
    }

    static func blaetter(_ seiten: [Int]) -> [[Int]] {
        stride(from: 0, to: seiten.count, by: 2).map { Array(seiten[$0..<min($0 + 2, seiten.count)]) }
    }

    static func rasterdateien(raster: Rasterwahl, aufloesung: Aufloesung, farbe: Farbauftrag,
                              rasterdatei: String?, rasterdatei2: String?) -> (String?, String?) {
        let eins = rasterdatei ?? raster.rasterdatei(aufloesung)
        guard farbe.zweifarbig else { return (eins, nil) }
        return (eins, rasterdatei2 ?? (rasterdatei != nil ? nil : raster.rasterdatei(aufloesung, trommel: 2)))
    }

    struct Ergebnis: Sendable {
        let strom: Data
        let deckung: [Double]
        let trommeln: [Int]
        let raster: String
        let meldungen: [String]
    }

    private var leer1: Bool { trommel1Leer && farbe.zweifarbig && !seiten.isEmpty }

    func strom(screens: String = rasterVerzeichnis(),
               fortschritt: (Int, Int) -> Void = { _, _ in },
               abbrechen: @escaping () -> Bool = { false },
               punkte: ((Punktbild) throws -> Void)? = nil,
               protokoll: Bool = false) throws -> Ergebnis {
        let t0 = Date()
        let aufloesung = geraet.profil.rechenaufloesung
        let o = riso_optionen.aus(raster: raster, druck: druck, langcode: langcode, aufloesung: aufloesung,
                                  farbe: farbe)
        if protokoll { Protokoll.shared.schreib(.auftrag, beschreibung(o)) }
        let (r1, r2) = Self.rasterdateien(raster: raster, aufloesung: aufloesung, farbe: farbe,
                                          rasterdatei: rasterdatei, rasterdatei2: rasterdatei2)
        let lauf = try KernLauf(optionen: o, rasterdatei: r1, rasterdatei2: r2,
                                jobname: jobname, host: host, zeit: zeitstempel(),
                                screens: screens, mitStrom: true, protokoll: protokoll)
        lauf.abbrechen = abbrechen
        if protokoll {
            Protokoll.shared.schreib(.auftrag, farbe.zweifarbig
                ? "Raster: Trommel 1 \(lauf.rastername), Trommel 2 \(lauf.rastername2)"
                : "Raster: \(lauf.rastername)")
        }
        var deckung: [Double] = []
        var trommeln: [Int] = []
        let versatz = leer1 ? 1 : 0
        let quelle = Seitenquelle(dokument: dokument, auszuege: auszuege, analyse: analyse)
        if protokoll, let analyse { Protokoll.shared.schreib(.auftrag, analyse.protokollText) }
        for (i, nr) in seiten.enumerated() {
            if abbrechen() { throw KernFehler.abgebrochen }
            fortschritt(i, seiten.count)
            let wahl = wahlen.flatMap { $0.indices.contains(i) ? $0[i] : nil }
            guard let p = dokument.page(at: nr) else { throw KernFehler.rastern(nr) }
            if let wahl, wahl.leer {
                let (w, h) = format.rastermass(aufloesung)
                let weiss = Graubild(breite: w, hoehe: h, aufloesung: aufloesung,
                                     pixel: [UInt8](repeating: 255, count: w * h))
                if protokoll {
                    Protokoll.shared.schreib(.auftrag, "Seite \(i + 1) von \(seiten.count) (PDF-Seite \(nr))"
                        + (farbe.zweifarbig ? ", Blatt \((i + versatz) / 2 + 1), Trommel \((i + versatz) % 2 + 1)" : "")
                        + ": keine Farbe dafür, leerer Master")
                }
                try lauf.leererAuszug(weiss, format: format)
                deckung.append(0)
                trommeln.append(farbe.zweifarbig ? (i + versatz) % 2 + 1 : farbe.trommel)
                continue
            }
            let grau = try quelle.grau(nr, wahl: wahl, format: format, layout: layout, aufloesung: aufloesung)
            if protokoll {
                let (l, g) = Raster.wirksam(p, format: format, layout: layout)
                let a = Raster.anordnung(seite: g, format: format, layout: l)
                Protokoll.shared.schreib(.auftrag, String(
                    format: "Seite %d von %d (PDF-Seite %d): %.1f × %.1f pt nach Drehung um %d°%@, Maßstab %.2f %%, %d Nutzen, Format %@ (%@, %d × %d mm)",
                    i + 1, seiten.count, nr, g.width, g.height, l.drehung, layout.automatischDrehen ? " (automatisch)" : "",
                    a.massstab * 100, a.lagen.count,
                    format.name, format.ppd, format.mmBreite, format.mmLaenge)
                    + (farbe.zweifarbig ? ", Blatt \((i + versatz) / 2 + 1), Trommel \((i + versatz) % 2 + 1)" : "")
                    + (wahl.map { ", Auszug: \($0.protokollText)"
                        + (quelle.ueberCoreGraphics(nr, $0) ? " (über CoreGraphics)" : " (über MuPDF)") } ?? ""))
            }
            if i == 0 && leer1 {
                if protokoll { Protokoll.shared.schreib(.auftrag, "Blatt 1, Trommel 1: leerer Master") }
                try lauf.leererAuszug(grau, format: format)
            }
            let pb = try lauf.seite(grau, format: format)
            if protokoll {
                Protokoll.shared.schreib(.auftrag, String(format: "  Deckung %.2f %%, Strom bisher %d Byte", pb.deckung, lauf.strom.count))
            }
            deckung.append(pb.deckung)
            trommeln.append(pb.trommel)
            try punkte?(pb)
        }
        try lauf.ende()
        fortschritt(seiten.count, seiten.count)
        if protokoll {
            if farbe.zweifarbig {
                let stellen = seiten.count + versatz
                let b = (stellen + 1) / 2
                Protokoll.shared.schreib(.auftrag, String(
                    format: "Strom: %d Byte (%@), %d Seite%@ auf %d Blatt, je Blatt 2 Auszüge (Trommel 1 Farbcode %d, Raster %@; Trommel 2 Farbcode %d, Raster %@)%@, Profil %@, %@, gerechnet in %.1f s",
                    lauf.strom.count, Protokoll.mb(lauf.strom.count), seiten.count, seiten.count == 1 ? "" : "n", b,
                    farbe.ink.code, lauf.rastername, farbe.ink2.code, lauf.rastername2,
                    (leer1 ? ", auf Blatt 1 Trommel 1 leer" : "")
                        + (stellen % 2 == 1 ? ", auf dem letzten Blatt Trommel 2 leer" : ""),
                    geraet.profil.name, aufloesung.description, Date().timeIntervalSince(t0)))
            } else {
                Protokoll.shared.schreib(.auftrag, String(
                    format: "Strom: %d Byte (%@), %d Seite%@, je Seite 1 Auszug (%@, Farbcode %d), Raster %@, Profil %@, %@, gerechnet in %.1f s",
                    lauf.strom.count, Protokoll.mb(lauf.strom.count), seiten.count, seiten.count == 1 ? "" : "n",
                    farbe.trommel == 0 ? "einfarbig" : "Trommel \(farbe.trommel)", farbe.farbcode,
                    lauf.rastername, geraet.profil.name, aufloesung.description, Date().timeIntervalSince(t0)))
            }
            Protokoll.shared.schreib(.auftrag, "Strom zerlegt wie tools/rincdump.py, Bildzeilen zusammengefasst:")
            Protokoll.shared.schreib(.strom, StromZerlegung.zeilen(lauf.strom).joined(separator: "\n"))
        }
        return Ergebnis(strom: lauf.strom, deckung: deckung, trommeln: trommeln,
                        raster: farbe.zweifarbig ? "\(lauf.rastername) / \(lauf.rastername2)" : lauf.rastername,
                        meldungen: lauf.meldungen.filter { $0.stufe >= 1 }.map(\.text))
    }

    func beschreibung(_ o: riso_optionen) -> String {
        let s = seiten.count == 1 ? "1 Seite" : "\(seiten.count) Seiten"
        let liste = seiten.count > 40 ? seiten.prefix(40).map(String.init).joined(separator: ", ") + ", …"
                                      : seiten.map(String.init).joined(separator: ", ")
        let groesse: String = switch layout.skalierung {
        case .wieRisoDruck: "wie riso-druck (1:1, wenn die Seite passt, sonst einpassen)"
        case .nurVerkleinern: "nur verkleinern"
        case .einpassen: "einpassen"
        case .original: "100 %"
        case .prozent(let p): String(format: "%g %%", p)
        }
        let n = layout.nutzen
        let p = geraet.profil
        var gerechnet = "gerechnet mit \(p.rechenaufloesung)"
        if p.rechenaufloesung != p.aufloesung { gerechnet += " (das Gerät hat \(p.aufloesung), der Kern kann es noch nicht)" }
        return [
            "Auftrag: Benutzer „\(host)“, \(s) von \(dokument.numberOfPages) (PDF-Seiten \(liste))",
            "  Gerät: \(p.name) (\(geraet.grund)), \(gerechnet), \(p.trommeln) Trommel\(p.trommeln == 1 ? "" : "n")"
                + (geraet.sperre == nil ? "" : ", Drucken gesperrt"),
            "  Raster: \(raster.halbton), Kurve \(raster.kurve), \(raster.lpi) lpi, \(raster.winkel)° (Trommel 2 zweifarbig \(raster.winkel2)°), Rasterform \(raster.form), "
                + "Smiley \(raster.smiley), Korn \(raster.verfahren.rawValue) \(raster.korn) px, Rauschen \(raster.rauschen) %, Zulauf \(raster.zulauf) µm, Zeichnung \(raster.zeichnung) %, "
                + "Rasterdatei \(rasterdatei ?? raster.rasterdatei(p.rechenaufloesung) ?? "aus Kurve, lpi und Winkel")"
                + (farbe.zweifarbig ? ", Trommel 2 \(Self.rasterdateien(raster: raster, aufloesung: p.rechenaufloesung, farbe: farbe, rasterdatei: rasterdatei, rasterdatei2: rasterdatei2).1 ?? (rasterdatei == nil ? "aus Kurve, lpi und Winkel 2" : "wie Trommel 1"))" : ""),
            "  Blatt: Format \(format.name) (\(format.ppd), \(format.mmBreite) × \(format.mmLaenge) mm, "
                + "\(layout.formatPPD == nil ? "automatisch" : "gewählt")), Größe \(groesse), Drehung \(layout.automatischDrehen ? "automatisch" : "\(layout.drehung)°"), "
                + String(format: "Versatz %g, %g mm, ", layout.versatzX, layout.versatzY)
                + "Nutzen \(n.spalten) × \(n.reihen), Abstand \(n.abstand) mm, Schnittmarken \(n.schnittmarken ? "ja" : "nein")",
            "  Trommel: \(farbe.protokollText)"
                + (druck.zweifarbig && !farbe.zweifarbig ? " (zweifarbig gewählt, aber der \(p.name) hat eine Trommel)" : "")
                + (farbe.zweifarbig ? ", \((seiten.count + (leer1 ? 1 : 0) + 1) / 2) Blatt"
                   + (leer1 ? ", Trommel 1 bekommt einen leeren Master" : "")
                   + ((seiten.count + (leer1 ? 1 : 0)) % 2 == 1 ? ", auf dem letzten bleibt Trommel 2 leer" : "") : ""),
            "  Drucken: \(druck.kopien) Kopie\(druck.kopien == 1 ? "" : "n"), Dichte \(druck.dichte)"
                + (farbe.zweifarbig ? " (Trommel 2: \(druck.dichte2))" : "") + ", Tempo \(druck.tempo) "
                + "(0 = wie am Gerät), Ablauf \(druck.ablauf), 180° \(druck.drehen180 ? "ja" : "nein"), Geräteanzeige \(langcode)",
            "  an den Kern: original \(o.original), halftone \(o.halftone), screenfreq \(o.screenfreq), angle \(o.angle), "
                + "grain \(o.grain), spread \(o.spread), noise \(o.noise), process \(o.process), tray \(o.tray), "
                + "rotate \(o.rotate), speed \(o.speed), density \(o.density), copies \(o.copies), langcode \(o.langcode), "
                + "\(o.xdpi) × \(o.ydpi) dpi, trommel \(o.trommel), farbcode \(o.farbcode)"
                + (o.zweifarbig != 0 ? ", zweifarbig, farbcode2 \(o.farbcode2), angle2 \(o.angle2), density2 \(o.density2)" : ""),
        ].joined(separator: "\n")
    }

    static func vorschau(grau: Graubild, format: Papierformat, raster: Rasterwahl,
                         rasterdatei: String? = nil, rasterdatei2: String? = nil,
                         farbe: Farbauftrag = .vorgabe,
                         position: Int, screens: String = rasterVerzeichnis(),
                         abbrechen: @escaping () -> Bool) throws -> Punktbild {
        let o = riso_optionen.aus(raster: raster, druck: Druckwahl(), langcode: 1, aufloesung: grau.aufloesung,
                                  farbe: farbe)
        let (r1, r2) = rasterdateien(raster: raster, aufloesung: grau.aufloesung, farbe: farbe,
                                     rasterdatei: rasterdatei, rasterdatei2: rasterdatei2)
        let lauf = try KernLauf(optionen: o, rasterdatei: r1, rasterdatei2: r2,
                                jobname: "", host: "", zeit: "",
                                screens: screens, mitStrom: false)
        lauf.abbrechen = abbrechen
        return try lauf.seite(grau, format: format, vorschauNummer: position)
    }
}
