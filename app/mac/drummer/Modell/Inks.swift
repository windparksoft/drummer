import Foundation

nonisolated struct Ink: Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let farbe: UInt32
    let code: Int

    var hex: String { String(format: "#%06X", farbe) }
    var r: Double { Double((farbe >> 16) & 0xff) / 255 }
    var g: Double { Double((farbe >> 8) & 0xff) / 255 }
    var b: Double { Double(farbe & 0xff) / 255 }

    var protokollText: String { "\(name) \(hex), Code \(code)" }

    static let eigenID = "eigen"
    static let eigeneVorsilbe = "ink-"
    var istEigene: Bool { id.hasPrefix(Self.eigeneVorsilbe) }

    static func eigene(id: String = eigeneVorsilbe + UUID().uuidString.lowercased(), name: String,
                       farbe: UInt32) -> Ink {
        Ink(id: id, name: name, farbe: farbe & 0xFFFFFF, code: custom.code)
    }

    static func vergleichsname(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces).lowercased()
        if t.hasPrefix("riso ") { t.removeFirst(5) }
        return t.trimmingCharacters(in: .whitespaces)
    }

    static func farbe(hex: String) -> UInt32? {
        var t = hex.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#") { t.removeFirst() }
        guard t.count == 6, let v = UInt32(t, radix: 16) else { return nil }
        return v
    }
    static let altVioletID = "violet"

    static let custom = Ink(id: eigenID, name: "Custom", farbe: 0x000000, code: 1063)

    static let standard: [Ink] = [
        Ink(id: "black", name: "Black", farbe: 0x000000, code: 1001),
        Ink(id: "blue", name: "Blue", farbe: 0x0078BF, code: 1004),
        Ink(id: "brightred", name: "Bright Red", farbe: 0xF15060, code: 1012),
        Ink(id: "brown", name: "Brown", farbe: 0x925F52, code: 1005),
        Ink(id: "burgundy", name: "Burgundy", farbe: 0x914E72, code: 1015),
        Ink(id: "flatgold", name: "Flat Gold", farbe: 0xBB8B41, code: 1021),
        Ink(id: "fluopink", name: "Fluorescent Pink", farbe: 0xFF48B0, code: 1017),
        Ink(id: "green", name: "Green", farbe: 0x00A95C, code: 1006),
        Ink(id: "huntergreen", name: "Hunter Green", farbe: 0x407060, code: 1020),
        Ink(id: "lightgray", name: "Light Gray", farbe: 0x88898A, code: 1009),
        Ink(id: "marinered", name: "Marine Red", farbe: 0xD2515E, code: 1013),
        Ink(id: "mediumblue", name: "Medium Blue", farbe: 0x3255A4, code: 1011),
        Ink(id: "orange", name: "Orange", farbe: 0xFF6C2F, code: 1019),
        Ink(id: "purple", name: "Purple", farbe: 0x765BA7, code: 1014),
        Ink(id: "red", name: "Red", farbe: 0xFF665E, code: 1003),
        Ink(id: "federalblue", name: "Riso-Federal Blue", farbe: 0x3D5588, code: 1010),
        Ink(id: "teal", name: "Teal", farbe: 0x00838A, code: 1016),
        Ink(id: "yellow", name: "Yellow", farbe: 0xFFE800, code: 1007),
        Ink(id: "gray", name: "Gray", farbe: 0x928D88, code: 1008),
        Ink(id: "fluogreen", name: "Fluorescent Green", farbe: 0x44D62C, code: 1018),
        Ink(id: "fluoorange", name: "Fluorescent Orange", farbe: 0xFF7477, code: 1022),
        Ink(id: "crimson", name: "Crimson", farbe: 0xE45D50, code: 1023),
    ]

    static func zumCode(_ code: Int) -> Ink? {
        guard riso_farbcode_gueltig(Int32(code)) != 0 else { return nil }
        if code == 1063 { return custom }
        return standard.first { $0.code == code }
            ?? Ink(id: "code\(code)", name: "Code \(code)", farbe: 0x808080, code: code)
    }

    static let schwarz = standard[0]
    static let rot = standard.first { $0.id == "red" }!
}

nonisolated struct InkListe: Hashable, Sendable {
    var angehakt: Set<String> = [Ink.schwarz.id, Ink.rot.id]
    var eigene: [Ink] = []

    var alle: [Ink] { Ink.standard + eigene + [Ink.custom] }

    var zurWahl: [Ink] {
        let l = alle.filter { angehakt.contains($0.id) }
        return l.isEmpty ? [Ink.schwarz] : l
    }

    func ink(id: String) -> Ink? { alle.first { $0.id == id } }

    func gewaehlt(_ id: String) -> Ink {
        if angehakt.contains(id), let i = ink(id: id) { return i }
        return zurWahl[0]
    }

    mutating func haken(_ id: String, an: Bool) {
        if an { angehakt.insert(id) } else if angehakt.count > 1 { angehakt.remove(id) }
    }

    var protokollText: String {
        "Inks zur Wahl: " + zurWahl.map(\.protokollText).joined(separator: "; ")
            + (eigene.isEmpty ? "" : "\nEigene Inks: " + eigene.map(\.protokollText).joined(separator: "; "))
    }

    @discardableResult
    mutating func eigeneHinzufuegen(name: String, farbe: UInt32) -> String {
        var n = name
        var k = 2
        while !nameFrei(n, ohne: nil) {
            n = "\(name) \(k)"
            k += 1
        }
        let ink = Ink.eigene(name: n, farbe: farbe)
        eigene.append(ink)
        angehakt.insert(ink.id)
        return ink.id
    }

    @discardableResult
    mutating func eigeneAendern(_ id: String, name: String? = nil, farbe: UInt32? = nil) -> Bool {
        guard let i = eigene.firstIndex(where: { $0.id == id }) else { return false }
        let alt = eigene[i]
        var neuerName = alt.name
        if let name {
            let n = name.trimmingCharacters(in: .whitespaces)
            guard nameFrei(n, ohne: id) else { return false }
            neuerName = n
        }
        eigene[i] = Ink.eigene(id: id, name: neuerName, farbe: farbe ?? alt.farbe)
        return true
    }

    mutating func eigeneEntfernen(_ id: String) {
        eigene.removeAll { $0.id == id }
        angehakt.remove(id)
        if angehakt.isEmpty { angehakt = [Ink.schwarz.id] }
    }

    func nameFrei(_ name: String, ohne id: String?) -> Bool {
        let n = Ink.vergleichsname(name)
        guard !n.isEmpty else { return false }
        return !alle.contains { $0.id != id && Ink.vergleichsname($0.name) == n }
    }

    private static let angehaktSchluessel = "inksAngehakt"
    private static let eigeneSchluessel = "eigeneInks"

    static func geladen() -> InkListe {
        aus { UserDefaults.standard.object(forKey: $0) }
    }

    static func aus(_ wert: (String) -> Any?) -> InkListe {
        var l = InkListe()
        if let liste = wert(eigeneSchluessel) as? [[String: Any]] {
            for e in liste {
                guard let id = e["id"] as? String, id.hasPrefix(Ink.eigeneVorsilbe),
                      let name = e["name"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty,
                      let farbe = (e["farbe"] as? String).flatMap(Ink.farbe(hex:)),
                      !l.eigene.contains(where: { $0.id == id })
                else { continue }
                l.eigene.append(Ink.eigene(id: id, name: name, farbe: farbe))
            }
        }
        if let a = wert(angehaktSchluessel) as? [String] {
            let bekannt = Set(l.alle.map(\.id))
            var s = Set(a).intersection(bekannt)
            if a.contains(Ink.altVioletID) { s.insert(Ink.eigenID) }
            if !s.isEmpty { l.angehakt = s }
        }
        return l
    }

    var werte: [String: Any] {
        [Self.angehaktSchluessel: alle.map(\.id).filter { angehakt.contains($0) },
         Self.eigeneSchluessel: eigene.map { ["id": $0.id, "name": $0.name, "farbe": $0.hex] }]
    }

    func sichern() {
        if Einstellungssatz.nurImSpeicher { return }
        for (k, v) in werte { UserDefaults.standard.set(v, forKey: k) }
    }
}

nonisolated struct Trommelwahl: Hashable, Sendable {
    var trommel = 1
    var ink1 = Ink.schwarz.id
    var ink2 = Ink.rot.id

    func ink(_ nummer: Int, in liste: InkListe) -> Ink {
        liste.gewaehlt(nummer == 2 ? ink2 : ink1)
    }

    func auftrag(profil: Geraeteprofil, inks: InkListe, zweifarbig: Bool = false) -> Farbauftrag {
        if profil.trommeln >= 2 && zweifarbig {
            return Farbauftrag(trommel: 0, ink: ink(1, in: inks), zweifarbig: true, ink2: ink(2, in: inks))
        }
        if profil.trommeln >= 2 {
            let t = trommel == 2 ? 2 : 1
            return Farbauftrag(trommel: t, ink: ink(t, in: inks))
        }
        return Farbauftrag(trommel: 0, ink: ink(1, in: inks))
    }

    private static let trommelSchluessel = "trommel"
    private static let ink1Schluessel = "inkTrommel1"
    private static let ink2Schluessel = "inkTrommel2"

    static func geladen() -> Trommelwahl {
        var t = Trommelwahl()
        let d = UserDefaults.standard
        if d.integer(forKey: trommelSchluessel) == 2 { t.trommel = 2 }
        if let s = d.string(forKey: ink1Schluessel) { t.ink1 = s }
        if let s = d.string(forKey: ink2Schluessel) { t.ink2 = s }
        if t.ink1 == Ink.altVioletID { t.ink1 = Ink.eigenID }
        if t.ink2 == Ink.altVioletID { t.ink2 = Ink.eigenID }
        return t
    }

    func sichern() {
        if Einstellungssatz.nurImSpeicher { return }
        let d = UserDefaults.standard
        d.set(trommel, forKey: Self.trommelSchluessel)
        d.set(ink1, forKey: Self.ink1Schluessel)
        d.set(ink2, forKey: Self.ink2Schluessel)
    }
}

nonisolated struct Farbauftrag: Hashable, Sendable {
    let trommel: Int
    let ink: Ink
    var zweifarbig = false
    var ink2: Ink = .rot

    static let vorgabe = Farbauftrag(trommel: 0, ink: .schwarz)

    var farbcode: Int { trommel == 0 && !zweifarbig ? 1001 : ink.code }

    func ink(trommel t: Int) -> Ink { zweifarbig && t == 2 ? ink2 : ink }

    var protokollText: String {
        if zweifarbig {
            return "zweifarbig (RISOs Trennart „Use color separated data“): Trommel 1 Ink \(ink.protokollText), "
                + "Trommel 2 Ink \(ink2.protokollText); im Strom Farbcodes \(ink.code) und \(ink2.code)"
        }
        return trommel == 0
            ? "einfarbig, Ink in der Trommel \(ink.protokollText) (nur fürs Protokoll; im Strom Farbcode 1001)"
            : "nur Trommel \(trommel) (RISOs „Nur Farbe \(trommel)“), Ink \(ink.protokollText); im Strom Farbcode \(farbcode)"
    }
}
