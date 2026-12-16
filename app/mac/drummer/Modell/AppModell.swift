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
    case schwarzweiss = "jeTrommel"
    case farbig

    static let schluessel = "vorschauZweifarbig"

    var name: String {
        switch self {
        case .schwarzweiss: String(localized: "Schwarz-weiß")
        case .farbig: String(localized: "Übereinander in den Ink-Farben")
        }
    }
}

private struct DeckungsSchluessel: Equatable {
    let url: URL, format: String, layout: Layout, raster: Rasterwahl, seiten: [Int], aufloesung: Aufloesung
    let zweifarbig: Bool
    let trommel1Leer: Bool
    let wahlen: [Auszugwahl?]
}

enum Seitenansicht: String, Sendable {
    case seiten
    case farben
}

enum Sendezustand: Equatable {
    case bereit
    case rastern(fertig: Int, gesamt: Int)
    case blatt(Sonderblatt.Art, fertig: Int, gesamt: Int)
    case verbinden
    case senden(gesendet: Int, gesamt: Int, seit: Date, letzteBewegung: Date)
    case fertig(bytes: Int, sekunden: Double, ablauf: Ablauf)
    case fehler(titel: String, hinweis: String)

    var laeuft: Bool {
        switch self {
        case .rastern, .blatt, .verbinden, .senden: true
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
    private(set) var auswahl: Set<Int> = [1] {
        didSet { belegungAnpassen() }
    }
    private var belegung: [Int?] = [1, nil]
    private(set) var gesendet: [URL: Set<Int>] = [:]
    var gesendeteAusgrauen = false
    var einfach = !UserDefaults.standard.bool(forKey: AppModell.erweitertStartenSchluessel) {
        didSet {
            guard einfach != oldValue else { return }
            Protokoll.shared.schreib(.app, einfach ? "Einfach-Modus" : "Erweiterter Modus")
            if einfach {
                probeblatt = nil
                auswahlReihe = auswahl.sorted()
                auswahlBegrenzen()
                zweiteSeiteDazu()
            } else {
                drucken = (0..<seitenzahl).map { auswahl.contains($0 + 1) }
            }
            vorschauNeu()
        }
    }
    static let erweitertStartenSchluessel = "erweitertStarten"
    private var auswahlReihe: [Int] = [1]
    var einfachHoechstens: Int { zweifarbig && !farbmodus ? 2 : 1 }

    private func zweiteSeiteDazu() {
        guard einfach, zweifarbig, !farbmodus, seitenzahl >= 2, auswahl.count < 2 else { return }
        let a = aktuelleSeite
        let b = a < seitenzahl ? a + 1 : a - 1
        auswahlReihe = [b, a]
        auswahl = [a, b]
        belegung = [min(a, b), max(a, b)]
    }

    private func belegungAnpassen() {
        var b = belegung.map { s in s.flatMap { auswahl.contains($0) ? $0 : nil } }
        for s in auswahl.sorted() where !b.contains(s) {
            guard let frei = b.firstIndex(where: { $0 == nil }) else { break }
            b[frei] = s
        }
        if b != belegung { belegung = b }
    }

    var trommel1Leer: Bool { einfach && zweifarbig && !farbmodus && belegung[0] == nil && belegung[1] != nil }
    var ladefehler: String?

    var seitenansicht: Seitenansicht = .seiten {
        didSet {
            guard seitenansicht != oldValue else { return }
            Protokoll.shared.schreib(.app, "Seitenleiste: \(seitenansicht == .farben ? "Farben" : "Seiten")")
            farbmodusGeaendert()
        }
    }
    private(set) var farbanalyse: Farbanalyse?
    private(set) var farbanalyseLaeuft = false
    private var auszugdokument: Auszugdokument?
    private var analyseAufgabe: Task<Void, Never>?
    private var analyseAbbruch: Abbruch?
    var allesUeberdrucken = false {
        didSet {
            guard allesUeberdrucken != oldValue else { return }
            Protokoll.shared.schreib(.app, "Alles überdrucken \(allesUeberdrucken ? "an" : "aus")")
            vorschauNeu()
        }
    }
    var farbzuordnung = Farbzuordnung() {
        didSet {
            guard farbzuordnung != oldValue else { return }
            Protokoll.shared.schreib(.app, "Farben: " + farbzuordnungText)
            farbmodusGeaendert()
        }
    }
    private(set) var farbTrommelGezeigt = 1

    var farbenAngeboten: Bool { farbanalyse?.umschalter == true && auszugdokument != nil }
    var farbmodus: Bool { farbenAngeboten && seitenansicht == .farben }
    var farbBlatt: Bool { farbmodus && zweifarbig }

    func farbenFuer(trommel t: Int) -> Set<PDFFarbe> {
        if profil.trommeln < 2 { return farbzuordnung.farbe.map { [$0] } ?? [] }
        return farbzuordnung.farben(ink: farbauftrag.ink(trommel: t))
    }

    func farbwahlen(seite nr: Int) -> [Auszugwahl] {
        guard let farbanalyse else { return [] }
        return Auszugplan.wahlen(seite: nr, analyse: farbanalyse, trommel1: farbenFuer(trommel: 1),
                                 trommel2: farbBlatt ? farbenFuer(trommel: 2) : nil, ueberdrucken: allesUeberdrucken)
    }

    func hatFarbe(_ nr: Int) -> Bool {
        !farbmodus || Auszugplan.druckbar(farbwahlen(seite: nr))
    }

    func wahl(seite nr: Int, stelle pos: Int) -> Auszugwahl? {
        guard farbenAngeboten else { return nil }
        guard farbmodus else { return allesUeberdrucken ? Auszugwahl(farben: nil, ueberdrucken: true) : nil }
        let w = farbwahlen(seite: nr)
        let i = farbBlatt ? (pos - 1) % 2 : 0
        return w.indices.contains(i) ? w[i] : nil
    }

    var seitenquelle: Seitenquelle? {
        dokument.map { Seitenquelle(dokument: $0, auszuege: farbenAngeboten ? auszugdokument : nil, analyse: farbanalyse) }
    }

    private var farbzuordnungText: String {
        guard let a = farbanalyse else { return "kein PDF" }
        if profil.trommeln < 2 { return "Farbe " + (farbzuordnung.farbe?.protokollName ?? "keine") }
        let z = inks.zurWahl.compactMap { ink -> String? in
            let f = farbzuordnung.farben(ink: ink)
            return f.isEmpty ? nil : "\(ink.name): " + f.sorted().map(\.protokollName).joined(separator: ", ")
        }
        let frei = a.farben.map(\.farbe).filter { f in !inks.zurWahl.contains { farbzuordnung.inks[f] == $0.id } }
        return (z.isEmpty ? "nichts zugeordnet" : z.joined(separator: "; "))
            + (frei.isEmpty ? "" : "; nicht zugeordnet: " + frei.map(\.protokollName).joined(separator: ", "))
    }

    private func farbmodusGeaendert() {
        if einfach {
            auswahlBegrenzen()
            zweiteSeiteDazu()
        }
        vorschauNeu()
    }

    private func farbanalyseStarten(_ url: URL) {
        analyseAbbruch?.ausloesen()
        analyseAufgabe?.cancel()
        let abbruch = Abbruch()
        analyseAbbruch = abbruch
        farbanalyseLaeuft = true
        analyseAufgabe = Task {
            let t0 = Date()
            let ergebnis: Result<(Auszugdokument, Farbanalyse), Error> = await Result {
                try await Rechenwerk.rechnen { () throws -> (Auszugdokument, Farbanalyse) in
                    let d = try Auszugdokument(url: url)
                    return (d, try d.analysieren(abbrechen: { abbruch.an }))
                }
            }
            guard !abbruch.an, self.url == url else { return }
            farbanalyseLaeuft = false
            switch ergebnis {
            case .failure(let f):
                Protokoll.shared.schreib(.app, "Farben des PDF nicht gelesen: \(f.localizedDescription)", stufe: .warnung)
            case .success(let (d, a)):
                Protokoll.shared.schreib(.app, a.protokollText + String(format: "\n  gelesen in %.1f s", Date().timeIntervalSince(t0)))
                auszugdokument = a.umschalter ? d : nil
                farbanalyse = a
                farbzuordnung = .vorbelegt(a, inks: inks.zurWahl)
                if a.umschalter { seitenansicht = .farben }
                vorschauNeu()
            }
        }
    }

    struct FarbbildSchluessel: Hashable, Sendable {
        let url: URL
        let seite: Int
        let wahlen: [Auszugwahl]
        let farben: [UInt32]?
    }
    @ObservationIgnored private var farbbildSpeicher: [FarbbildSchluessel: NSImage] = [:]

    func farbbildSchluessel(_ nr: Int) -> FarbbildSchluessel? {
        guard farbmodus, let url else { return nil }
        let f = farbauftrag
        let farben: [UInt32]? = profil.trommeln < 2 ? nil : (farbBlatt ? [f.ink.farbe, f.ink2.farbe] : [f.ink.farbe])
        return FarbbildSchluessel(url: url, seite: nr, wahlen: farbwahlen(seite: nr), farben: farben)
    }

    func farbbild(_ k: FarbbildSchluessel) async -> NSImage? {
        if let b = farbbildSpeicher[k] { return b }
        guard let quelle = seitenquelle else { return nil }
        let bild = try? await Rechenwerk.rechnen { () throws -> BildRef in
            let us = try k.wahlen.map { try quelle.vorschaubild(k.seite, wahl: $0, kante: 240) }
            guard let u1 = us.first else { return BildRef(bild: nil) }
            guard let f = k.farben else { return BildRef(bild: Bildbau.bild(u1)) }
            func ink(_ c: UInt32) -> Ink { Ink(id: "", name: "", farbe: c, code: 0) }
            return BildRef(bild: Bildbau.farbig(u1, us.count > 1 ? us[1] : nil, ink1: ink(f[0]),
                                                ink2: ink(f.count > 1 ? f[1] : f[0])))
        }
        guard let cg = bild?.bild else { return nil }
        let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        if farbbildSpeicher.count > 400 { farbbildSpeicher = [:] }
        farbbildSpeicher[k] = ns
        return ns
    }

    func ohneFarbeText(_ nr: Int) -> String? {
        guard farbmodus, !hatFarbe(nr) else { return nil }
        if profil.trommeln < 2 {
            return farbzuordnung.farbe.map { String(localized: "ohne \($0.name)") } ?? String(localized: "keine Farbe gewählt")
        }
        return String(localized: "keine Farbe")
    }

    var farbHinweise: [String] {
        guard farbmodus, dokument != nil else { return [] }
        var h: [String] = []
        if gedruckteSeiten.isEmpty && !seitenAngehakt.isEmpty {
            if profil.trommeln < 2 {
                if let f = farbzuordnung.farbe {
                    h.append(String(localized: "Keine der Seiten hat \(f.name)."))
                } else {
                    h.append(String(localized: "Keine Farbe gewählt."))
                }
            } else {
                let f = farbauftrag
                h.append(f.zweifarbig ? String(localized: "Keine der Seiten hat eine Farbe für \(f.ink.name) oder \(f.ink2.name).")
                                      : String(localized: "Keine der Seiten hat eine Farbe für \(f.ink.name)."))
            }
            return h
        }
        guard farbBlatt else { return h }
        let f = farbauftrag
        if f.ink.id == f.ink2.id {
            h.append(String(localized: "Beide Trommeln haben \(f.ink.name): beide bekommen denselben Auszug."))
        }
        let seiten = gedruckteSeiten
        guard !seiten.isEmpty else { return h }
        for t in 1...2 {
            let ink = f.ink(trommel: t)
            let ohne = seiten.filter { farbwahlen(seite: $0)[t - 1].leer }
            if ohne.count == seiten.count {
                h.append(String(localized: "Trommel \(t): keine Farbe für \(ink.name)"))
            } else if !ohne.isEmpty {
                let liste = ohne.prefix(6).map(String.init).joined(separator: ", ") + (ohne.count > 6 ? " …" : "")
                h.append(String(localized: "Trommel \(t): auf Seite \(liste) keine Farbe für \(ink.name)"))
            }
        }
        return h
    }

    private func farbTrommelZeigen(_ t: Int) {
        guard farbTrommelGezeigt != t else { return }
        farbTrommelGezeigt = t
        vorschauNeu()
    }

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
            if let v = rasterVorlage(raster) { letzteVorlage = v }
            vorschauNeu()
        }
    }
    private var zulaufFolgt = true
    private(set) var letzteVorlage = Vorlage.fotoGerastert
    var druck = Druckwahl() {
        didSet {
            guard druck.zweifarbig != oldValue.zweifarbig else { return }
            Protokoll.shared.schreib(.app, "Zweifarbig \(druck.zweifarbig ? "an" : "aus")"
                                     + (druck.zweifarbig && profil.trommeln < 2 ? " (der \(profil.name) hat eine Trommel: gedruckt wird einfarbig)" : "")
                                     + (druck.zweifarbig && !beideGeht ? " (das PDF hat eine Seite: gedruckt wird einfarbig)" : ""))
            auswahlBegrenzen()
            zweiteSeiteDazu()
            vorschauNeu()
        }
    }
    var zweifarbvorschau = Zweifarbvorschau(rawValue: UserDefaults.standard.string(forKey: Zweifarbvorschau.schluessel) ?? "")
        ?? .farbig {
        didSet {
            guard zweifarbvorschau != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(zweifarbvorschau.rawValue, forKey: Zweifarbvorschau.schluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Vorschau zweifarbig \(zweifarbvorschau.rawValue)")
            if zweifarbig { vorschauNeu() }
        }
    }
    var vorschauEinMaster = false {
        didSet {
            guard vorschauEinMaster != oldValue else { return }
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
    var druckansichtAn = Druckansicht.geladen().an {
        didSet {
            guard druckansichtAn != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(druckansichtAn, forKey: Druckansicht.schluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Druckansicht und Probeblatt \(druckansichtAn ? "an" : "aus")")
            if !druckansichtAn { probeblatt = nil }
            zulaufVorgabeNeu()
            uebersichtNeu()
        }
    }
    var vorschauansicht = Druckansicht.geladen().ansicht {
        didSet {
            guard vorschauansicht != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(vorschauansicht.rawValue, forKey: Druckansicht.ansichtSchluessel)
            }
            Protokoll.shared.schreib(.app, "Ansicht: \(vorschauansicht.rawValue)")
            uebersichtNeu()
        }
    }
    var zulaufMessungen = Druckansicht.messungen() {
        didSet {
            guard zulaufMessungen != oldValue else { return }
            if !Einstellungssatz.nurImSpeicher {
                UserDefaults.standard.set(zulaufMessungen, forKey: Druckansicht.messungSchluessel)
            }
            Protokoll.shared.schreib(.app, "Einstellung: Farbzulauf gemessen: "
                                     + (zulaufMessungen.isEmpty ? "nichts" : zulaufMessungen.sorted { $0.key < $1.key }
                                         .map { "\($0.key) \($0.value) µm" }.joined(separator: ", ")))
            zulaufVorgabeNeu()
        }
    }
    var zulaufGemessen: Int? {
        get { zulaufMessungen[profil.id] }
        set { zulaufMessungen[profil.id] = newValue.map { min(Druckansicht.messbereich.upperBound, max(Druckansicht.messbereich.lowerBound, $0)) } }
    }
    var zulaufVorgabe: Int {
        (druckansichtAn ? zulaufGemessen : nil) ?? Druckansicht.geschaetzt
    }
    private var vorschauZulauf: Int? {
        druckansichtAn && vorschauansicht == .druck ? rechenRaster.zulauf : nil
    }

    func rasterVorlage(_ r: Rasterwahl) -> Vorlage? { Vorlage.zu(r, zulauf: zulaufVorgabe) }

    func vorlageWaehlen(_ v: Vorlage) {
        zulaufFolgt = true
        raster = v.raster(zulauf: zulaufVorgabe)
    }

    func rasterVonHand(_ neu: Rasterwahl) {
        if neu.zulauf != raster.zulauf { zulaufFolgt = false }
        raster = neu
    }

    func rasterUebernehmen(_ neu: Rasterwahl) {
        zulaufFolgt = false
        raster = neu
    }

    private func zulaufVorgabeNeu() {
        if zulaufFolgt { raster.zulauf = zulaufVorgabe }
    }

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
    var farbauftrag: Farbauftrag { trommelwahl.auftrag(profil: profil, inks: inks, zweifarbig: zweifarbigGewaehlt) }
    var beideGeht: Bool { dokument == nil || seitenzahl >= 2 || farbmodus }
    var zweifarbigGewaehlt: Bool { druck.zweifarbig && beideGeht }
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

    struct DeckungsOrt: Hashable {
        let seite: Int
        let trommel: Int
    }
    private(set) var deckung: [DeckungsOrt: Double] = [:]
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
        let wahl: Auszugwahl?
    }

    init() {
        Geraetestand.shared.bestimmung = geraet
        Protokoll.shared.schreib(.geraet, geraet.protokollText)
        Protokoll.shared.schreib(.app, inks.protokollText + "\nTrommel: " + farbauftrag.protokollText)
        formatAnpassen()
        zulaufVorgabeNeu()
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
        probeblatt = nil
        analyseAbbruch?.ausloesen()
        analyseAufgabe?.cancel()
        farbanalyse = nil
        auszugdokument = nil
        farbanalyseLaeuft = false
        farbTrommelGezeigt = 1
        seitenansicht = .seiten
        allesUeberdrucken = false
        farbzuordnung = Farbzuordnung()
        auswahl = [1]
        auswahlReihe = [1]
        if aktuelleSeite != 1 { aktuelleSeite = 1 }
        zweiteSeiteDazu()
        vorschauNeu()
        farbanalyseStarten(url)
    }

    func pdfWaehlen() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf]
        p.allowsMultipleSelection = false
        p.message = String(localized: "PDF zum Drucken wählen")
        if p.runModal() == .OK, let url = p.url { oeffnen(url) }
    }

    var gedruckteSeiten: [Int] {
        guard !farbmodus else { return seitenAngehakt.filter(hatFarbe) }
        return seitenAngehakt
    }

    private var seitenAngehakt: [Int] {
        if einfach {
            if zweifarbig && !farbmodus { return belegung.compactMap { $0 } }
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
            d.zweifarbig = zweifarbigGewaehlt
            if immerPause && d.ablauf == .automatisch { d.ablauf = .pauseVorDruck }
            return d
        }
        var d = Druckwahl()
        d.zweifarbig = zweifarbigGewaehlt
        d.ablauf = .pauseVorDruck
        return d
    }

    var blaetter: [[Int]] { farbBlatt ? gedruckteSeiten.map { [$0] } : Auftrag.blaetter(gedruckteSeiten) }

    var stellen: [Int?] {
        if farbBlatt { return gedruckteSeiten.flatMap { [$0, $0] } }
        return trommel1Leer ? [nil] + gedruckteSeiten : gedruckteSeiten
    }

    func blattStellen(_ b: Int) -> [Int?] {
        let s = stellen
        let von = 2 * (b - 1)
        guard von < s.count else { return [nil, nil] }
        let teil = Array(s[von..<min(von + 2, s.count)])
        return teil.count == 2 ? teil : teil + [nil]
    }

    func blattUndTrommel(_ nr: Int) -> (blatt: Int, trommel: Int)? {
        guard let i = stellen.firstIndex(of: nr) else { return nil }
        return (i / 2 + 1, i % 2 + 1)
    }

    func vorschauTrommel(_ t: Int) {
        if farbBlatt { farbTrommelZeigen(t); return }
        guard zweifarbig, let bt = blattUndTrommel(aktuelleSeite) else { return }
        if let s = blattStellen(bt.blatt)[t - 1] { aktuelleSeite = s }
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
        let position = vorschauPosition
        let farbBlatt = self.farbBlatt
        var teileV = [(nr, position)]
        var blattV: (nummer: Int, seiten: [Int])?
        let uebereinander = !vorschauEinMaster
        var ersteLeer = false
        if farbe.zweifarbig, let bt = blattUndTrommel(nr) {
            let b = bt.blatt
            let st = blattStellen(b)
            blattV = (b, st.compactMap { $0 })
            ersteLeer = st[0] == nil
            if uebereinander {
                teileV = st.enumerated().compactMap { o in o.element.map { ($0, 2 * (b - 1) + o.offset + 1) } }
            }
        }
        let farbigeVorschau = blattV != nil && uebereinander
        let inks = vorschauInks(farbe, ersteLeer: ersteLeer)
        let mischInk1 = inks.0, mischInk2 = inks.1
        let zulauf = vorschauZulauf
        let wahlenV = teileV.map { wahl(seite: $0.0, stelle: $0.1) }
        var vorhandenV: [Int: Graubild] = [:]
        var refsV: [Int: SeitenRef] = [:]
        for (k, (s, _)) in teileV.enumerated() {
            let sk = GrauSchluessel(url: url, seite: s, format: format.ppd, layout: layout, aufloesung: aufloesung,
                                    wahl: wahlenV[k])
            vorhandenV[k] = grauSpeicher.first { $0.schluessel == sk }?.bild
            if let p = dokument.page(at: s) { refsV[s] = SeitenRef(seite: p) }
        }
        let teile = teileV, blatt = blattV, vorhanden = vorhandenV, refs = refsV, wahlen = wahlenV
        guard let quelle = seitenquelle else { return }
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
                    () throws -> ([Int: Graubild], Vorschau, [(DeckungsOrt, Double)]) in
                    var graue: [Int: Graubild] = [:]
                    var punkte: [Punktbild] = []
                    for (k, (s, pos)) in teile.enumerated() {
                        if abbruch.an { throw KernFehler.abgebrochen }
                        let g = try vorhanden[k] ?? quelle.grau(s, wahl: wahlen[k], format: format, layout: layout,
                                                                aufloesung: aufloesung)
                        graue[k] = g
                        if abbruch.an { throw KernFehler.abgebrochen }
                        punkte.append(try Auftrag.vorschau(grau: g, format: format, raster: raster, farbe: farbe,
                                                           position: pos, abbrechen: { abbruch.an }))
                    }
                    let wirksam = Raster.wirksam(seiteRef.seite, format: format, layout: layout)
                    let anordnung = Raster.anordnung(seite: wirksam.groesse, format: format, layout: wirksam.layout)
                    let deckungen = zip(teile, punkte.map(\.deckung)).map { t, d in
                        (DeckungsOrt(seite: t.0, trommel: farbBlatt ? (t.1 - 1) % 2 + 1 : 0), d)
                    }
                    var zf: Zweifarbblatt?
                    let ueb: CGImage?
                    if farbigeVorschau, let blatt {
                        let d1 = Bildbau.uebersichtsdaten(punkte[0], zulauf: zulauf)
                        let d2 = punkte.count > 1 ? Bildbau.uebersichtsdaten(punkte[1], zulauf: zulauf) : nil
                        guard let d1 else { throw KernFehler.rastern(nr) }
                        ueb = Bildbau.farbig(d1, d2, ink1: mischInk1, ink2: mischInk2)
                        zf = Zweifarbblatt(nummer: blatt.nummer, seiten: blatt.seiten, ink1: mischInk1, ink2: mischInk2,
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
                for (k, g) in neueGraue {
                    let sk = GrauSchluessel(url: url, seite: teile[k].0, format: format.ppd, layout: layout,
                                            aufloesung: aufloesung, wahl: wahlen[k])
                    grauSpeicher.removeAll { $0.schluessel == sk }
                    grauSpeicher.append((sk, g))
                }
                if grauSpeicher.count > 2 { grauSpeicher.removeFirst(grauSpeicher.count - 2) }
                vorschau = v
                vorschauLaeuft = false
                if v.zulauf != vorschauZulauf { uebersichtNeu() }
                for (o, d) in deckungen where gedruckt.contains(o.seite) || o.seite == nr {
                    deckungEintragen(o, wert: d, schluessel: deckungsSchluessel)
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

    private func vorschauInks(_ f: Farbauftrag, ersteLeer: Bool) -> (Ink, Ink) {
        guard zweifarbvorschau == .farbig else { return (.schwarz, .schwarz) }
        return ersteLeer ? (f.ink2, f.ink) : (f.ink, f.ink2)
    }

    private func farbenNeu() {
        if farbmodus { farbmodusGeaendert(); return }
        guard let v = vorschau, let b = v.blatt else { return }
        let f = farbauftrag
        guard f.zweifarbig else { vorschauNeu(); return }
        let (i1, i2) = vorschauInks(f, ersteLeer: blattStellen(b.nummer)[0] == nil)
        guard b.farbig, zweifarbvorschau == .farbig, let d1 = b.daten1, i1 != b.ink1 || i2 != b.ink2,
              let ueb = Bildbau.farbig(d1, b.daten2, ink1: i1, ink2: i2) else { return }
        vorschau = Vorschau(seite: v.seite, format: v.format, punkte: v.punkte, uebersicht: ueb,
                            anordnung: v.anordnung, drehung: v.drehung,
                            blatt: Zweifarbblatt(nummer: b.nummer, seiten: b.seiten, ink1: i1, ink2: i2,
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
        let st = stellen
        return DeckungsSchluessel(url: url, format: format.ppd, layout: rechenLayout, raster: rechenRaster,
                                  seiten: gedruckteSeiten, aufloesung: profil.rechenaufloesung,
                                  zweifarbig: zweifarbig, trommel1Leer: trommel1Leer,
                                  wahlen: st.indices.map { i in st[i].flatMap { wahl(seite: $0, stelle: i + 1) } })
    }

    private func ort(stelle i: Int, seite s: Int) -> DeckungsOrt {
        DeckungsOrt(seite: s, trommel: farbBlatt ? i % 2 + 1 : 0)
    }

    private func orte(_ s: Int) -> [DeckungsOrt] {
        farbBlatt ? [DeckungsOrt(seite: s, trommel: 1), DeckungsOrt(seite: s, trommel: 2)]
                  : [DeckungsOrt(seite: s, trommel: 0)]
    }

    var deckungImMittel: Double? {
        let s = gedruckteSeiten
        guard !s.isEmpty, deckungFuer == deckungsSchluessel else { return nil }
        let werte = s.compactMap { deckung[DeckungsOrt(seite: $0, trommel: 0)] }
        return werte.count == s.count ? werte.reduce(0, +) / Double(werte.count) : nil
    }

    func deckungImMittel(trommel t: Int) -> Double? {
        let s = stellen.enumerated().filter { $0.offset % 2 == t - 1 }
            .compactMap { o in o.element.map { ort(stelle: o.offset, seite: $0) } }
        guard !s.isEmpty, deckungFuer == deckungsSchluessel else { return nil }
        let werte = s.compactMap { deckung[$0] }
        return werte.count == s.count ? werte.reduce(0, +) / Double(werte.count) : nil
    }

    var deckungGerechnet: Int {
        deckungFuer == deckungsSchluessel ? gedruckteSeiten.filter { orte($0).allSatisfy { deckung[$0] != nil } }.count : 0
    }

    func deckung(seite: Int) -> Double? {
        deckungFuer == deckungsSchluessel ? deckung[DeckungsOrt(seite: seite, trommel: 0)] : nil
    }

    func deckung(blatt b: Int, trommel t: Int) -> Double? {
        guard let s = blattStellen(b)[t - 1], deckungFuer == deckungsSchluessel else { return nil }
        return deckung[DeckungsOrt(seite: s, trommel: farbBlatt ? t : 0)]
    }

    private func deckungEintragen(_ o: DeckungsOrt, wert: Double, schluessel: DeckungsSchluessel?) {
        guard let schluessel, schluessel == deckungsSchluessel else { return }
        if deckungFuer != schluessel {
            deckung = [:]
            deckungFuer = schluessel
        }
        deckung[o] = wert
    }

    private func deckungAnhalten() {
        deckungAbbruch?.ausloesen()
        deckungAufgabe?.cancel()
        deckungAbbruch = nil
        deckungAufgabe = nil
    }

    private func deckungRechnen() {
        deckungAnhalten()
        guard let format, let schluessel = deckungsSchluessel, let quelle = seitenquelle else { return }
        let gerechnet = deckungFuer == schluessel ? deckung : [:]
        let offen = stellen.enumerated().compactMap { o in
            o.element.map { (o.offset, $0, ort(stelle: o.offset, seite: $0), wahl(seite: $0, stelle: o.offset + 1)) }
        }.filter { gerechnet[$0.2] == nil }
        guard !offen.isEmpty else { return }
        let raster = self.rechenRaster, layout = self.rechenLayout
        let aufloesung = profil.rechenaufloesung
        let farbe = farbauftrag
        let abbruch = Abbruch()
        deckungAbbruch = abbruch
        deckungAufgabe = Task {
            try? await Task.sleep(for: .milliseconds(400))
            for (stelle, nr, o, w) in offen {
                if Task.isCancelled || abbruch.an { return }
                if w?.leer == true {
                    deckungEintragen(o, wert: 0, schluessel: schluessel)
                    continue
                }
                do {
                    let wert = try await Rechenwerk.rechnen { () throws -> Double in
                        if abbruch.an { throw KernFehler.abgebrochen }
                        let g = try quelle.grau(nr, wahl: w, format: format, layout: layout, aufloesung: aufloesung)
                        if abbruch.an { throw KernFehler.abgebrochen }
                        return try Auftrag.vorschau(grau: g, format: format, raster: raster, farbe: farbe,
                                                    position: stelle + 1, abbrechen: { abbruch.an }).deckung
                    }
                    if abbruch.an { return }
                    deckungEintragen(o, wert: wert, schluessel: schluessel)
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
        if let r = v.raster { rasterUebernehmen(r) }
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
            zulaufVorgabeNeu()
            formatAnpassen()
            vorschauNeu()
        }
    }

    var kannDrucken: Bool {
        dokument != nil && format != nil && !gedruckteSeiten.isEmpty && !sendezustand.laeuft && geraet.sperre == nil
            && probeblatt == nil
    }

    func druckenStarten() {
        guard kannDrucken, let dokument, let format, let url else {
            if let s = geraet.sperre, dokument != nil { Protokoll.shared.schreib(.geraet, "Drucken gesperrt: \(s)", stufe: .warnung) }
            return
        }
        let geraet = self.geraet
        let druck = self.rechenDruck
        guard let auftrag = auftragBauen(dokument: dokument, format: format, url: url) else { return }
        let versatz = trommel1Leer ? 1 : 0
        let orteImAuftrag = auftrag.seiten.enumerated().map { ort(stelle: $0.offset + versatz, seite: $0.element) }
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
                       for (k, o) in orteImAuftrag.enumerated() where k < ergebnis.deckung.count {
                           self.deckungEintragen(o, wert: ergebnis.deckung[k], schluessel: deckungVorher)
                       }
                   },
                   gesendet: {
                       self.gesendetEintragen(auftrag.seiten, url: url)
                       Verlauf.shared.eintragen(master: Verlauf.master(seiten: auftrag.seiten.count,
                                                                       zweifarbig: auftrag.farbe.zweifarbig),
                                                geraet: geraet.profil.name)
                   })
    }

    func auftragBauen(dokument: CGPDFDocument, format: Papierformat, url: URL) -> Auftrag? {
        let druck = rechenDruck
        let seiten = stellen.compactMap { $0 }
        guard !seiten.isEmpty else { return nil }
        let versatz = trommel1Leer ? 1 : 0
        let wahlen: [Auszugwahl?]? = farbenAngeboten
            ? seiten.enumerated().map { wahl(seite: $0.element, stelle: $0.offset + 1 + versatz) } : nil
        return Auftrag(dokument: dokument, seiten: seiten, format: format,
                       layout: rechenLayout, raster: rechenRaster, druck: druck, geraet: geraet,
                       farbe: trommelwahl.auftrag(profil: geraet.profil, inks: inks, zweifarbig: druck.zweifarbig),
                       trommel1Leer: trommel1Leer, wahlen: wahlen,
                       auszuege: farbenAngeboten ? auszugdokument : nil, analyse: farbenAngeboten ? farbanalyse : nil,
                       jobname: url.lastPathComponent, host: NSUserName(),
                       langcode: geraeteSprache())
    }

    var kannTestseite: Bool {
        Testseite.format(profil: geraet.profil) != nil && !sendezustand.laeuft && geraet.sperre == nil && risoDa
    }

    func testseiteDrucken() {
        guard kannTestseite, let r = sonderblattRahmen(.testseite) else { return }
        ausfuehren(anlass: "Testseite drucken gedrückt",
                   zustand: .blatt(.testseite, fertig: 0, gesamt: Testseite.felder.count + 1),
                   ablauf: r.druck.ablauf, geraet: r.geraet,
                   rechnen: { fortschritt, abbrechen in
                       try Testseite.strom(r, fortschritt: fortschritt, abbrechen: abbrechen, protokoll: true)
                   },
                   gerechnet: { _ in },
                   gesendet: { Verlauf.shared.eintragen(master: 1, blatt: .testseite, geraet: r.geraet.profil.name) })
    }

    func messblattDrucken() {
        guard druckansichtAn, kannTestseite, let r = sonderblattRahmen(.messblatt) else { return }
        ausfuehren(anlass: "Messblatt drucken gedrückt",
                   zustand: .blatt(.messblatt, fertig: 0, gesamt: 1), ablauf: r.druck.ablauf, geraet: r.geraet,
                   rechnen: { fortschritt, abbrechen in
                       try Messblatt.strom(r, fortschritt: fortschritt, abbrechen: abbrechen, protokoll: true)
                   },
                   gerechnet: { _ in },
                   gesendet: { Verlauf.shared.eintragen(master: 1, blatt: .messblatt, geraet: r.geraet.profil.name) })
    }

    private func sonderblattRahmen(_ art: Sonderblatt.Art) -> Sonderblatt.Rahmen? {
        guard let format = Testseite.format(profil: geraet.profil) else { return nil }
        let druck = rechenDruck
        let farbe = trommelwahl.auftrag(profil: geraet.profil, inks: inks, zweifarbig: false)
        let drucker = Sonderblatt.drucker(erkennung: erkennung, profil: geraet.profil)
        let fuss = art == .messblatt
            ? Messblatt.fusszeile(datum: Date(), drucker: drucker, farbe: farbe, dichte: druck.dichte)
            : Sonderblatt.fusszeile(datum: Date(), drucker: drucker)
        return Sonderblatt.Rahmen(format: format, druck: druck, farbe: farbe, geraet: geraet, fuss: fuss,
                                  jobname: art.name, host: NSUserName(), langcode: geraeteSprache())
    }

    struct Probeblattwahl: Equatable {
        var felder: [Rasterwahl]
        var mitte: CGPoint
        var offen: Int?
    }
    var probeblatt: Probeblattwahl?
    private(set) var letztesProbeblatt = LetztesProbeblatt.geladen()

    var probeblattZeigen: Bool { druckansichtAn && !einfach }

    var probeblattAnordnung: Probeblatt.Anordnung? {
        guard let format, let d = wirksameDrehung else { return nil }
        return Probeblatt.anordnung(format: format, aufloesung: profil.rechenaufloesung, drehung: d)
    }

    private var vorschauPosition: Int {
        let p = (stellen.firstIndex(of: aktuelleSeite) ?? 0) + 1
        return farbBlatt && vorschauEinMaster ? p + farbTrommelGezeigt - 1 : p
    }
    var probeblattTrommel: Int { zweifarbig && vorschauPosition % 2 == 0 ? 2 : 1 }

    var kannProbeblattOeffnen: Bool {
        probeblattZeigen && dokument != nil && probeblattAnordnung != nil && !sendezustand.laeuft
    }

    func probeblattOeffnen() {
        guard kannProbeblattOeffnen, let format else { return }
        let blatt = CGRect(x: 0, y: 0, width: format.breitePt, height: format.laengePt)
        let motiv = (anordnung?.umriss ?? blatt).intersection(blatt)
        let r = motiv.isNull ? blatt : motiv
        probeblatt = Probeblattwahl(felder: Probeblatt.vorbelegt(aktuell: rechenRaster),
                                    mitte: CGPoint(x: r.midX / Raster.mm, y: (format.laengePt - r.midY) / Raster.mm))
        if case .fertig = sendezustand { sendezustand = .bereit }
    }

    var kannProbeblattDrucken: Bool {
        probeblatt != nil && dokument != nil && probeblattAnordnung != nil && !sendezustand.laeuft && geraet.sperre == nil
    }

    func probeblattDrucken() {
        guard kannProbeblattDrucken, let wahl = probeblatt, let an = probeblattAnordnung, let format, let url,
              dokument?.page(at: aktuelleSeite) != nil else { return }
        let geraet = self.geraet
        let position = vorschauPosition
        let seitenfarbe = farbauftrag
        let (farbe, druck) = Probeblatt.blattfarbe(seitenfarbe, druck: rechenDruck, position: position)
        let rahmen = Sonderblatt.Rahmen(
            format: format, druck: druck, farbe: farbe, geraet: geraet,
            fuss: Sonderblatt.fusszeile(datum: Date(), drucker: Sonderblatt.drucker(erkennung: erkennung, profil: geraet.profil)),
            jobname: Sonderblatt.Art.probeblatt.name, host: NSUserName(), langcode: geraeteSprache())
        let auswahl = Probeblatt.Auswahl(felder: wahl.felder, mitte: wahl.mitte, drehung: an.drehung,
                                         position: position, seitenfarbe: seitenfarbe)
        let layout = rechenLayout, nr = aktuelleSeite, aufloesung = profil.rechenaufloesung
        let w = self.wahl(seite: nr, stelle: position)
        let k = GrauSchluessel(url: url, seite: nr, format: format.ppd, layout: layout, aufloesung: aufloesung, wahl: w)
        let vorhanden = grauSpeicher.first { $0.schluessel == k }?.bild
        guard let quelle = seitenquelle else { return }
        ausfuehren(anlass: "Probeblatt drucken gedrückt",
                   zustand: .blatt(.probeblatt, fertig: 0, gesamt: wahl.felder.count + 1), ablauf: druck.ablauf, geraet: geraet,
                   rechnen: { fortschritt, abbrechen in
                       let grau = try vorhanden ?? quelle.grau(nr, wahl: w, format: format, layout: layout,
                                                               aufloesung: aufloesung)
                       return try Probeblatt.strom(rahmen, grau: grau, auswahl: auswahl, fortschritt: fortschritt,
                                                   abbrechen: abbrechen, protokoll: true)
                   },
                   gerechnet: { _ in },
                   gesendet: {
                       self.probeblattMerken(LetztesProbeblatt(zeit: Date(), geraet: geraet.profil.name, spalten: an.spalten,
                                                               trommel: auswahl.winkeltrommel, felder: wahl.felder))
                       Verlauf.shared.eintragen(master: 1, blatt: .probeblatt, geraet: geraet.profil.name)
                   })
    }

    func probeblattMerken(_ p: LetztesProbeblatt) {
        letztesProbeblatt = p
        p.sichern()
        probeblatt = nil
        UserDefaults.standard.set(true, forKey: Self.probeblattOffenSchluessel)
    }
    static let probeblattOffenSchluessel = "probeblattOffen"

    #if DEBUG
    func druckansichtFuerFoto() {
        druckansichtAn = false
        vorschauansicht = .master
        zulaufMessungen = [:]
        letztesProbeblatt = nil
    }
    #endif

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
                case .blatt(let art, _, _): self.sendezustand = .blatt(art, fertig: fertig, gesamt: gesamt)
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

nonisolated struct BildRef: @unchecked Sendable {
    let bild: CGImage?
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
