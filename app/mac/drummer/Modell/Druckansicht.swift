import Foundation

nonisolated enum Vorschauansicht: String, CaseIterable, Sendable {
    case master
    case druck

    var name: String {
        switch self {
        case .master: String(localized: "Master")
        case .druck: String(localized: "Druck")
        }
    }
}

nonisolated enum Druckansicht {
    static let schluessel = "druckansichtGruppe"
    static let ansichtSchluessel = "vorschauAnsicht"
    static let messungSchluessel = "zulaufGemessen"
    static let altSchluessel = "vorschauZulauf"

    static let geschaetzt = Rasterwahl().zulauf
    static let messbereich = 5...100

    struct Stand: Equatable, Sendable {
        var an = false
        var ansicht = Vorschauansicht.master
    }

    static func stand(_ d: UserDefaults) -> Stand {
        guard d.object(forKey: schluessel) != nil else {
            return d.bool(forKey: altSchluessel) ? Stand(an: true, ansicht: .druck) : Stand()
        }
        return Stand(an: d.bool(forKey: schluessel),
                     ansicht: d.string(forKey: ansichtSchluessel).flatMap(Vorschauansicht.init) ?? .master)
    }

    static func geladen() -> Stand {
        let d = UserDefaults.standard
        let s = stand(d)
        #if DEBUG
        if ProcessInfo.processInfo.environment["RISO_FENSTERFOTO"] != nil { return s }
        #endif
        if d.object(forKey: altSchluessel) != nil {
            d.set(s.an, forKey: schluessel)
            d.set(s.ansicht.rawValue, forKey: ansichtSchluessel)
            d.removeObject(forKey: altSchluessel)
        }
        return s
    }

    static func messungen() -> [String: Int] {
        let roh = UserDefaults.standard.dictionary(forKey: messungSchluessel) ?? [:]
        return roh.compactMapValues { ($0 as? NSNumber)?.intValue }.filter { messbereich.contains($0.value) }
    }
}
