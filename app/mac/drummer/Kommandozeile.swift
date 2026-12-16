import CoreGraphics
import Foundation

nonisolated enum Kommandozeile {
    static let erkennung = "--kommandozeile"

    static func meld(_ s: String) {
        FileHandle.standardError.write((s + "\n").data(using: .utf8)!)
    }

    static func laufen(_ args: [String]) -> Int32 {
        let rc = laufenInnen(args)
        Protokoll.shared.schreib(.app, "Ende der Kommandozeile, Rückgabe \(rc)")
        return rc
    }

    private static func laufenInnen(_ args: [String]) -> Int32 {
        var pdf: String?
        var protokollDatei: String?
        var probeMB: Int?
        var fehlerbericht: String?
        var nurDatei: String?, punkte: String?, formatName: String?, name: String?
        var screens: String?
        var vorschauSeite: Int?
        var grauDatei: String?
        var rasterdatei: String?
        var von = 0, bis = 0, zeitlimit = 60.0
        var status = false
        var sonderblatt: Sonderblatt.Art?
        var probeMitte: CGPoint?, probefelder: [Rasterwahl] = []
        var planDatei: String?
        var formateZeigen = false
        var wahl = Geraetewahl.automatisch
        var raster = Rasterwahl()
        var druck = Druckwahl()
        var layout = Layout.wieRisoDruck
        var trommel: Int?, farbwahl: String?
        var zweifarbigGesetzt = false, farbwahl2: String?, rasterdatei2: String?
        var inkListe = InkListe(angehakt: [], eigene: [])
        func inkAus(_ s: String) -> Ink? {
            if let code = Int(s) { return (1000...1063).contains(code) ? Ink.zumCode(code) : nil }
            return inkListe.eigene.first { Ink.vergleichsname($0.name) == Ink.vergleichsname(s) }
        }
        var nurZweifarbig = false
        var verfahrenGesetzt = false
        var farbenZeigen = false, ueberdrucken = false
        var auszug1: [PDFFarbe] = [], auszug2: [PDFFarbe] = []

        var i = 0
        func wert() -> String? {
            i += 1
            return i < args.count ? args[i] : nil
        }
        func zahl(_ s: String?, _ bereich: ClosedRange<Int>) -> Int? {
            guard let s, let v = Int(s), bereich.contains(v) else { return nil }
            return v
        }
        while i < args.count {
            let a = args[i]
            var gut = true
            switch a {
            case "--status": status = true
            case "--testseite": sonderblatt = .testseite
            case "--messblatt": sonderblatt = .messblatt
            case "--probeblatt":
                let t = wert()?.split(separator: ",").compactMap { Double($0) } ?? []
                if t.count == 2 { probeMitte = CGPoint(x: t[0], y: t[1]) } else { gut = false }
            case "--probefelder":
                guard let pfad = wert() else { gut = false; break }
                do {
                    probefelder = try Einstellungssatz.lesen(Data(contentsOf: URL(fileURLWithPath: pfad))).compactMap(\.raster)
                } catch {
                    meld("drummer: \(pfad): \(error.localizedDescription)")
                    return 1
                }
            case "--plan": planDatei = wert(); gut = planDatei != nil
            case "--formate": formateZeigen = true
            case "--farben-zeigen": farbenZeigen = true
            case "--auszug":
                if let n = wert() { auszug1.append(.schmuck(n)) } else { gut = false }
            case "--auszug-uebrige": auszug1.append(.uebrige)
            case "--auszug2":
                if let n = wert() { auszug2.append(.schmuck(n)) } else { gut = false }
                nurZweifarbig = true
            case "--auszug2-uebrige": auszug2.append(.uebrige); nurZweifarbig = true
            case "--alles-ueberdrucken": ueberdrucken = true
            case "--geraet", "--gerät":
                if let w = wert().flatMap(Geraetewahl.init(text:)) { wahl = w } else { gut = false }
            case "--kennung-pruefen", "--kennung-prüfen":
                guard let k = wert() else { gut = false; break }
                let e = Geraeteprofil.erkennen(kennung: k)
                let b = Geraetebestimmung.bestimmen(wahl: .automatisch, risoDa: true, erkennung: e,
                                                    zuletzt: Geraetewahl.zuletztErkannt)
                print(e.profil?.id ?? "nicht erkannt")
                print(e.text)
                print(b.protokollText)
                return 0
            case "--version-pruefen", "--version-prüfen":
                guard let pfad = wert(), let eigene = wert() else { gut = false; break }
                do {
                    let neue = try Versionspruefung.neuere(als: eigene, antwort: Data(contentsOf: URL(fileURLWithPath: pfad)))
                    print(neue ?? "keine neuere")
                    return 0
                } catch {
                    meld("drummer: \(error.localizedDescription)")
                    return 1
                }
            case "--eigene-ink":
                guard let w = wert(), let k = w.lastIndex(of: ","),
                      let f = Ink.farbe(hex: String(w[w.index(after: k)...])) else { gut = false; break }
                let n = String(w[..<k]).trimmingCharacters(in: .whitespaces)
                guard inkListe.nameFrei(n, ohne: nil) else {
                    meld("drummer: --eigene-ink: „\(n)“ ist leer oder heißt wie eine andere Ink")
                    return 1
                }
                inkListe.eigeneHinzufuegen(name: n, farbe: f)
            case "--inks-lesen":
                guard let pfad = wert() else { gut = false; break }
                guard let d = try? Data(contentsOf: URL(fileURLWithPath: pfad)),
                      let werte = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any]
                else {
                    meld("drummer: \(pfad) ist keine Property-Liste")
                    return 1
                }
                let l = InkListe.aus { werte[$0] }
                for ink in l.alle {
                    print(["ink", ink.id, ink.name, ink.hex, "\(ink.code)",
                           l.angehakt.contains(ink.id) ? "an" : "aus"].joined(separator: "\t"))
                }
                let zurueck = l.werte
                print("rundlauf\t\(InkListe.aus { zurueck[$0] } == l ? "gleich" : "anders")")
                return 0
            case "--ase":
                guard let pfad = wert(), let ids = wert() else { gut = false; break }
                let alle = inkListe.alle
                var liste: [Ink] = []
                for id in ids.split(separator: ",").map(String.init) {
                    guard let ink = alle.first(where: { $0.id == id })
                        ?? inkListe.eigene.first(where: { Ink.vergleichsname($0.name) == Ink.vergleichsname(id) })
                    else {
                        meld("drummer: --ase: keine Ink „\(id)“")
                        return 1
                    }
                    liste.append(ink)
                }
                do {
                    try ASE.daten(liste).write(to: URL(fileURLWithPath: pfad))
                    return 0
                } catch {
                    meld("drummer: \(error.localizedDescription)")
                    return 1
                }
            case "--eigene-vorlage":
                guard let pfad = wert() else { gut = false; break }
                do {
                    guard let v = try Einstellungssatz.lesen(Data(contentsOf: URL(fileURLWithPath: pfad))).first
                    else { gut = false; break }
                    if let r = v.raster { raster = r }
                    if var b = v.blatt {
                        if b.formatPPD == nil { b.formatPPD = layout.formatPPD }
                        layout = b
                    }
                    if let d = v.druck { let k = druck.kopien; druck = d; druck.kopien = k }
                } catch {
                    meld("drummer: \(pfad): \(error.localizedDescription)")
                    return 1
                }
            case "--protokoll": protokollDatei = wert(); gut = protokollDatei != nil
            case "--ausfuehrlich", "--ausführlich": Protokoll.shared.ausfuehrlich = true
            case "--fehlerbericht": fehlerbericht = wert(); gut = fehlerbericht != nil
            case "--protokoll-probe":
                if let v = zahl(wert(), 1...100) { probeMB = v } else { gut = false }
            case "--vorlage":
                switch wert() {
                case "foto": raster.kurve = .foto
                case "linie": raster.kurve = .linie
                default: gut = false
                }
            case "--halbton":
                switch wert() {
                case "gerastert": raster.halbton = .gerastert
                case "gekoernt", "gekörnt": raster.halbton = .gekoernt
                case "flaechig", "flächig": raster.halbton = .flaechig
                default: gut = false
                }
            case "--lpi":
                if let v = zahl(wert(), 0...999), Rasterwahl.rasterweiten.contains(v) { raster.lpi = v } else { gut = false }
            case "--winkel":
                if let v = zahl(wert(), 0...90), Rasterwahl.winkel.contains(v) { raster.winkel = v } else { gut = false }
            case "--korn":
                if let v = zahl(wert(), 0...40), v < 5 || v % 10 == 0 {
                    let px = v < 5 ? v : v / 10
                    raster.korn = max(1, px)
                    if !verfahrenGesetzt { raster.verfahren = px == 0 ? .floydSteinberg : .stucki }
                } else { gut = false }
            case "--verfahren":
                if let v = wert().flatMap(Kornverfahren.init(rawValue:)) {
                    raster.verfahren = v
                    verfahrenGesetzt = true
                } else { gut = false }
            case "--rasterform":
                if let v = wert().flatMap(Rasterform.init(rawValue:)) { raster.form = v } else { gut = false }
            case "--smiley":
                if let v = wert().flatMap(Smileygroesse.init(rawValue:)) { raster.smiley = v } else { gut = false }
            case "--rasterdatei": rasterdatei = wert(); gut = rasterdatei != nil
            case "--rauschen":
                if let v = zahl(wert(), 0...100) { raster.rauschen = v } else { gut = false }
            case "--zulauf":
                if let v = zahl(wert(), 0...100) { raster.zulauf = v } else { gut = false }
            case "--zeichnung":
                if let v = zahl(wert(), 0...100) { raster.zeichnung = v } else { gut = false }
            case "--kopien":
                if let v = zahl(wert(), 1...9999) { druck.kopien = v } else { gut = false }
            case "--dichte":
                if let v = zahl(wert(), 0...5) { druck.dichte = v } else { gut = false }
            case "--tempo":
                if let v = zahl(wert(), 0...5) { druck.tempo = v } else { gut = false }
            case "--pause-vor-mastern": druck.ablauf = .pauseVorMastern
            case "--pause-vor-druck": druck.ablauf = .pauseVorDruck
            case "--autodruck-aus": druck.ablauf = .autodruckAus
            case "--drehen": druck.drehen180 = true
            case "--trommel":
                if let v = zahl(wert(), 1...2) { trommel = v } else { gut = false }
            case "--farbe":
                farbwahl = wert(); gut = farbwahl != nil
            case "--zweifarbig": druck.zweifarbig = true; zweifarbigGesetzt = true
            case "--farbe2":
                farbwahl2 = wert(); gut = farbwahl2 != nil
                nurZweifarbig = true
            case "--winkel2":
                if let v = zahl(wert(), 0...90), Rasterwahl.winkel.contains(v) { raster.winkel2 = v } else { gut = false }
                nurZweifarbig = true
            case "--dichte2":
                if let v = zahl(wert(), 0...5) { druck.dichte2 = v } else { gut = false }
                nurZweifarbig = true
            case "--rasterdatei2": rasterdatei2 = wert(); gut = rasterdatei2 != nil; nurZweifarbig = true
            case "--format": formatName = wert(); gut = formatName != nil
            case "--seiten":
                if let w = wert() {
                    let teile = w.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
                    if teile.count == 1, let a = teile[0], a >= 1 { von = a; bis = a }
                    else if teile.count == 2, let a = teile[0], let b = teile[1], a >= 1, b >= a { von = a; bis = b }
                    else { gut = false }
                } else { gut = false }
            case "--einpassen": layout.skalierung = .einpassen
            case "--100": layout.skalierung = .original
            case "--nur-verkleinern": layout.skalierung = .nurVerkleinern
            case "--prozent":
                if let v = zahl(wert(), 1...1000) { layout.skalierung = .prozent(Double(v)) } else { gut = false }
            case "--drehung":
                let w = wert()
                if w == "auto" { layout.automatischDrehen = true }
                else if let v = zahl(w, 0...270), v % 90 == 0 { layout.drehung = v; layout.automatischDrehen = false }
                else { gut = false }
            case "--versatz":
                let t = wert()?.split(separator: ",").compactMap { Double($0) } ?? []
                if t.count == 2 { layout.versatzX = t[0]; layout.versatzY = t[1] } else { gut = false }
            case "--nutzen":
                let t = wert()?.lowercased().split(separator: "x").compactMap { Int($0) } ?? []
                if t.count == 2, (1...Nutzen.hoechstens).contains(t[0]), (1...Nutzen.hoechstens).contains(t[1]) {
                    layout.nutzen.spalten = t[0]; layout.nutzen.reihen = t[1]
                } else { gut = false }
            case "--abstand":
                if let v = wert().flatMap(Double.init), (0...50).contains(v) { layout.nutzen.abstand = v } else { gut = false }
            case "--schnittmarken": layout.nutzen.schnittmarken = true
            case "--grau": grauDatei = wert(); gut = grauDatei != nil
            case "--vorlagen-lesen":
                guard let pfad = wert() else { gut = false; break }
                do {
                    let liste = try Einstellungssatz.lesen(Data(contentsOf: URL(fileURLWithPath: pfad)))
                    FileHandle.standardOutput.write(try Einstellungssatz.datei(liste))
                    return 0
                } catch {
                    meld("drummer: \(pfad): \(error.localizedDescription)")
                    return 1
                }
            case "--name": name = wert(); gut = name != nil
            case "--nur-datei": nurDatei = wert(); gut = nurDatei != nil
            case "--punkte": punkte = wert(); gut = punkte != nil
            case "--vorschau-seite":
                if let v = zahl(wert(), 1...99999) { vorschauSeite = v } else { gut = false }
            case "--raster": screens = wert(); gut = screens != nil
            case "--zeitlimit":
                if let v = zahl(wert(), 1...3600) { zeitlimit = Double(v) } else { gut = false }
            default:
                if a.hasPrefix("-") || pdf != nil { gut = false } else { pdf = a }
            }
            if !gut {
                meld("drummer: \(a): geht so nicht (siehe riso-druck --hilfe, dieselben Optionen)")
                return 1
            }
            i += 1
        }

        var ink1: Ink?, ink2: Ink?
        for (option, w) in [("--farbe", farbwahl), ("--farbe2", farbwahl2)] {
            guard let w else { continue }
            guard let ink = inkAus(w) else {
                meld("drummer: \(option) \(w): weder ein Farbcode RISOs noch eine eigene Ink (--eigene-ink)")
                return 1
            }
            if option == "--farbe" { ink1 = ink } else { ink2 = ink }
        }
        if let probeMB { return protokollProbe(mb: probeMB) }
        if let fehlerbericht { return fehlerberichtSichern(fehlerbericht) }
        if let protokollDatei {
            Protokoll.shared.einrichten(ziel: .datei(URL(fileURLWithPath: protokollDatei)), osLog: false, anzeige: false)
            var sichtbar = args
            for (k, a) in args.enumerated() {
                if a == pdf { sichtbar[k] = "(PDF)" }
                if a == "--name", k + 1 < args.count { sichtbar[k + 1] = "(Name)" }
            }
            Protokoll.shared.umgebung("Kommandozeile: " + sichtbar.joined(separator: " "))
        }
        if status { return statusZeigen(wahl) }
        if formateZeigen {
            let b = Geraetebestimmung.bestimmen(wahl: wahl, risoDa: false, erkennung: nil,
                                                zuletzt: Geraetewahl.zuletztErkannt)
            meld("Gerät \(b.profil.name) (\(b.grund)): \(b.profil.formate.count) Formate")
            for f in b.profil.formate { print(f.ppd) }
            return 0
        }
        if let sonderblatt {
            return sonderblattLaufen(sonderblatt, wahl: wahl, formatName: formatName, druck: druck, trommel: trommel,
                                     ink: ink1, nurDatei: nurDatei, punkte: punkte, plan: planDatei,
                                     screens: screens, zeitlimit: zeitlimit)
        }
        guard let pdf else {
            meld("Aufruf: drummer \(erkennung) datei.pdf [Optionen wie riso-druck] | --testseite | --messblatt | --status")
            return 1
        }
        guard let doc = CGPDFDocument(URL(fileURLWithPath: pdf) as CFURL) else {
            meld("drummer: \(pdf) ist kein lesbares PDF")
            return 1
        }
        let n = doc.numberOfPages
        let erste = von > 0 ? von : 1
        let letzte = min(bis > 0 ? bis : n, n)
        guard n > 0, erste <= letzte else {
            meld("drummer: \(pdf) hat \(n) Seiten, nichts zu drucken")
            return 1
        }
        let farbmodus = !auszug1.isEmpty || !auszug2.isEmpty
        var auszuege: Auszugdokument?
        var analyse: Farbanalyse?
        if farbenZeigen || farbmodus || ueberdrucken {
            do {
                let d = try Auszugdokument(url: URL(fileURLWithPath: pdf))
                analyse = try d.analysieren()
                auszuege = d
            } catch {
                meld("drummer: \(error.localizedDescription)")
                return 1
            }
            Protokoll.shared.schreib(.app, analyse!.protokollText)
        }
        if farbenZeigen, let analyse {
            for f in analyse.farben {
                var ink = "-"
                if case .schmuck(let n) = f.farbe,
                   let i = (Ink.standard + inkListe.eigene).first(where: { Farbzuordnung.passt(n, $0) }) {
                    ink = i.name
                }
                print("farbe\t\(f.name)\t#\(String(format: "%06X", f.ersatz))\t\(ink)")
            }
            for (i, s) in analyse.jeSeite.enumerated() {
                print((["seite", "\(i + 1)"] + analyse.farben.map(\.farbe).filter(s.contains).map(\.name)).joined(separator: "\t"))
            }
            print("umschalter\t\(analyse.umschalter ? "ja" : "nein")")
            return 0
        }
        let nurRechnen = nurDatei != nil || punkte != nil || planDatei != nil || grauDatei != nil
            || (vorschauSeite != nil && probeMitte == nil)
        var erkennung: Geraeteprofil.Erkennung?
        var risoDa = false
        if case .automatisch = wahl, !nurRechnen {
            risoDa = RisoUSB.vorhanden()
            if risoDa { erkennung = RisoUSB.kennungLesen() }
        }
        let geraet = Geraetebestimmung.bestimmen(wahl: wahl, risoDa: risoDa, erkennung: erkennung,
                                                 zuletzt: Geraetewahl.zuletztErkannt)
        if case .erkannt(let p, _, _)? = erkennung { Geraetewahl.zuletztMerken(p) }
        Geraetestand.shared.bestimmung = geraet
        Protokoll.shared.schreib(.geraet, geraet.protokollText + (nurRechnen && wahl == .automatisch
                                     ? "\n(nur rechnen: der Riso wurde nicht gefragt)" : ""))
        let profil = geraet.profil
        meld("Gerät \(profil.name) (\(geraet.grund))")
        if trommel != nil, profil.trommeln < 2 {
            meld("drummer: --trommel gibt es nur bei zwei Trommeln (MZ 7), der \(profil.name) hat eine")
            return 1
        }
        if zweifarbigGesetzt, profil.trommeln < 2 {
            meld("drummer: --zweifarbig gibt es nur bei zwei Trommeln (MZ 7), der \(profil.name) hat eine")
            return 1
        }
        if nurZweifarbig, !druck.zweifarbig {
            meld("drummer: --farbe2, --winkel2, --dichte2 und --rasterdatei2 gelten nur mit --zweifarbig")
            return 1
        }
        if druck.zweifarbig, trommel != nil {
            meld("drummer: --zweifarbig und --trommel gehen nicht zusammen")
            return 1
        }
        if druck.zweifarbig, profil.trommeln < 2 {
            meld("  Die Vorlage ist zweifarbig, der \(profil.name) hat eine Trommel: gedruckt wird einfarbig")
            Protokoll.shared.schreib(.app, "Zweifarbig aus der Vorlage, aber der \(profil.name) hat eine Trommel: einfarbig",
                                     stufe: .warnung)
        }
        let farbe: Farbauftrag = {
            if profil.trommeln >= 2 && druck.zweifarbig {
                return Farbauftrag(trommel: 0, ink: ink1 ?? .schwarz, zweifarbig: true, ink2: ink2 ?? .rot)
            }
            let t = profil.trommeln >= 2 ? (trommel ?? 1) : 0
            return Farbauftrag(trommel: t, ink: ink1 ?? (t == 2 ? .rot : .schwarz))
        }()
        if !inkListe.eigene.isEmpty {
            Protokoll.shared.schreib(.app, "Eigene Inks: " + inkListe.eigene.map(\.protokollText).joined(separator: "; "))
        }
        if trommel != nil || ink1 != nil || profil.trommeln >= 2 { meld("  Trommel: \(farbe.protokollText)") }

        let format: Papierformat
        if let formatName {
            guard let f = Papierformat.mit(name: formatName) else {
                meld("drummer: Papierformat \"\(formatName)\" kenne ich nicht")
                return 1
            }
            guard profil.erlaubt(f.ppd) else {
                meld("drummer: Papierformat \(f.name) gibt es beim \(profil.name) nicht")
                return 1
            }
            layout.formatPPD = f.ppd
            format = f
        } else {
            let (angepasst, hinweis) = profil.angepasst(layout)
            if let hinweis {
                meld("  " + hinweis)
                Protokoll.shared.schreib(.geraet, "Format angepasst: \(hinweis)")
                layout = angepasst
            }
            if let ppd = layout.formatPPD, let f = Papierformat.mit(ppd: ppd) {
                format = f
            } else {
                guard let f = Auftrag.automatischesFormat(doc, seite: erste, layout: layout, profil: profil) else {
                    meld("drummer: die Seite ist größer als jedes Format des Riso; --format angeben")
                    return 1
                }
                format = f.format
            }
        }
        let umgebung = ProcessInfo.processInfo.environment
        let jobname = umgebung["RISO_FILE"].flatMap { $0.isEmpty ? nil : $0 }
            ?? name ?? (pdf as NSString).lastPathComponent
        let host = umgebung["RISO_HOST"].flatMap { $0.isEmpty ? nil : $0 } ?? NSUserName()
        var auftrag = Auftrag(dokument: doc, seiten: Array(erste...letzte), format: format,
                              layout: layout, raster: raster, druck: druck, geraet: geraet, rasterdatei: rasterdatei,
                              rasterdatei2: rasterdatei2,
                              farbe: farbe, jobname: jobname, host: host, langcode: riso_langcode())
        auftrag.auszuege = auszuege
        auftrag.analyse = analyse
        if farbmodus, let analyse {
            let plan = Auszugplan.stellen(seiten: auftrag.seiten, analyse: analyse, trommel1: Set(auszug1),
                                          trommel2: farbe.zweifarbig ? Set(auszug2) : nil, ueberdrucken: ueberdrucken)
            let weg = auftrag.seiten.filter { !plan.seiten.contains($0) }
            if !weg.isEmpty {
                meld("  ohne diese Farben, nicht gedruckt: Seite " + weg.map(String.init).joined(separator: ", "))
            }
            guard !plan.seiten.isEmpty else {
                meld("drummer: keine Seite hat diese Farben")
                return 1
            }
            auftrag = Auftrag(dokument: doc, seiten: plan.seiten, format: format,
                              layout: layout, raster: raster, druck: druck, geraet: geraet, rasterdatei: rasterdatei,
                              rasterdatei2: rasterdatei2,
                              farbe: farbe, wahlen: plan.wahlen, auszuege: auszuege, analyse: analyse,
                              jobname: jobname, host: host, langcode: riso_langcode())
        } else if ueberdrucken {
            auftrag.wahlen = auftrag.seiten.map { _ in Auszugwahl(farben: nil, ueberdrucken: true) }
        }
        let quelle = Seitenquelle(dokument: doc, auszuege: auszuege, analyse: analyse)
        func auszugAn(_ k: Int) -> Auszugwahl? { auftrag.wahlen.flatMap { $0.indices.contains(k) ? $0[k] : nil } }
        let verz = screens ?? rasterVerzeichnis()

        if let grauDatei {
            let nr = auftrag.seiten[0]
            guard let g = try? quelle.grau(nr, wahl: auszugAn(0), format: format, layout: layout,
                                           aufloesung: profil.rechenaufloesung) else {
                meld("drummer: Seite \(nr) lässt sich nicht rastern")
                return 1
            }
            var aus = "P5\n\(g.breite) \(g.hoehe)\n255\n".data(using: .ascii)!
            aus.append(contentsOf: g.pixel)
            do { try aus.write(to: URL(fileURLWithPath: grauDatei)) } catch {
                meld("drummer: \(error.localizedDescription)")
                return 1
            }
            meld("Format \(format.ppd), Graubild \(g.breite) × \(g.hoehe), \(g.aufloesung)")
            return 0
        }

        if let probeMitte {
            let nr = vorschauSeite ?? erste
            guard let stelle = auftrag.seiten.firstIndex(of: nr), let p = doc.page(at: nr),
                  let grau = try? quelle.grau(nr, wahl: auszugAn(stelle), format: format, layout: layout,
                                              aufloesung: profil.rechenaufloesung) else {
                meld("drummer: Seite \(nr) ist nicht im Auftrag oder lässt sich nicht rastern")
                return 1
            }
            if !nurRechnen, let sperre = geraet.sperre {
                meld("drummer: mit dem \(profil.name) wird nicht gedruckt\n\(sperre)")
                return 5
            }
            var felder = Probeblatt.vorbelegt(aktuell: raster)
            for (k, r) in probefelder.prefix(Probeblatt.anzahl - 1).enumerated() { felder[k + 1] = r }
            let (blattfarbe, blattdruck) = Probeblatt.blattfarbe(farbe, druck: druck, position: stelle + 1)
            let rahmen = Sonderblatt.Rahmen(
                format: format, druck: blattdruck, farbe: blattfarbe, geraet: geraet,
                fuss: Sonderblatt.fusszeile(datum: pruefzeit(), drucker: Sonderblatt.drucker(erkennung: erkennung, profil: profil)),
                jobname: umgebung["RISO_FILE"].flatMap { $0.isEmpty ? nil : $0 } ?? Sonderblatt.Art.probeblatt.name,
                host: host, langcode: riso_langcode(), screens: verz)
            let auswahl = Probeblatt.Auswahl(felder: felder, mitte: probeMitte,
                                             drehung: Raster.wirksam(p, format: format, layout: layout).layout.drehung,
                                             position: stelle + 1, seitenfarbe: farbe)
            return blattAusgeben(.probeblatt, rahmen, nurDatei: nurDatei, punkte: punkte, plan: planDatei, zeitlimit: zeitlimit) { pb, pl in
                try Probeblatt.strom(rahmen, grau: grau, auswahl: auswahl, punkte: pb,
                                     plan: pl.map { schreiben in { try schreiben(JSONEncoder().encode($0)) } }, protokoll: true)
            }
        }

        if let vs = vorschauSeite {
            guard let punkte, let k = auftrag.seiten.firstIndex(of: vs),
                  let grau = try? quelle.grau(vs, wahl: auszugAn(k), format: format, layout: layout,
                                              aufloesung: profil.rechenaufloesung)
            else {
                meld("drummer: --vorschau-seite braucht --punkte und eine Seite im Auftrag")
                return 1
            }
            do {
                let pb = try Auftrag.vorschau(grau: grau, format: format, raster: raster,
                                              rasterdatei: rasterdatei, rasterdatei2: rasterdatei2, farbe: farbe,
                                              position: auftrag.seiten.firstIndex(of: vs)! + 1,
                                              screens: verz, abbrechen: { false })
                var aus = Data()
                pbmAnhaengen(pb, an: &aus)
                try aus.write(to: URL(fileURLWithPath: punkte))
                meld(String(format: "Vorschau Seite %d: Deckung %.2f %%", vs, pb.deckung)
                     + (farbe.zweifarbig ? ", Trommel \(pb.trommel)" : ""))
                return 0
            } catch {
                meld("drummer: \(error.localizedDescription)")
                return 1
            }
        }

        if !nurRechnen, let sperre = geraet.sperre {
            meld("drummer: mit dem \(profil.name) wird nicht gedruckt\n\(sperre)")
            Protokoll.shared.schreib(.geraet, "Drucken gesperrt, nichts gerechnet und nichts gesendet: \(sperre)", stufe: .fehler)
            return 5
        }

        let ergebnis: Auftrag.Ergebnis
        var pbm = Data()
        do {
            ergebnis = try auftrag.strom(screens: verz, punkte: punkte == nil ? nil : { pbmAnhaengen($0, an: &pbm) },
                                         protokoll: true)
        } catch {
            meld("drummer: \(error.localizedDescription)")
            Protokoll.shared.schreib(.auftrag, "Strom ließ sich nicht rechnen: \(error.localizedDescription)", stufe: .fehler)
            return 1
        }
        ergebnis.meldungen.forEach { meld("  " + $0) }
        for (k, d) in ergebnis.deckung.enumerated() {
            meld(String(format: "  Seite %d: Deckung %.2f %%", auftrag.seiten[k], d)
                 + (farbe.zweifarbig ? ", Blatt \(k / 2 + 1), Trommel \(ergebnis.trommeln[k])" : ""))
        }
        if farbe.zweifarbig {
            let b = Auftrag.blaetter(auftrag.seiten).count
            meld("  zweifarbig: \(b) Blatt, \(2 * b) Masters" + (auftrag.seiten.count % 2 == 1
                 ? ", auf dem letzten Blatt bleibt Trommel 2 leer" : ""))
        }
        meld("Format \(format.name), Raster \(ergebnis.raster), Strom \(ergebnis.strom.count) Byte")
        do {
            if let punkte { try pbm.write(to: URL(fileURLWithPath: punkte)) }
            if let nurDatei {
                try ergebnis.strom.write(to: URL(fileURLWithPath: nurDatei))
                Protokoll.shared.schreib(.auftrag, "Strom geschrieben (nichts gesendet): \(nurDatei)")
            }
        } catch {
            meld("drummer: \(error.localizedDescription)")
            return 1
        }
        if nurDatei != nil || punkte != nil { return 0 }
        return senden(ergebnis.strom, zeitlimit: zeitlimit, geraet: geraet)
    }

    static func sonderblattLaufen(_ art: Sonderblatt.Art, wahl: Geraetewahl, formatName: String?, druck: Druckwahl,
                                  trommel: Int?, ink: Ink?, nurDatei: String?, punkte: String?, plan: String?,
                                  screens: String?, zeitlimit: Double) -> Int32 {
        let nurRechnen = nurDatei != nil || punkte != nil || plan != nil
        var erkennung: Geraeteprofil.Erkennung?
        var risoDa = false
        if case .automatisch = wahl, !nurRechnen {
            risoDa = RisoUSB.vorhanden()
            if risoDa { erkennung = RisoUSB.kennungLesen() }
        }
        let geraet = Geraetebestimmung.bestimmen(wahl: wahl, risoDa: risoDa, erkennung: erkennung,
                                                 zuletzt: Geraetewahl.zuletztErkannt)
        if case .erkannt(let p, _, _)? = erkennung { Geraetewahl.zuletztMerken(p) }
        Geraetestand.shared.bestimmung = geraet
        Protokoll.shared.schreib(.geraet, geraet.protokollText)
        let profil = geraet.profil
        meld("Gerät \(profil.name) (\(geraet.grund))")
        if trommel != nil, profil.trommeln < 2 {
            meld("drummer: --trommel gibt es nur bei zwei Trommeln (MZ 7), der \(profil.name) hat eine")
            return 1
        }
        let format: Papierformat
        if let formatName {
            guard let f = Papierformat.mit(name: formatName), profil.erlaubt(f.ppd) else {
                meld("drummer: Papierformat \"\(formatName)\" gibt es beim \(profil.name) nicht")
                return 1
            }
            format = f
        } else {
            guard let f = Testseite.format(profil: profil) else {
                meld("drummer: DIN A3 gibt es beim \(profil.name) nicht")
                return 1
            }
            format = f
        }
        let t = profil.trommeln >= 2 ? (trommel ?? 1) : 0
        let farbe = Farbauftrag(trommel: t, ink: ink ?? (t == 2 ? .rot : .schwarz))
        if !nurRechnen, let sperre = geraet.sperre {
            meld("drummer: mit dem \(profil.name) wird nicht gedruckt\n\(sperre)")
            return 5
        }
        let umgebung = ProcessInfo.processInfo.environment
        let drucker = Sonderblatt.drucker(erkennung: erkennung, profil: profil)
        let rahmen = Sonderblatt.Rahmen(
            format: format, druck: druck, farbe: farbe, geraet: geraet,
            fuss: art == .messblatt
                ? Messblatt.fusszeile(datum: pruefzeit(), drucker: drucker, farbe: farbe, dichte: druck.dichte)
                : Sonderblatt.fusszeile(datum: pruefzeit(), drucker: drucker),
            jobname: umgebung["RISO_FILE"].flatMap { $0.isEmpty ? nil : $0 } ?? art.name,
            host: umgebung["RISO_HOST"].flatMap { $0.isEmpty ? nil : $0 } ?? NSUserName(),
            langcode: riso_langcode(), screens: screens ?? rasterVerzeichnis())
        return blattAusgeben(art, rahmen, nurDatei: nurDatei, punkte: punkte, plan: plan, zeitlimit: zeitlimit) { pb, pl in
            guard art == .messblatt else { return try Testseite.strom(rahmen, punkte: pb, protokoll: true) }
            for f in Messblatt.werte.map({ Messblatt.muster($0, rahmen.aufloesung) }) {
                meld(String(format: "  %d µm: 1 Pixel je %d × %d, Linien %@ und Lücken %@ Pixel, Deckung %.2f / %.2f %%, Abweichung %+.3f Prozentpunkte = %+.2f µm",
                            f.wert, f.fx, f.fy, f.linien.description, f.luecken.description,
                            100 * f.fein(Double(f.wert)), 100 * f.grob(Double(f.wert)), f.abweichung.punkte, f.abweichung.um))
            }
            return try Messblatt.strom(rahmen, punkte: pb, plan: pl.map { schreiben in { try schreiben(JSONEncoder().encode($0)) } }, protokoll: true)
        }
    }

    private static func pruefzeit() -> Date {
        guard let z = ProcessInfo.processInfo.environment["RISO_TIME"], !z.isEmpty else { return Date() }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy/MM/dd HH:mm"
        return f.date(from: z) ?? Date()
    }

    private static func blattAusgeben(_ art: Sonderblatt.Art, _ r: Sonderblatt.Rahmen, nurDatei: String?, punkte: String?,
                                      plan: String?, zeitlimit: Double,
                                      rechnen: (((Punktbild) throws -> Void)?, ((Data) throws -> Void)?) throws -> Auftrag.Ergebnis) -> Int32 {
        var pbm = Data(), planDaten = Data()
        let t0 = Date()
        do {
            let ergebnis = try rechnen(punkte == nil ? nil : { pbmAnhaengen($0, an: &pbm) },
                                       plan == nil ? nil : { planDaten = $0 })
            ergebnis.meldungen.forEach { meld("  " + $0) }
            meld(String(format: "%@ auf %@: „%@“, Deckung %.2f %%, Strom %d Byte, %.1f s", art.name, r.format.name, r.fuss,
                        ergebnis.deckung.first ?? 0, ergebnis.strom.count, Date().timeIntervalSince(t0)))
            if let punkte { try pbm.write(to: URL(fileURLWithPath: punkte)) }
            if let plan { try planDaten.write(to: URL(fileURLWithPath: plan)) }
            if let nurDatei { try ergebnis.strom.write(to: URL(fileURLWithPath: nurDatei)) }
            if nurDatei != nil || punkte != nil || plan != nil { return 0 }
            return senden(ergebnis.strom, zeitlimit: zeitlimit, geraet: r.geraet)
        } catch {
            meld("drummer: \(error.localizedDescription)")
            return 1
        }
    }

    static func pbmAnhaengen(_ pb: Punktbild, an d: inout Data) {
        d.append("P4\n\(pb.breite) \(pb.zeilen)\n".data(using: .ascii)!)
        let zb = (pb.breite + 7) / 8
        pb.bits.withUnsafeBytes { q in
            for y in 0..<pb.zeilen {
                d.append(q.baseAddress!.assumingMemoryBound(to: UInt8.self) + y * pb.bpl, count: zb)
            }
        }
    }

    static func rueckgabe(_ f: USBFehler) -> Int32 {
        switch f {
        case .keinRiso: 2
        case .belegt, .nichtOeffnen: 3
        case .anderesGeraet, .nichtErkannt: 5
        default: 4
        }
    }

    static func statusZeigen(_ wahl: Geraetewahl) -> Int32 {
        func profilZeigen(risoDa: Bool, erkennung: Geraeteprofil.Erkennung?) {
            let b = Geraetebestimmung.bestimmen(wahl: wahl, risoDa: risoDa, erkennung: erkennung,
                                                zuletzt: Geraetewahl.zuletztErkannt)
            if case .erkannt(let p, _, _)? = erkennung { Geraetewahl.zuletztMerken(p) }
            Geraetestand.shared.bestimmung = b
            Protokoll.shared.schreib(.geraet, b.protokollText)
            meld("  Gerät: \(b.profil.name) (\(b.grund))" + (b.sperre.map { "\n  Drucken gesperrt: \($0)" } ?? ""))
        }
        do {
            let u = try RisoUSB.oeffnen()
            meld(String(format: "Riso am USB (Produkt %04x), Schnittstelle %d frei", u.produkt, u.nummer))
            meld("  Kennung: \(u.kennung() ?? "nicht lesbar")")
            meld("  Erkennung: \(u.erkennung.text)")
            profilZeigen(risoDa: true, erkennung: u.erkennung)
            u.schliessen()
        } catch let f as USBFehler {
            profilZeigen(risoDa: f != .keinRiso, erkennung: f == .keinRiso ? nil : .nichtGelesen(f.titel))
            meld("drummer: \(f.titel)\n\(f.hinweis(Geraetestand.shared.profil))")
            let b = RisoUSB.beschreibung(oeffnen: false)
            meld("\n" + b.text)
            Protokoll.shared.schreib(.usb, "Gerätebeschreibung:\n" + b.text)
            return rueckgabe(f)
        } catch {
            meld("drummer: \(error.localizedDescription)")
            return 4
        }
        let b = RisoUSB.beschreibung(oeffnen: true)
        meld("\n" + b.text)
        Protokoll.shared.schreib(.usb, "Gerätebeschreibung:\n" + b.text)
        return b.fehler.map(rueckgabe) ?? 0
    }

    static func fehlerberichtSichern(_ pfad: String) -> Int32 {
        Protokoll.shared.einrichten(ziel: .ordner(Protokoll.standardOrdner), osLog: false, anzeige: false)
        let strom = Protokoll.shared.stromDatei.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        do {
            try MainActor.assumeIsolated {
                try Fehlerbericht.schreiben(nach: URL(fileURLWithPath: pfad), strom: strom)
            }
            meld("Fehlerbericht: \(pfad)\(strom != nil ? ", mit dem Strom des letzten Auftrags" : "")")
            return 0
        } catch {
            meld("drummer: \(error.localizedDescription)")
            return 1
        }
    }

    static func protokollProbe(mb: Int) -> Int32 {
        guard let o = ProcessInfo.processInfo.environment["RISO_PROTOKOLL_ORDNER"], !o.isEmpty else {
            meld("drummer: --protokoll-probe nur mit RISO_PROTOKOLL_ORDNER, damit das echte Protokoll bleibt")
            return 1
        }
        Protokoll.shared.einrichten(ziel: .ordner(URL(fileURLWithPath: o, isDirectory: true)), osLog: false, anzeige: false)
        let fuellung = String(repeating: "x", count: 60)
        var k = 0
        var geschrieben = 0
        while geschrieben < mb * 1_000_000 {
            k += 1
            let t = "Probe \(k) \(fuellung)"
            Protokoll.shared.schreib(.app, t)
            geschrieben += t.utf8.count + 35
        }
        meld("Probe: \(k) Zeilen, etwa \(geschrieben) Byte")
        return 0
    }

    static func senden(_ strom: Data, zeitlimit: Double, geraet: Geraetebestimmung) -> Int32 {
        do {
            let u = try RisoUSB.oeffnen()
            defer { u.schliessen() }
            Protokoll.shared.schreib(.usb, (u.info.zeilen + u.beschreibungGeoeffnet()).joined(separator: "\n"))
            let e = u.erkennung
            if let f = geraet.pruefenVorDemSenden(e) {
                Protokoll.shared.schreib(.geraet, "Nicht gesendet: \(e.text), gerechnet für \(geraet.profil.name)", stufe: .fehler)
                throw f
            }
            let t0 = Date()
            meld("sende \(strom.count) Byte an den Riso …")
            try u.senden(strom, zeitlimit: zeitlimit) { _ in }
            meld(String(format: "alles gesendet, %d Byte in %.1f s", strom.count, Date().timeIntervalSince(t0)))
            if !u.rueckkanal.isEmpty {
                meld("Rückkanal: \(u.rueckkanal.count) Byte: "
                     + u.rueckkanal.prefix(48).map { String(format: "%02x", $0) }.joined(separator: " "))
            }
            return 0
        } catch let f as USBFehler {
            meld("drummer: \(f.titel)\n\(f.hinweis(geraet.profil))")
            Protokoll.shared.schreib(.app, "Meldung: \(f.titel)\n  \(f.hinweis(geraet.profil))", stufe: .fehler)
            if f == .keinRiso { Protokoll.shared.schreib(.usb, RisoUSB.beschreibung(oeffnen: false).text) }
            return rueckgabe(f)
        } catch {
            meld("drummer: \(error.localizedDescription)")
            return 4
        }
    }
}
