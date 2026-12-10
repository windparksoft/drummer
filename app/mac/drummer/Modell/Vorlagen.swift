import Foundation
import UniformTypeIdentifiers

nonisolated extension UTType {
    static let risoVorlage = UTType(exportedAs: "de.windparksoft.drummer.vorlage", conformingTo: .json)
}

nonisolated struct Einstellungssatz: Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var raster: Rasterwahl?
    var blatt: Layout?
    var druck: Druckwahl?

    func gleicherInhalt(wie o: Einstellungssatz) -> Bool {
        raster == o.raster && blatt == o.blatt && druck == o.druck
    }

    var teile: String {
        [raster.map { _ in String(localized: "Raster") },
         blatt.map { _ in String(localized: "Blatt") },
         druck.map { _ in String(localized: "Drucken") }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    var beschreibung: String {
        var z: [String] = []
        if let r = raster {
            var t = "\(r.kurve.name), \(r.halbton.name)"
            if r.halbton == .gerastert {
                if r.form != .punkt { t += ", " + r.form.name }
                if r.smileyWirkt { t += ", " + r.smiley.name }
                else { t += r.lpiWirkt ? ", \(r.lpi) lpi, \(r.winkel)°" : ", \(r.winkel)°" }
                if r.winkelWirkt && r.winkel2 != Rasterwahl().winkel2 {
                    t += ", " + String(localized: "Trommel 2: \(r.winkel2)°")
                }
            }
            if r.halbton == .gekoernt { t += ", " + r.kornText }
            z.append(t)
        }
        if let b = blatt {
            var t = b.formatPPD.flatMap(Papierformat.mit(ppd:))?.name ?? String(localized: "Papier wie gewählt")
            if b.nutzen.anzahl > 1 { t += ", " + String(localized: "\(b.nutzen.spalten) × \(b.nutzen.reihen) Nutzen") }
            if b.nutzen.schnittmarken { t += ", " + String(localized: "Schnittmarken") }
            if !b.automatischDrehen { t += ", \(b.drehung)°" }
            z.append(t)
        }
        if let d = druck {
            var t = d.ablauf.name
            if d.zweifarbig { t += ", " + String(localized: "Zweifarbig") }
            if d.dichte != 0 { t += ", " + String(localized: "Dichte \(d.dichte)") }
            if d.zweifarbig && d.dichte2 != 0 { t += ", " + String(localized: "Dichte Trommel 2: \(d.dichte2)") }
            if d.tempo != 0 { t += ", " + String(localized: "Tempo \(d.tempo)") }
            if d.drehen180 { t += ", 180°" }
            z.append(t)
        }
        return z.joined(separator: "\n")
    }

    var dateiname: String {
        let n = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return n.isEmpty ? "Vorlage" : n
    }

    var geprueft: Einstellungssatz {
        var v = self
        v.name = String(v.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        if v.name.isEmpty { v.name = String(localized: "Vorlage") }
        v.raster = v.raster?.geprueft
        v.blatt = v.blatt?.geprueft
        v.druck = v.druck.map { var d = $0.geprueft; d.kopien = 1; return d }
        return v
    }
}

nonisolated extension Einstellungssatz: Codable {
    private enum CodingKeys: String, CodingKey { case id, name, raster, blatt, druck }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.wert(.id, sonst: UUID())
        name = c.wert(.name, sonst: "")
        raster = (try? c.decodeIfPresent(Rasterwahl.self, forKey: .raster)) ?? nil
        blatt = (try? c.decodeIfPresent(Layout.self, forKey: .blatt)) ?? nil
        druck = (try? c.decodeIfPresent(Druckwahl.self, forKey: .druck)) ?? nil
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(raster, forKey: .raster)
        try c.encodeIfPresent(blatt, forKey: .blatt)
        try c.encodeIfPresent(druck, forKey: .druck)
    }
}

nonisolated private struct Vorlagendatei: Codable {
    var art = Self.kennung
    var version = 1
    var vorlagen: [Einstellungssatz]

    static let kennung = "riso-druck-vorlagen"

    init(vorlagen: [Einstellungssatz]) { self.vorlagen = vorlagen }

    private enum CodingKeys: String, CodingKey { case art, version, vorlagen }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        art = try c.decode(String.self, forKey: .art)
        version = c.wert(.version, sonst: 1)
        vorlagen = try c.decode([Einstellungssatz].self, forKey: .vorlagen)
    }
}

nonisolated enum VorlagenFehler: LocalizedError {
    case keineVorlagen
    var errorDescription: String? { String(localized: "Die Datei enthält keine Vorlagen von drummer.") }
}

nonisolated extension Einstellungssatz {
    static func datei(_ liste: [Einstellungssatz]) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(Vorlagendatei(vorlagen: liste))
    }

    static func lesen(_ daten: Data) throws -> [Einstellungssatz] {
        let d = try JSONDecoder().decode(Vorlagendatei.self, from: daten)
        guard d.art == Vorlagendatei.kennung, !d.vorlagen.isEmpty else { throw VorlagenFehler.keineVorlagen }
        return d.vorlagen.map(\.geprueft)
    }

    private static let schluessel = "eigeneVorlagen"
    nonisolated(unsafe) static var nurImSpeicher = false

    static func geladen() -> [Einstellungssatz] {
        guard !nurImSpeicher, let d = UserDefaults.standard.data(forKey: schluessel),
              let liste = try? lesen(d) else { return [] }
        return liste
    }

    static func sichern(_ liste: [Einstellungssatz]) {
        if nurImSpeicher { return }
        if liste.isEmpty {
            UserDefaults.standard.removeObject(forKey: schluessel)
        } else if let d = try? datei(liste) {
            UserDefaults.standard.set(d, forKey: schluessel)
        }
    }
}
