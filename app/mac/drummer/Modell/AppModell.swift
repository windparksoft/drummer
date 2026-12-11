import AppKit
import CoreGraphics
import Foundation
import Observation
import PDFKit

nonisolated final class Abbruch: @unchecked Sendable {
    private let sperre = NSLock()
    private var _an = false
    private var _usb: RisoUSB?

    var an: Bool { sperre.withLock { _an } }

    func ausloesen() {
        let u = sperre.withLock { () -> RisoUSB? in
            _an = true
            return _usb
        }
        u?.abbrechen()
    }

    var usb: RisoUSB? {
        get { sperre.withLock { _usb } }
        set { sperre.withLock { _usb = newValue } }
    }
}

nonisolated enum Rechenwerk {
    private static let schlange = DispatchQueue(label: "riso.rechnen", qos: .userInitiated)
    private static let usbSchlange = DispatchQueue(label: "riso.senden", qos: .userInitiated)

    static func rechnen<T: Sendable>(_ arbeit: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { fortsetzung in
            schlange.async { fortsetzung.resume(with: Result { try arbeit() }) }
        }
    }

    static func senden<T: Sendable>(_ arbeit: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { fortsetzung in
            usbSchlange.async { fortsetzung.resume(with: Result { try arbeit() }) }
        }
    }
}

nonisolated struct Vorschau: @unchecked Sendable {
    let seite: Int
    let format: Papierformat
    let punkte: Punktbild
    let uebersicht: CGImage
    let anordnung: Raster.Anordnung
    var drehung = 0
    var blatt: Zweifarbblatt? = nil
    var zulauf: Int? = nil
}

nonisolated struct Zweifarbblatt: @unchecked Sendable {
    let nummer: Int
    let seiten: [Int]
    let ink1, ink2: Ink
    let farbig: Bool
    let punkte2: Punktbild?
    let daten1: Bildbau.Uebersicht?
    let daten2: Bildbau.Uebersicht?
}

nonisolated enum Zweifarbvorschau: String, CaseIterable, Sendable {
    case jeTrommel
    case farbig

    static let schluessel = "vorschauZweifarbig"

    var name: String {
        switch self {
        case .jeTrommel: String(localized: "Je Trommel schwarz-weiß")
        case .farbig: String(localized: "Übereinander in den Ink-Farben")
        }
    }
}

private struct DeckungsSchluessel: Equatable {
    let url: URL, format: String, layout: Layout, raster: Rasterwahl, seiten: [Int], aufloesung: Aufloesung
    let zweifarbig: Bool
}

enum Sendezustand: Equatable {
    case bereit
    case rastern(fertig: Int, gesamt: Int)
    case testseite(fertig: Int, gesamt: Int)
    case verbinden
    case senden(gesendet: Int, gesamt: Int, seit: Date, letzteBewegung: Date)
    case fertig(bytes: Int, sekunden: Double, ablauf: Ablauf)
    case fehler(titel: String, hinweis: String)

    var laeuft: Bool {
        switch self {
        case .rastern, .testseite, .verbinden, .senden: true
        default: false
        }
    }
}

@Observable
final class AppModell {
    private(set) var url: URL?
    private(set) var dokument: CGPDFDocument?
    private(set) var pdf: PDFDocument?
    private(set) var seitenzahl = 0
    var drucken: [Bool] = []
    var aktuelleSeite = 1 {
        didSet {
            guard aktuelleSeite != oldValue else { return }
            if !auswahl.contains(aktuelleSeite) {
                auswahl = [aktuelleSeite]
                auswahlReihe = [aktuelleSeite]
            }
            vorschauNeu()
        }
    }
    private(set) var auswahl: Set<Int> = [1]
    private(set) var gesendet: [URL: Set<Int>] = [:]
    var gesendeteAusgrauen = false
    var einfach = !UserDefaults.standard.bool(forKey: AppModell.erweitertStartenSchluessel) {
        didSet {
            guard einfach != oldValue else { return }
            Protokoll.shared.schreib(.app, einfach ? "Einfach-Modus" : "Erweiterter Modus")
            if einfach {
                auswahlReihe = auswahl.sorted()
                auswahlBegrenzen()
            } else {
                drucken = (0..<seitenzahl).map { auswahl.contains($0 + 1) }
            }
            vorschauNeu()
        }
    }
    static let erweitertStartenSchluessel = "erweitertStarten"
    private var auswahlReihe: [Int] = [1]
    var einfachHoechstens: Int { zweifarbig ? 2 : 1 }
    var ladefehler: String?

    var layout = Layout() {
        didSet {
            guard layout != oldValue else { return }
            if layout.formatPPD != oldValue.formatPPD { formatHinweis = nil }
            formatAnpassen()
            vorschauNeu()
        }
    }
    private(set) var formatHinweis: String?
    var raster = Vorlage.fotoGerastert.raster {
        didSet {
            guard raster != oldValue else { return }
            if let v = Vorlage.zu(raster) { letzteVorlage = v }
            vorschauNeu()
        }
    }
    private(set) var letzteVorlage = Vorlage.fotoGerastert
    var druck = Druckwahl() {
        didSet {
            guard druck.zweifarbig != oldValue.zweifarbig else { return }
            Protokoll.shared.schreib(.app, "Zweifarbig \(druck.zweifarbig ? "an" : "aus")"
                                     + (druck.zweifarbig && profil.trommeln < 2 ? " (der \(profil.name) hat eine Trommel: gedruckt wird einfarbig)" : ""))
            auswahlBegrenzen()
            vorschauNeu()
        }
    }
    var zweifarbvorschau = Zweifarbvorschau(rawValue: UserDefaults.standard.string(forKey: Zweifarbvorschau.schluessel) ?? "")
        ?? .jeTrommel {
        didSet {
            guard zweifarbvorschau != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(zweifarbvorschau.rawValue, forKey: Zweifarbvorschau.schluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Vorschau zweifarbig \(zweifarbvorschau.rawValue)")
            if zweifarbig { vorschauNeu() }
        }
    }
    var immerPause = UserDefaults.standard.bool(forKey: AppModell.immerPauseSchluessel) {
        didSet {
            guard immerPause != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(immerPause, forKey: AppModell.immerPauseSchluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: nach dem Master immer anhalten \(immerPause ? "an" : "aus")")
        }
    }
    static let immerPauseSchluessel = "immerPause"
    var zulaufZeigen = UserDefaults.standard.bool(forKey: AppModell.zulaufSchluessel) {
        didSet {
            guard zulaufZeigen != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(zulaufZeigen, forKey: Self.zulaufSchluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Zulauf zeigen \(zulaufZeigen ? "an" : "aus")")
            uebersichtNeu()
        }
    }
    static let zulaufSchluessel = "vorschauZulauf"
    private var vorschauZulauf: Int? { zulaufZeigen ? rechenRaster.zulauf : nil }
    var formateAus = Set(UserDefaults.standard.stringArray(forKey: AppModell.formateAusSchluessel) ?? []) {
        didSet {
            guard formateAus != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(formateAus.sorted(), forKey: Self.formateAusSchluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Formate ausgeblendet: "
                                     + (formateAus.isEmpty ? "keine" : formateAus.sorted().joined(separator: ", ")))
        }
    }
    static let formateAusSchluessel = "formateAusgeblendet"
    var inks = InkListe.geladen() {
        didSet {
            guard inks != oldValue else { return }
            inks.sichern()
            Protokoll.shared.schreib(.app, "Einstellung: " + inks.protokollText)
            farbenNeu()
        }
    }
    var trommelwahl = Trommelwahl.geladen() {
        didSet {
            guard trommelwahl != oldValue else { return }
            trommelwahl.sichern()
            Protokoll.shared.schreib(.app, "Trommel: " + farbauftrag.protokollText)
            farbenNeu()
        }
    }
    var farbauftrag: Farbauftrag { trommelwahl.auftrag(profil: profil, inks: inks, zweifarbig: druck.zweifarbig) }
    var zweifarbig: Bool { farbauftrag.zweifarbig }
    var zweifarbigGehtNicht: Bool { druck.zweifarbig && profil.trommeln < 2 }
    var zeitlimit: TimeInterval {
        let s = UserDefaults.standard.double(forKey: "zeitlimit")
        return s >= 10 ? s : 60
    }

    var eigeneVorlagen: [Einstellungssatz] = Einstellungssatz.geladen() {
        didSet { Einstellungssatz.sichern(eigeneVorlagen) }
    }
    var vorlagenFehler: String?
    var zuletztGewaehlt: UUID?

    private(set) var deckung: [Int: Double] = [:]
    private var deckungFuer: DeckungsSchluessel?
    private var deckungAufgabe: Task<Void, Never>?
    private var deckungAbbruch: Abbruch?

    private(set) var vorschau: Vorschau?
    private(set) var vorschauLaeuft = false
    private(set) var vorschauFehler: String?
    private var vorschauAbbruch: Abbruch?
    private var vorschauAufgabe: Task<Void, Never>?
    private var grauSpeicher: [(schluessel: GrauSchluessel, bild: Graubild)] = []

    private(set) var risoDa = false
    private var geraeteBekannt: [Geraeteinfo]?

    var geraetewahl: Geraetewahl = .gespeichert {
        didSet {
            guard geraetewahl != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(geraetewahl.text, forKey: Geraetewahl.schluessel)
            }
            Protokoll.shared.schreib(.geraet, "Gerätewahl: \(geraetewahl.text)")
            geraetNeu()
        }
    }
    private(set) var erkennung: Geraeteprofil.Erkennung?
    private var erkennungFuer: UInt64?
    private var erkennungLaeuft = false
    private(set) var geraet = Geraetebestimmung.bestimmen(wahl: .gespeichert, risoDa: false, erkennung: nil,
                                                         zuletzt: Geraetewahl.zuletztErkannt)
    var profil: Geraeteprofil { geraet.profil }
    private(set) var sendezustand: Sendezustand = .bereit
    #if DEBUG
    func fotoGesendet(_ ablauf: Ablauf) { sendezustand = .fertig(bytes: 3_400_000, sekunden: 2.4, ablauf: ablauf) }
    #endif
    private var druckAbbruch: Abbruch?
    private var risoUhr: Timer?

    private struct GrauSchluessel: Equatable {
        let url: URL, seite: Int, format: String, layout: Layout, aufloesung: Aufloesung
    }

    init() {
        Geraetestand.shared.bestimmung = geraet
        Protokoll.shared.schreib(.geraet, geraet.protokollText)
        Protokoll.shared.schreib(.app, inks.protokollText + "\nTrommel: " + farbauftrag.protokollText)
        formatAnpassen()
        risoPruefen()
        risoUhr = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.risoPruefen() }
        }
    }

    func oeffnen(_ url: URL) {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        guard let doc = CGPDFDocument(url as CFURL), doc.numberOfPages > 0 else {
            ladefehler = String(localized: "„\(url.lastPathComponent)“ ist kein lesbares PDF.")
            Protokoll.shared.schreib(.app, "PDF nicht lesbar", stufe: .warnung)
            return
        }
        if doc.isEncrypted && !doc.isUnlocked {
            ladefehler = String(localized: "„\(url.lastPathComponent)“ ist verschlüsselt.")
            Protokoll.shared.schreib(.app, "PDF ist verschlüsselt", stufe: .warnung)
            return
        }
        if let p = doc.page(at: 1) {
            let g = Raster.seitengroesse(p)
            Protokoll.shared.schreib(.app, String(format: "PDF geöffnet: %d Seite%@, erste Seite %.1f × %.1f pt, PDF %d.%d",
                                                  doc.numberOfPages, doc.numberOfPages == 1 ? "" : "n",
                                                  g.width, g.height, versionHaupt(doc), versionNeben(doc)))
        }
        ladefehler = nil
        self.url = url
        dokument = doc
        pdf = PDFDocument(url: url)
        seitenzahl = doc.numberOfPages
        drucken = Array(repeating: true, count: seitenzahl)
        grauSpeicher = []
        vorschau = nil
        if case .fertig = sendezustand { sendezustand = .bereit }
        if case .fehler = sendezustand { sendezustand = .bereit }
        deckung = [:]
        deckungFuer = nil
        auswahl = [1]
        auswahlReihe = [1]
        if aktuelleSeite != 1 { aktuelleSeite = 1 } else { vorschauNeu() }
    }

    func pdfWaehlen() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf]
        p.allowsMultipleSelection = false
        p.message = String(localized: "PDF zum Drucken wählen")
        if p.runModal() == .OK, let url = p.url { oeffnen(url) }
    }

    var gedruckteSeiten: [Int] {
        if einfach {
            return auswahlReihe.filter { auswahl.contains($0) }.suffix(einfachHoechstens).sorted()
        }
        return drucken.indices.filter { drucken[$0] }.map { $0 + 1 }
    }

    var rechenLayout: Layout {
        guard einfach else { return layout }
        var l = layout
        l.versatzX = 0
        l.versatzY = 0
        l.automatischDrehen = true
        return l
    }
    var rechenRaster: Rasterwahl {
        guard einfach, raster.form == .smiley else { return raster }
        var r = raster
        r.form = .punkt
        return r
    }
    var rechenDruck: Druckwahl {
        guard einfach else {
            var d = druck
            if immerPause && d.ablauf == .automatisch { d.ablauf = .pauseVorDruck }
            return d
        }
        var d = Druckwahl()
        d.zweifarbig = druck.zweifarbig
        d.ablauf = .pauseVorDruck
        return d
    }

    var blaetter: [[Int]] { Auftrag.blaetter(gedruckteSeiten) }

    func blattUndTrommel(_ nr: Int) -> (blatt: Int, trommel: Int)? {
        guard let i = gedruckteSeiten.firstIndex(of: nr) else { return nil }
        return (i / 2 + 1, i % 2 + 1)
    }

    func vorschauTrommel(_ t: Int) {
        guard zweifarbig, let bt = blattUndTrommel(aktuelleSeite) else { return }
        let seiten = blaetter[bt.blatt - 1]
        if seiten.indices.contains(t - 1) { aktuelleSeite = seiten[t - 1] }
    }

    var format: Papierformat? {
        if let ppd = layout.formatPPD, profil.erlaubt(ppd), let f = Papierformat.mit(ppd: ppd) {
            if einfach, f.liegtQuer, !f.istFrei,
               let hoch = profil.formate.first(where: { $0.groesse == f.groesse && !$0.liegtQuer }) {
                return hoch
            }
            return f
        }
        guard let dokument else { return nil }
        let erste = gedruckteSeiten.first ?? aktuelleSeite
        return Auftrag.automatischesFormat(dokument, seite: erste, layout: layout, profil: profil)?.format
    }

    private func formatAnpassen() {
        let (neu, hinweis) = profil.angepasst(layout)
        guard let hinweis else { return }
        Protokoll.shared.schreib(.geraet, "Format angepasst: \(hinweis)")
        layout = neu
        formatHinweis = hinweis
    }

    var anordnung: Raster.Anordnung? {
        guard let format, let p = dokument?.page(at: aktuelleSeite) else { return nil }
        let (l, g) = Raster.wirksam(p, format: format, layout: rechenLayout)
        return Raster.anordnung(seite: g, format: format, layout: l)
    }

    var wirksameDrehung: Int? {
        guard let format, let p = dokument?.page(at: aktuelleSeite) else { return nil }
        return Raster.wirksam(p, format: format, layout: rechenLayout).layout.drehung
    }

    var gedrehtPasst: (layout: Layout, format: Papierformat)? {
        guard !einfach, layout.nutzen.anzahl > 1,
              layout.skalierung == .nurVerkleinern || layout.skalierung == .einpassen,
              let format, let p = dokument?.page(at: aktuelleSeite),
              let jetzt = anordnung, jetzt.massstab < 0.999 else { return nil }
        var l = layout
        l.automatischDrehen = false
        l.drehung = (Raster.wirksam(p, format: format, layout: layout).layout.drehung + 90) % 360
        swap(&l.nutzen.spalten, &l.nutzen.reihen)
        var probe = l
        probe.skalierung = .nurVerkleinern
        let a = Raster.anordnung(seite: Raster.gedrehteGroesse(p, drehung: l.drehung), format: format, layout: probe)
        return a.massstab >= 0.999 ? (l, format) : nil
    }

    func seitengroesse(_ nr: Int) -> CGSize? {
        guard let p = dokument?.page(at: nr) else { return nil }
        guard let format else { return Raster.gedrehteGroesse(p, drehung: rechenLayout.drehung) }
        return Raster.wirksam(p, format: format, layout: rechenLayout).groesse
    }

    func auswahlSetzen(_ neu: Set<Int>) {
        var neu = neu.filter { (1...max(seitenzahl, 1)).contains($0) }
        if einfach { neu = einfachAuswahl(neu) }
        guard neu != auswahl else { return }
        let dazu = neu.subtracting(auswahl)
        let vorher = aktuelleSeite
        auswahl = neu
        if dazu.count == 1, let s = dazu.first {
            aktuelleSeite = s
        } else if !neu.contains(aktuelleSeite),
                  let s = neu.min(by: { abs($0 - aktuelleSeite) < abs($1 - aktuelleSeite) }) {
            aktuelleSeite = s
        }
        if einfach && aktuelleSeite == vorher { vorschauNeu() }
    }

    private func einfachAuswahl(_ neu: Set<Int>) -> Set<Int> {
        if seitenzahl > einfachHoechstens, neu.count == seitenzahl { return auswahl }
        var reihe = auswahlReihe.filter { neu.contains($0) }
        let dazu = neu.subtracting(auswahl)
        if let s = dazu.max(by: { abs($0 - aktuelleSeite) < abs($1 - aktuelleSeite) }) {
            reihe.removeAll { $0 == s }
            reihe.append(s)
        }
        guard !reihe.isEmpty else { return auswahl }
        auswahlReihe = Array(reihe.suffix(einfachHoechstens))
        return Set(auswahlReihe)
    }

    private func auswahlBegrenzen() {
        guard einfach else { return }
        var reihe = auswahlReihe.filter { auswahl.contains($0) && $0 != aktuelleSeite }
        reihe.append(aktuelleSeite)
        auswahlReihe = Array(reihe.suffix(einfachHoechstens))
        auswahl = Set(auswahlReihe)
    }

    func seiteAngeklickt(_ nr: Int) {
        if auswahl.contains(nr) { aktuelleSeite = nr }
    }

    func haekchenSetzen(_ nr: Int, _ an: Bool) {
        let seiten = auswahl.contains(nr) ? auswahl : [nr]
        var neu = drucken
        for s in seiten where neu.indices.contains(s - 1) { neu[s - 1] = an }
        guard neu != drucken else { return }
        drucken = neu
        vorschauNeu()
    }

    func istGesendet(_ nr: Int) -> Bool {
        guard let url else { return false }
        return gesendet[url]?.contains(nr) ?? false
    }

    func gesendetEintragen(_ seiten: [Int], url: URL) {
        gesendet[url, default: []].formUnion(seiten)
    }

    func vorschauNeu() {
        vorschauAbbruch?.ausloesen()
        vorschauAufgabe?.cancel()
        deckungAnhalten()
        guard let dokument, let url, let format, dokument.page(at: aktuelleSeite) != nil else {
            vorschau = nil
            vorschauLaeuft = false
            vorschauFehler = dokument != nil && format == nil
                ? String(localized: "Die Seite ist größer als jedes Format des Riso. Bitte ein Format wählen, dann wird eingepasst.")
                : nil
            return
        }
        let aufloesung = profil.rechenaufloesung
        let raster = self.rechenRaster
        let layout = self.rechenLayout
        let farbe = self.farbauftrag
        let nr = aktuelleSeite
        let gedruckt = gedruckteSeiten
        let position = (gedruckt.firstIndex(of: nr) ?? 0) + 1
        var teileV = [(nr, position)]
        var blattV: (nummer: Int, seiten: [Int])?
        if farbe.zweifarbig, let bt = blattUndTrommel(nr) {
            let b = bt.blatt
            let seiten = blaetter[b - 1]
            blattV = (b, seiten)
            if zweifarbvorschau == .farbig {
                teileV = seiten.enumerated().map { ($0.element, 2 * (b - 1) + $0.offset + 1) }
            }
        }
        let farbigeVorschau = blattV != nil && zweifarbvorschau == .farbig
        let zulauf = vorschauZulauf
        var vorhandenV: [Int: Graubild] = [:]
        var refsV: [Int: SeitenRef] = [:]
        for (s, _) in teileV {
            let k = GrauSchluessel(url: url, seite: s, format: format.ppd, layout: layout, aufloesung: aufloesung)
            vorhandenV[s] = grauSpeicher.first { $0.schluessel == k }?.bild
            if let p = dokument.page(at: s) { refsV[s] = SeitenRef(seite: p) }
        }
        let teile = teileV, blatt = blattV, vorhanden = vorhandenV, refs = refsV
        let abbruch = Abbruch()
        let seiteRef = refs[nr]!
        vorschauAbbruch = abbruch
        vorschauLaeuft = true
        vorschauFehler = nil

        vorschauAufgabe = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if Task.isCancelled { return }
            do {
                let (neueGraue, v, deckungen) = try await Rechenwerk.rechnen {
                    () throws -> ([Int: Graubild], Vorschau, [(Int, Double)]) in
                    var graue: [Int: Graubild] = [:]
                    var punkte: [Punktbild] = []
                    for (s, pos) in teile {
                        if abbruch.an { throw KernFehler.abgebrochen }
                        let g = try vorhanden[s] ?? {
                            guard let ref = refs[s], let b = Raster.seite(ref.seite, format: format, layout: layout,
                                                                       aufloesung: aufloesung)
                            else { throw KernFehler.rastern(s) }
                            return b
                        }()
                        graue[s] = g
                        if abbruch.an { throw KernFehler.abgebrochen }
                        punkte.append(try Auftrag.vorschau(grau: g, format: format, raster: raster, farbe: farbe,
                                                           position: pos, abbrechen: { abbruch.an }))
                    }
                    let wirksam = Raster.wirksam(seiteRef.seite, format: format, layout: layout)
                    let anordnung = Raster.anordnung(seite: wirksam.groesse, format: format, layout: wirksam.layout)
                    let deckungen = zip(teile.map(\.0), punkte.map(\.deckung)).map { ($0, $1) }
                    var zf: Zweifarbblatt?
                    let ueb: CGImage?
                    if farbigeVorschau, let blatt {
                        let d1 = Bildbau.uebersichtsdaten(punkte[0], zulauf: zulauf)
                        let d2 = punkte.count > 1 ? Bildbau.uebersichtsdaten(punkte[1], zulauf: zulauf) : nil
                        guard let d1 else { throw KernFehler.rastern(nr) }
                        ueb = Bildbau.farbig(d1, d2, ink1: farbe.ink, ink2: farbe.ink2)
                        zf = Zweifarbblatt(nummer: blatt.nummer, seiten: blatt.seiten, ink1: farbe.ink, ink2: farbe.ink2,
                                           farbig: true, punkte2: punkte.count > 1 ? punkte[1] : nil,
                                           daten1: d1, daten2: d2)
                    } else {
                        ueb = Bildbau.uebersicht(punkte[0], zulauf: zulauf)
                        if let blatt {
                            zf = Zweifarbblatt(nummer: blatt.nummer, seiten: blatt.seiten, ink1: farbe.ink, ink2: farbe.ink2,
                                               farbig: false, punkte2: nil, daten1: nil, daten2: nil)
                        }
                    }
                    guard let ueb else { throw KernFehler.rastern(nr) }
                    return (graue, Vorschau(seite: nr, format: format, punkte: punkte[0], uebersicht: ueb,
                                            anordnung: anordnung, drehung: wirksam.layout.drehung, blatt: zf,
                                            zulauf: zulauf),
                            deckungen)
                }
                if abbruch.an { return }
                for (s, g) in neueGraue {
                    let k = GrauSchluessel(url: url, seite: s, format: format.ppd, layout: layout, aufloesung: aufloesung)
                    grauSpeicher.removeAll { $0.schluessel == k }
                    grauSpeicher.append((k, g))
                }
                if grauSpeicher.count > 2 { grauSpeicher.removeFirst(grauSpeicher.count - 2) }
                vorschau = v
                vorschauLaeuft = false
                if v.zulauf != vorschauZulauf { uebersichtNeu() }
                for (s, d) in deckungen where gedruckt.contains(s) || s == nr {
                    deckungEintragen(seite: s, wert: d, schluessel: deckungsSchluessel)
                }
                deckungRechnen()
            } catch KernFehler.abgebrochen {
            } catch {
                if abbruch.an { return }
                vorschauFehler = error.localizedDescription
                vorschauLaeuft = false
            }
        }
    }

    private func farbenNeu() {
        guard let v = vorschau, let b = v.blatt else { return }
        let f = farbauftrag
        guard f.zweifarbig else { vorschauNeu(); return }
        guard b.farbig, let d1 = b.daten1, f.ink != b.ink1 || f.ink2 != b.ink2,
              let ueb = Bildbau.farbig(d1, b.daten2, ink1: f.ink, ink2: f.ink2) else { return }
        vorschau = Vorschau(seite: v.seite, format: v.format, punkte: v.punkte, uebersicht: ueb,
                            anordnung: v.anordnung, drehung: v.drehung,
                            blatt: Zweifarbblatt(nummer: b.nummer, seiten: b.seiten, ink1: f.ink, ink2: f.ink2,
                                                 farbig: true, punkte2: b.punkte2, daten1: d1, daten2: b.daten2),
                            zulauf: v.zulauf)
    }

    private func uebersichtNeu() {
        guard let v = vorschau, v.zulauf != vorschauZulauf else { return }
        let zulauf = vorschauZulauf
        Task {
            let neu = await Task.detached(priority: .userInitiated) { () -> Vorschau? in
                if let b = v.blatt, b.farbig {
                    guard let d1 = Bildbau.uebersichtsdaten(v.punkte, zulauf: zulauf) else { return nil }
                    let d2 = b.punkte2.flatMap { Bildbau.uebersichtsdaten($0, zulauf: zulauf) }
                    guard let ueb = Bildbau.farbig(d1, d2, ink1: b.ink1, ink2: b.ink2) else { return nil }
                    return Vorschau(seite: v.seite, format: v.format, punkte: v.punkte, uebersicht: ueb,
                                    anordnung: v.anordnung, drehung: v.drehung,
                                    blatt: Zweifarbblatt(nummer: b.nummer, seiten: b.seiten, ink1: b.ink1,
                                                         ink2: b.ink2, farbig: true, punkte2: b.punkte2,
                                                         daten1: d1, daten2: d2),
                                    zulauf: zulauf)
                }
                guard let ueb = Bildbau.uebersicht(v.punkte, zulauf: zulauf) else { return nil }
                return Vorschau(seite: v.seite, format: v.format, punkte: v.punkte, uebersicht: ueb,
                                anordnung: v.anordnung, drehung: v.drehung, blatt: v.blatt, zulauf: zulauf)
            }.value
            guard let neu, let jetzt = vorschau, jetzt.uebersicht === v.uebersicht else { return }
            vorschau = neu
            if neu.zulauf != vorschauZulauf { uebersichtNeu() }
        }
    }

    private var deckungsSchluessel: DeckungsSchluessel? {
        guard let url, let format else { return nil }
        return DeckungsSchluessel(url: url, format: format.ppd, layout: rechenLayout, raster: rechenRaster,
                                  seiten: gedruckteSeiten, aufloesung: profil.rechenaufloesung,
                                  zweifarbig: zweifarbig)
    }

    var deckungImMittel: Double? {
        let s = gedruckteSeiten
        guard !s.isEmpty, deckungFuer == deckungsSchluessel else { return nil }
        let werte = s.compactMap { deckung[$0] }
        return werte.count == s.count ? werte.reduce(0, +) / Double(werte.count) : nil
    }

    func deckungImMittel(trommel t: Int) -> Double? {
        let s = gedruckteSeiten.enumerated().filter { $0.offset % 2 == t - 1 }.map(\.element)
        guard !s.isEmpty, deckungFuer == deckungsSchluessel else { return nil }
        let werte = s.compactMap { deckung[$0] }
        return werte.count == s.count ? werte.reduce(0, +) / Double(werte.count) : nil
    }

    var deckungGerechnet: Int {
        deckungFuer == deckungsSchluessel ? gedruckteSeiten.filter { deckung[$0] != nil }.count : 0
    }

    func deckung(seite: Int) -> Double? {
        deckungFuer == deckungsSchluessel ? deckung[seite] : nil
    }

    private func deckungEintragen(seite: Int, wert: Double, schluessel: DeckungsSchluessel?) {
        guard let schluessel, schluessel == deckungsSchluessel else { return }
        if deckungFuer != schluessel {
            deckung = [:]
            deckungFuer = schluessel
        }
        deckung[seite] = wert
    }

    private func deckungAnhalten() {
        deckungAbbruch?.ausloesen()
        deckungAufgabe?.cancel()
        deckungAbbruch = nil
        deckungAufgabe = nil
    }

    private func deckungRechnen() {
        deckungAnhalten()
        guard let dokument, let format, let schluessel = deckungsSchluessel else { return }
        let offen = gedruckteSeiten.enumerated().filter { deckung(seite: $0.element) == nil }
        guard !offen.isEmpty else { return }
        let raster = self.rechenRaster, layout = self.rechenLayout
        let aufloesung = profil.rechenaufloesung
        let farbe = farbauftrag
        let doc = DokumentRef(dokument: dokument)
        let abbruch = Abbruch()
        deckungAbbruch = abbruch
        deckungAufgabe = Task {
            try? await Task.sleep(for: .milliseconds(400))
            for (stelle, nr) in offen {
                if Task.isCancelled || abbruch.an { return }
                do {
                    let wert = try await Rechenwerk.rechnen { () throws -> Double in
                        if abbruch.an { throw KernFehler.abgebrochen }
                        guard let p = doc.dokument.page(at: nr),
                              let g = Raster.seite(p, format: format, layout: layout, aufloesung: aufloesung)
                        else { throw KernFehler.rastern(nr) }
                        if abbruch.an { throw KernFehler.abgebrochen }
                        return try Auftrag.vorschau(grau: g, format: format, raster: raster, farbe: farbe,
                                                    position: stelle + 1, abbrechen: { abbruch.an }).deckung
                    }
                    if abbruch.an { return }
                    deckungEintragen(seite: nr, wert: wert, schluessel: schluessel)
                } catch {
                    return
                }
            }
        }
    }

    func vorlageAusAktuellem(name: String, raster mitRaster: Bool, blatt: Bool, druck mitDruck: Bool,
                             id: UUID = UUID()) -> Einstellungssatz {
        var d = druck
        d.kopien = 1
        return Einstellungssatz(id: id, name: name, raster: mitRaster ? raster : nil,
                                blatt: blatt ? layout : nil, druck: mitDruck ? d : nil)
    }

    func anwenden(_ v: Einstellungssatz) {
        zuletztGewaehlt = v.id
        if let r = v.raster { raster = r }
        if var b = v.blatt {
            if b.formatPPD == nil { b.formatPPD = layout.formatPPD }
            layout = b
        }
        if let d = v.druck {
            let kopien = druck.kopien
            druck = d
            druck.kopien = kopien
        }
    }

    func istAktiv(_ v: Einstellungssatz) -> Bool {
        if let r = v.raster, r != raster { return false }
        if var b = v.blatt {
            if b.formatPPD == nil { b.formatPPD = layout.formatPPD }
            if b != layout { return false }
        }
        if let d = v.druck {
            var jetzt = druck
            jetzt.kopien = d.kopien
            if d != jetzt { return false }
        }
        return true
    }

    func vorlageSichern(_ v: Einstellungssatz) {
        zuletztGewaehlt = v.id
        if let i = eigeneVorlagen.firstIndex(where: { $0.id == v.id }) {
            eigeneVorlagen[i] = v
        } else {
            eigeneVorlagen.append(v)
        }
    }

    func vorlageLoeschen(_ v: Einstellungssatz) {
        eigeneVorlagen.removeAll { $0.id == v.id }
        if zuletztGewaehlt == v.id { zuletztGewaehlt = nil }
    }

    func vorlagenExportieren(_ liste: [Einstellungssatz]) {
        guard !liste.isEmpty else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = [.risoVorlage]
        p.nameFieldStringValue = liste.count == 1 ? liste[0].dateiname : String(localized: "drummer-Vorlagen")
        p.message = liste.count == 1 ? String(localized: "Vorlage „\(liste[0].name)“ exportieren")
                                     : String(localized: "Alle eigenen Vorlagen exportieren")
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try Einstellungssatz.datei(liste).write(to: url, options: .atomic)
        } catch {
            vorlagenFehler = error.localizedDescription
        }
    }

    func vorlagenImportierenWaehlen() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.risoVorlage, .json]
        p.allowsMultipleSelection = true
        p.message = String(localized: "Vorlagen zum Importieren wählen")
        guard p.runModal() == .OK else { return }
        p.urls.forEach { vorlagenImportieren($0) }
    }

    func vorlagenImportieren(_ url: URL) {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        do {
            let neu = try Einstellungssatz.lesen(Data(contentsOf: url))
            for var v in neu {
                if eigeneVorlagen.contains(where: { $0.gleicherInhalt(wie: v) && $0.name == v.name }) { continue }
                let stamm = v.name
                var k = 2
                while eigeneVorlagen.contains(where: { $0.name == v.name }) {
                    v.name = "\(stamm) (\(k))"
                    k += 1
                }
                v.id = UUID()
                eigeneVorlagen.append(v)
            }
            vorlagenFehler = nil
        } catch {
            vorlagenFehler = String(localized: "„\(url.lastPathComponent)“ ist keine Vorlagendatei von drummer.")
        }
    }

    private func risoPruefen() {
        if sendezustand.laeuft { return }
        let jetzt = RisoUSB.geraete()
        risoDa = !jetzt.isEmpty
        let vorher = geraeteBekannt
        geraeteBekannt = jetzt
        if vorher == nil && jetzt.isEmpty {
            Protokoll.shared.schreib(.usb, "Geräte: kein Riso am USB (keine Druckerschnittstelle von Hersteller 0x1294)")
        }
        let alt = vorher ?? []
        for g in jetzt where !alt.contains(where: { $0.kennzahl == g.kennzahl }) {
            Protokoll.shared.schreib(.usb, "Riso am USB gefunden:\n" + g.zeilen.map { "  " + $0 }.joined(separator: "\n"))
        }
        for g in alt where !jetzt.contains(where: { $0.kennzahl == g.kennzahl }) {
            Protokoll.shared.schreib(.usb, "Riso vom USB verschwunden: Produkt \(Geraeteinfo.hex4(g.produkt)), Schnittstelle \(Geraeteinfo.z(g.nummer))",
                                     stufe: .warnung)
        }
        if let erster = jetzt.first {
            if erkennungFuer != erster.kennzahl && !erkennungLaeuft { kennungLesen(fuer: erster.kennzahl) }
        } else if erkennungFuer != nil || erkennung != nil {
            erkennungFuer = nil
            erkennung = nil
        }
        geraetNeu()
    }

    private func kennungLesen(fuer kennzahl: UInt64) {
        erkennungLaeuft = true
        Task {
            let e = (try? await Rechenwerk.senden { RisoUSB.kennungLesen() }) ?? .nichtGelesen("?")
            erkennungLaeuft = false
            guard risoDa else { return }
            erkennungFuer = kennzahl
            erkennung = e
            geraetNeu()
        }
    }

    private func geraetNeu() {
        let neu = Geraetebestimmung.bestimmen(wahl: geraetewahl, risoDa: risoDa, erkennung: erkennung,
                                              zuletzt: Geraetewahl.zuletztErkannt)
        if case .erkannt(let p, _, _)? = erkennung, risoDa, Geraetewahl.zuletztErkannt != p { Geraetewahl.zuletztMerken(p) }
        guard neu != geraet else { return }
        let profilAlt = geraet.profil
        geraet = neu
        Geraetestand.shared.bestimmung = neu
        Protokoll.shared.schreib(.geraet, neu.protokollText, stufe: neu.sperre != nil && neu.nichtErkannt ? .warnung : .info)
        if neu.profil != profilAlt {
            formatAnpassen()
            vorschauNeu()
        }
    }

    var kannDrucken: Bool {
        dokument != nil && format != nil && !gedruckteSeiten.isEmpty && !sendezustand.laeuft && geraet.sperre == nil
    }

    func druckenStarten() {
        guard kannDrucken, let dokument, let format, let url else {
            if let s = geraet.sperre, dokument != nil { Protokoll.shared.schreib(.geraet, "Drucken gesperrt: \(s)", stufe: .warnung) }
            return
        }
        let geraet = self.geraet
        let druck = self.rechenDruck
        let auftrag = Auftrag(dokument: dokument, seiten: gedruckteSeiten, format: format,
                              layout: rechenLayout, raster: rechenRaster, druck: druck, geraet: geraet,
                              farbe: trommelwahl.auftrag(profil: geraet.profil, inks: inks, zweifarbig: druck.zweifarbig),
                              jobname: url.lastPathComponent, host: NSUserName(),
                              langcode: geraeteSprache())
        let deckungVorher = deckungsSchluessel
        if druck.zweifarbig && !auftrag.farbe.zweifarbig {
            Protokoll.shared.schreib(.app, "Zweifarbig gewählt, aber der \(geraet.profil.name) hat eine Trommel: gedruckt wird einfarbig",
                                     stufe: .warnung)
        }
        ausfuehren(anlass: "Drucken gedrückt",
                   zustand: .rastern(fertig: 0, gesamt: auftrag.seiten.count), ablauf: druck.ablauf, geraet: geraet,
                   rechnen: { fortschritt, abbrechen in
                       try auftrag.strom(fortschritt: fortschritt, abbrechen: abbrechen, protokoll: true)
                   },
                   gerechnet: { ergebnis in
                       for (k, nr) in auftrag.seiten.enumerated() where k < ergebnis.deckung.count {
                           self.deckungEintragen(seite: nr, wert: ergebnis.deckung[k], schluessel: deckungVorher)
                       }
                   },
                   gesendet: {
                       self.gesendetEintragen(auftrag.seiten, url: url)
                       Verlauf.shared.eintragen(master: Verlauf.master(seiten: auftrag.seiten.count,
                                                                       zweifarbig: auftrag.farbe.zweifarbig),
                                                geraet: geraet.profil.name)
                   })
    }

    var kannTestseite: Bool {
        Testseite.format(profil: geraet.profil) != nil && !sendezustand.laeuft && geraet.sperre == nil && risoDa
    }

    func testseiteDrucken() {
        let geraet = self.geraet
        guard kannTestseite, let format = Testseite.format(profil: geraet.profil) else { return }
        let druck = self.rechenDruck
        let farbe = trommelwahl.auftrag(profil: geraet.profil, inks: inks, zweifarbig: false)
        let fuss = Testseite.fusszeile(datum: Date(),
                                       drucker: Testseite.drucker(erkennung: erkennung, profil: geraet.profil))
        let jobname = String(localized: "Testseite")
        let host = NSUserName()
        let langcode = geraeteSprache()
        ausfuehren(anlass: "Testseite drucken gedrückt",
                   zustand: .testseite(fertig: 0, gesamt: Testseite.felder.count + 1), ablauf: druck.ablauf, geraet: geraet,
                   rechnen: { fortschritt, abbrechen in
                       try Testseite.strom(format: format, druck: druck, farbe: farbe, geraet: geraet, fuss: fuss,
                                           jobname: jobname, host: host, langcode: langcode,
                                           fortschritt: fortschritt, abbrechen: abbrechen, protokoll: true)
                   },
                   gerechnet: { _ in },
                   gesendet: { Verlauf.shared.eintragen(master: 1, testseite: true, geraet: geraet.profil.name) })
    }

    private func ausfuehren(anlass: String, zustand: Sendezustand, ablauf: Ablauf, geraet: Geraetebestimmung,
                            rechnen: @escaping @Sendable (_ fortschritt: @escaping @Sendable (Int, Int) -> Void,
                                                          _ abbrechen: @escaping @Sendable () -> Bool) throws -> Auftrag.Ergebnis,
                            gerechnet: @escaping (Auftrag.Ergebnis) -> Void,
                            gesendet: @escaping () -> Void) {
        let abbruch = Abbruch()
        druckAbbruch = abbruch
        let zeitlimit = self.zeitlimit
        let aufheben = UserDefaults.standard.bool(forKey: "stromAufheben")
        let stromDatei = Protokoll.shared.stromDatei
        Protokoll.shared.schreib(.app, "\(anlass), Zeitlimit \(Int(zeitlimit)) s, "
                                 + "Strom aufheben \(aufheben ? "an" : "aus")")
        sendezustand = zustand
        let fortschritt: @Sendable (Int, Int) -> Void = { fertig, gesamt in
            Task { @MainActor in
                switch self.sendezustand {
                case .rastern: self.sendezustand = .rastern(fertig: fertig, gesamt: gesamt)
                case .testseite: self.sendezustand = .testseite(fertig: fertig, gesamt: gesamt)
                default: break
                }
            }
        }

        Task {
            do {
                let ergebnis = try await Rechenwerk.rechnen {
                    try rechnen(fortschritt, { abbruch.an })
                }
                if let stromDatei {
                    let strom = ergebnis.strom
                    try? await Rechenwerk.rechnen {
                        if aufheben {
                            do {
                                try strom.write(to: stromDatei, options: .atomic)
                                Protokoll.shared.schreib(.auftrag, "Strom aufgehoben: \(Protokoll.kurz(stromDatei.path))")
                            } catch {
                                Protokoll.shared.schreib(.auftrag, "Strom nicht aufgehoben: \(error.localizedDescription)", stufe: .warnung)
                            }
                        } else {
                            try? FileManager.default.removeItem(at: stromDatei)
                        }
                    }
                }
                gerechnet(ergebnis)
                if abbruch.an { throw USBFehler.abgebrochen(gesendet: 0, gesamt: ergebnis.strom.count) }
                sendezustand = .verbinden
                let gesamt = ergebnis.strom.count
                let start = Date()
                let gelesen = try await Rechenwerk.senden { () throws -> Geraeteprofil.Erkennung in
                    let usb = try RisoUSB.oeffnen()
                    defer { usb.schliessen() }
                    abbruch.usb = usb
                    Protokoll.shared.schreib(.usb, (usb.info.zeilen + usb.beschreibungGeoeffnet()).joined(separator: "\n"))
                    if abbruch.an { throw USBFehler.abgebrochen(gesendet: 0, gesamt: gesamt) }
                    let e = usb.erkennung
                    if let f = geraet.pruefenVorDemSenden(e) {
                        Protokoll.shared.schreib(.geraet, "Nicht gesendet: \(e.text), gerechnet für \(geraet.profil.name)", stufe: .fehler)
                        throw f
                    }
                    if let anders = e.profil, anders != geraet.profil {
                        Protokoll.shared.schreib(.geraet, "Am USB meldet sich ein \(anders.name), von Hand gewählt ist \(geraet.profil.name): gesendet wird trotzdem", stufe: .warnung)
                    }
                    Task { @MainActor in
                        if self.sendezustand == .verbinden {
                            self.sendezustand = .senden(gesendet: 0, gesamt: gesamt, seit: start, letzteBewegung: Date())
                        }
                    }
                    try usb.senden(ergebnis.strom, zeitlimit: zeitlimit) { gesendet in
                        Task { @MainActor in
                            if case .senden = self.sendezustand {
                                self.sendezustand = .senden(gesendet: gesendet, gesamt: gesamt,
                                                            seit: start, letzteBewegung: Date())
                            }
                        }
                    }
                    return e
                }
                erkennungEintragen(gelesen)
                gesendet()
                sendezustand = .fertig(bytes: gesamt, sekunden: Date().timeIntervalSince(start), ablauf: ablauf)
                Protokoll.shared.schreib(.app, "An den Riso gesendet, Ablauf \(ablauf)")
            } catch let f as USBFehler {
                sendezustand = .fehler(titel: f.titel, hinweis: f.hinweis(geraet.profil))
                if case .anderesGeraet = f { erkennungEintragen(nil) }
                if case .nichtErkannt = f { erkennungEintragen(nil) }
            } catch KernFehler.abgebrochen {
                sendezustand = .fehler(titel: String(localized: "Abgebrochen"),
                                       hinweis: String(localized: "Es wurde nichts an den Riso gesendet."))
            } catch {
                sendezustand = .fehler(titel: String(localized: "Drucken ging nicht"),
                                       hinweis: error.localizedDescription)
            }
            if case .fehler(let titel, let hinweis) = sendezustand {
                Protokoll.shared.schreib(.app, "Meldung an den Benutzer: \(titel)\n  \(hinweis)", stufe: .fehler)
            }
            druckAbbruch = nil
            risoDa = RisoUSB.vorhanden()
        }
    }

    private func erkennungEintragen(_ e: Geraeteprofil.Erkennung?) {
        if let e {
            erkennung = e
            erkennungFuer = geraeteBekannt?.first?.kennzahl
            geraetNeu()
        } else {
            erkennungFuer = nil
        }
    }

    func druckenAbbrechen() {
        if druckAbbruch != nil { Protokoll.shared.schreib(.app, "Abbrechen gedrückt") }
        druckAbbruch?.ausloesen()
    }

    func meldungSchliessen() {
        if !sendezustand.laeuft { sendezustand = .bereit }
    }
}

nonisolated struct SeitenRef: @unchecked Sendable {
    let seite: CGPDFPage
}

nonisolated struct DokumentRef: @unchecked Sendable {
    let dokument: CGPDFDocument
}

private func versionHaupt(_ d: CGPDFDocument) -> Int32 {
    var a: Int32 = 0, b: Int32 = 0
    d.getVersion(majorVersion: &a, minorVersion: &b)
    return a
}

private func versionNeben(_ d: CGPDFDocument) -> Int32 {
    var a: Int32 = 0, b: Int32 = 0
    d.getVersion(majorVersion: &a, minorVersion: &b)
    return b
}
