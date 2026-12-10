import Foundation

nonisolated struct Aufloesung: Hashable, Sendable, CustomStringConvertible {
    let x, y: Int

    static let ez = Aufloesung(x: 300, y: 600)
    static let sf = Aufloesung(x: 600, y: 600)

    var description: String { "\(x) × \(y) dpi" }

    var kuerzel: String { "\(x / 100)x\(y / 100)" }
}

nonisolated struct Geraeteprofil: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let geraete: String
    let beispiel: String
    let aufloesung: Aufloesung
    let trommeln: Int
    let formatPPDs: [String]?
    let muster: [String]
    let warteschlange: String
    let sperre: String?

    static let ez5 = Geraeteprofil(
        id: "ez5", name: "EZ 5", geraete: "EZ 5x0, EZ 5x1 (EZ 570 …)", beispiel: "EZ 570",
        aufloesung: Aufloesung(x: 300, y: 600), trommeln: 1, formatPPDs: nil,
        muster: ["EZ 5"], warteschlange: "RISO_EZ_570", sperre: nil)

    static let sf9 = Geraeteprofil(
        id: "sf9", name: "SF 9", geraete: "SF 9x5x, SF 9x50EII (SF 9350 …)", beispiel: "SF 9350",
        aufloesung: Aufloesung(x: 600, y: 600), trommeln: 1, formatPPDs: nil,
        muster: ["SF 9"], warteschlange: "RISO_SF_9350", sperre: nil)

    static let mz7 = Geraeteprofil(
        id: "mz7", name: "MZ 7", geraete: "MZ 7x0, MX 7 (MZ 770 …)", beispiel: "MZ 770",
        aufloesung: Aufloesung(x: 300, y: 600), trommeln: 2,
        formatPPDs: ["RA3", "RA4", "RA4_landscape", "RA5", "RA5_landscape", "RA6",
                     "RB4", "RB5", "RB5_landscape", "RB6", "RB6_landscape",
                     "RFoolscap", "RTabloid", "RLegal", "RLetter", "RLetter_landscape",
                     "RStatement", "RStatement_landscape"],
        muster: ["MZ 7", "MX 7"], warteschlange: "RISO_MZ_770", sperre: nil)

    static let alle = [ez5, sf9, mz7]
    static let vorgabe = ez5

    static func mit(id: String) -> Geraeteprofil? { alle.first { $0.id == id } }

    var formate: [Papierformat] {
        guard let formatPPDs else { return Papierformat.alle }
        return Papierformat.alle.filter { formatPPDs.contains($0.ppd) }
    }

    func erlaubt(_ ppd: String) -> Bool {
        if Papierformat.istFrei(ppd) { return Papierformat.mit(ppd: ppd) != nil }
        return formatPPDs?.contains(ppd) ?? (Papierformat.mit(ppd: ppd) != nil)
    }

    func naechstesFormat(zu f: Papierformat) -> Papierformat {
        if erlaubt(f.ppd) { return f }
        let liste = formate
        let quer = f.breite100 > f.laenge100
        let gleicheLage = liste.filter { ($0.breite100 > $0.laenge100) == quer }
        let kandidaten = gleicheLage.isEmpty ? liste : gleicheLage
        return kandidaten.min {
            abs($0.breite100 - f.breite100) + abs($0.laenge100 - f.laenge100)
                < abs($1.breite100 - f.breite100) + abs($1.laenge100 - f.laenge100)
        } ?? f
    }

    func angepasst(_ l: Layout) -> (layout: Layout, hinweis: String?) {
        guard let ppd = l.formatPPD, !erlaubt(ppd), let f = Papierformat.mit(ppd: ppd) else { return (l, nil) }
        var neu = l
        let n = naechstesFormat(zu: f)
        neu.formatPPD = n.ppd
        return (neu, String(localized: "„\(f.name)“ gibt es beim \(name) nicht; gewählt ist \(n.name)."))
    }

    var rechenaufloesung: Aufloesung {
        Self.kernAufloesungen.contains(aufloesung) ? aufloesung : .ez
    }

    static let kernAufloesungen: Set<Aufloesung> = [.ez, .sf]

    var langerName: String { "\(name) – \(geraete)" }

    var protokollText: String {
        "\(name) (\(geraete)), \(aufloesung) am Gerät, gerechnet mit \(rechenaufloesung), "
            + "\(trommeln) Trommel\(trommeln == 1 ? "" : "n"), \(formate.count) Formate"
            + (sperre == nil ? "" : ", Drucken noch gesperrt")
    }

    enum Erkennung: Hashable, Sendable {
        case erkannt(Geraeteprofil, mdl: String, muster: String)
        case unbekannt(mdl: String?, kennung: String)
        case nichtGelesen(String)

        var profil: Geraeteprofil? {
            if case .erkannt(let p, _, _) = self { return p }
            return nil
        }

        var text: String {
            switch self {
            case .erkannt(let p, let mdl, let m):
                "erkannt: \(p.name) (MDL „\(mdl)“, Muster „\(m)“)"
            case .unbekannt(let mdl, let k):
                mdl.map { "nicht erkannt: MDL „\($0)“ passt zu keinem Profil" }
                    ?? "nicht erkannt: keine MDL in der Kennung „\(k)“"
            case .nichtGelesen(let warum):
                "Kennung nicht gelesen: \(warum)"
            }
        }
    }

    static func mdl(_ kennung: String) -> String? {
        for feld in kennung.split(separator: ";") {
            let teile = feld.split(separator: ":", maxSplits: 1)
            guard teile.count == 2 else { continue }
            let schluessel = teile[0].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if schluessel == "MDL" || schluessel == "MODEL" {
                return teile[1].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func normiert(_ s: String) -> String {
        s.uppercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "_" }
    }

    static func erkennen(kennung: String?) -> Erkennung {
        guard let kennung else { return .nichtGelesen("keine Antwort auf GET_DEVICE_ID") }
        let mdl = mdl(kennung)
        let such = normiert(mdl ?? kennung)
        var treffer: [(Geraeteprofil, String)] = []
        for p in alle {
            if let m = p.muster.first(where: { such.contains(normiert($0)) }) { treffer.append((p, m)) }
        }
        guard treffer.count == 1, let (p, m) = treffer.first else {
            return .unbekannt(mdl: mdl, kennung: kennung)
        }
        return .erkannt(p, mdl: mdl ?? kennung, muster: m)
    }
}

nonisolated enum Geraetewahl: Hashable, Sendable {
    case automatisch
    case fest(Geraeteprofil)

    static let schluessel = "geraet"
    static let zuletztSchluessel = "geraetZuletztErkannt"

    init?(text: String) {
        if text == "auto" { self = .automatisch } else if let p = Geraeteprofil.mit(id: text) { self = .fest(p) } else { return nil }
    }

    var text: String {
        switch self {
        case .automatisch: "auto"
        case .fest(let p): p.id
        }
    }

    static var gespeichert: Geraetewahl {
        UserDefaults.standard.string(forKey: schluessel).flatMap(Geraetewahl.init(text:)) ?? .automatisch
    }

    static var zuletztErkannt: Geraeteprofil? {
        if let s = ProcessInfo.processInfo.environment["RISO_ZULETZT"], !s.isEmpty { return Geraeteprofil.mit(id: s) }
        return UserDefaults.standard.string(forKey: zuletztSchluessel).flatMap(Geraeteprofil.mit(id:))
    }

    static func zuletztMerken(_ p: Geraeteprofil) {
        if ProcessInfo.processInfo.environment["RISO_ZULETZT"]?.isEmpty == false { return }
        UserDefaults.standard.set(p.id, forKey: zuletztSchluessel)
    }
}

nonisolated struct Geraetebestimmung: Hashable, Sendable {
    enum Quelle: Hashable, Sendable {
        case vonHand, erkannt, zuletztErkannt, vorgabe
        case nichtErkannt
    }

    let wahl: Geraetewahl
    let profil: Geraeteprofil
    let quelle: Quelle
    let grund: String
    let abweichung: Geraeteprofil?

    var nichtErkannt: Bool { quelle == .nichtErkannt }

    var sperre: String? {
        if nichtErkannt {
            return String(localized: "Gerät nicht erkannt, bitte oben unter „Gerät“ wählen. Bis dahin zeigt die Vorschau den \(profil.name).")
        }
        return profil.sperre
    }

    static func bestimmen(wahl: Geraetewahl, risoDa: Bool, erkennung: Geraeteprofil.Erkennung?,
                          zuletzt: Geraeteprofil?) -> Geraetebestimmung {
        let rueckfall = zuletzt ?? .vorgabe
        let rueckQuelle: Quelle = zuletzt != nil ? .zuletztErkannt : .vorgabe
        let rueckText = zuletzt != nil ? "\(rueckfall.name), zuletzt erkannt" : "\(rueckfall.name), Vorgabe (noch keins erkannt)"
        switch wahl {
        case .fest(let p):
            let erkannt = risoDa ? erkennung?.profil : nil
            let anders = erkannt.flatMap { $0 == p ? nil : $0 }
            var g = "von Hand gewählt"
            if let anders { g += "; am USB steckt ein \(anders.name)" }
            return Geraetebestimmung(wahl: wahl, profil: p, quelle: .vonHand, grund: g, abweichung: anders)
        case .automatisch:
            guard risoDa else {
                return Geraetebestimmung(wahl: wahl, profil: rueckfall, quelle: rueckQuelle,
                                         grund: "automatisch, kein Riso am USB: \(rueckText)", abweichung: nil)
            }
            guard let e = erkennung else {
                return Geraetebestimmung(wahl: wahl, profil: rueckfall, quelle: rueckQuelle,
                                         grund: "automatisch, Kennung noch nicht gelesen: \(rueckText)", abweichung: nil)
            }
            switch e {
            case .erkannt(let p, _, _):
                return Geraetebestimmung(wahl: wahl, profil: p, quelle: .erkannt,
                                         grund: "automatisch, " + e.text, abweichung: nil)
            case .unbekannt:
                return Geraetebestimmung(wahl: wahl, profil: rueckfall, quelle: .nichtErkannt,
                                         grund: "automatisch, \(e.text); Vorschau mit \(rueckText), Drucken gesperrt",
                                         abweichung: nil)
            case .nichtGelesen:
                return Geraetebestimmung(wahl: wahl, profil: rueckfall, quelle: rueckQuelle,
                                         grund: "automatisch, \(e.text): \(rueckText); vor dem Senden wird sie noch einmal gelesen",
                                         abweichung: nil)
            }
        }
    }

    var protokollText: String {
        "Geräteprofil \(profil.name) (\(grund)): \(profil.protokollText)"
            + (sperre.map { "\nDrucken gesperrt: \($0)" } ?? "")
    }

    var kurzText: String {
        switch quelle {
        case .vonHand: String(localized: "\(profil.name) (von Hand gewählt)")
        case .erkannt: String(localized: "\(profil.name) (erkannt am USB)")
        case .zuletztErkannt: String(localized: "\(profil.name) (zuletzt angeschlossen)")
        case .vorgabe: String(localized: "\(profil.name) (Vorgabe)")
        case .nichtErkannt: String(localized: "Gerät nicht erkannt, Vorschau mit \(profil.name)")
        }
    }

    func pruefenVorDemSenden(_ e: Geraeteprofil.Erkennung) -> USBFehler? {
        guard case .automatisch = wahl else { return nil }
        switch e {
        case .erkannt(let p, _, _): return p == profil ? nil : .anderesGeraet(erkannt: p.name, gerechnet: profil.name)
        case .unbekannt(let mdl, let k): return .nichtErkannt(mdl ?? k)
        case .nichtGelesen: return nil
        }
    }
}

nonisolated final class Geraetestand: @unchecked Sendable {
    static let shared = Geraetestand()
    private let sperre = NSLock()
    private var _bestimmung: Geraetebestimmung?

    var bestimmung: Geraetebestimmung? {
        get { sperre.withLock { _bestimmung } }
        set { sperre.withLock { _bestimmung = newValue } }
    }

    var profil: Geraeteprofil { bestimmung?.profil ?? .vorgabe }
}
