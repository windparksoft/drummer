import Foundation
import Observation

nonisolated struct VerlaufEintrag: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var zeit: Date
    var master: Int
    var testseite = false
    var art: String? = nil
    var geraet: String

    var blatt: Sonderblatt.Art? { testseite ? .testseite : art.flatMap(Sonderblatt.Art.init) }
}

@Observable
final class Verlauf {
    static let shared = Verlauf()

    static let ordnername = "drummer"
    static let dateiname = "Verlauf.json"

    private(set) var eintraege: [VerlaufEintrag] = []
    var nurImSpeicher = false
    private var geladen = false

    static var datei: URL {
        let ordner: URL
        if let s = ProcessInfo.processInfo.environment["RISO_VERLAUF_ORDNER"], !s.isEmpty {
            ordner = URL(fileURLWithPath: s, isDirectory: true)
        } else {
            ordner = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
                .appendingPathComponent(ordnername, isDirectory: true)
        }
        return ordner.appendingPathComponent(dateiname)
    }

    nonisolated static func master(seiten: Int, zweifarbig: Bool) -> Int {
        zweifarbig ? (seiten + 1) / 2 * 2 : seiten
    }

    func laden() {
        guard !geladen else { return }
        geladen = true
        guard !nurImSpeicher, let daten = try? Data(contentsOf: Self.datei) else { return }
        do {
            eintraege = try Self.dekodierer.decode([VerlaufEintrag].self, from: daten).sorted { $0.zeit > $1.zeit }
            if Self.mitDateinamen(daten) {
                sichern()
                Protokoll.shared.schreib(.app, "Verlauf: Dateinamen aus der Datei entfernt")
            }
        } catch {
            Protokoll.shared.schreib(.app, "Verlauf nicht lesbar: \(error.localizedDescription)", stufe: .warnung)
        }
    }

    private static func mitDateinamen(_ daten: Data) -> Bool {
        guard let liste = try? JSONSerialization.jsonObject(with: daten) as? [[String: Any]] else { return false }
        return liste.contains { $0["name"] != nil }
    }

    func eintragen(master: Int, blatt: Sonderblatt.Art? = nil, geraet: String) {
        laden()
        let e = VerlaufEintrag(zeit: Date(), master: master, testseite: blatt == .testseite,
                               art: blatt == .testseite ? nil : blatt?.rawValue, geraet: geraet)
        eintraege.insert(e, at: 0)
        Protokoll.shared.schreib(.app, "Verlauf: \(master) Master\(blatt.map { " (\($0.rawValue.capitalized))" } ?? ""), \(geraet)")
        sichern()
    }

    private func sichern() {
        guard !nurImSpeicher else { return }
        let ziel = Self.datei
        do {
            try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.kodierer.encode(eintraege).write(to: ziel, options: .atomic)
        } catch {
            Protokoll.shared.schreib(.app, "Verlauf nicht gesichert: \(error.localizedDescription)", stufe: .warnung)
        }
    }

    private static let kodierer: JSONEncoder = {
        let k = JSONEncoder()
        k.dateEncodingStrategy = .iso8601
        k.outputFormatting = [.prettyPrinted, .sortedKeys]
        return k
    }()
    private static let dekodierer: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    struct Tag: Identifiable {
        let datum: Date
        let eintraege: [VerlaufEintrag]
        var id: Date { datum }
        var summe: Int { eintraege.reduce(0) { $0 + $1.master } }
    }

    struct Woche: Identifiable {
        let beginn: Date
        let nummer: Int
        let tage: [Tag]
        var id: Date { beginn }
        var summe: Int { tage.reduce(0) { $0 + $1.summe } }
        var ende: Date { Verlauf.kalender.date(byAdding: .day, value: 6, to: beginn) ?? beginn }
    }

    struct Jahr: Identifiable {
        let jahr: Int
        let wochen: [Woche]
        var id: Int { jahr }
        var summe: Int { wochen.reduce(0) { $0 + $1.summe } }
    }

    static var kalender: Calendar {
        var k = Calendar(identifier: .iso8601)
        k.timeZone = .current
        return k
    }

    var wochen: [Woche] {
        let k = Self.kalender
        let nachTag = Dictionary(grouping: eintraege) { k.startOfDay(for: $0.zeit) }
        let tage = nachTag.map { Tag(datum: $0.key, eintraege: $0.value.sorted { $0.zeit > $1.zeit }) }
        let nachWoche = Dictionary(grouping: tage) { k.dateInterval(of: .weekOfYear, for: $0.datum)?.start ?? $0.datum }
        return nachWoche.map { beginn, tage in
            Woche(beginn: beginn, nummer: k.component(.weekOfYear, from: beginn),
                  tage: tage.sorted { $0.datum > $1.datum })
        }
        .sorted { $0.beginn > $1.beginn }
    }

    var jahre: [Jahr] {
        let k = Self.kalender
        return Dictionary(grouping: wochen) { k.component(.yearForWeekOfYear, from: $0.beginn) }
            .map { Jahr(jahr: $0.key, wochen: $0.value) }
            .sorted { $0.jahr > $1.jahr }
    }

    var summe: Int { eintraege.reduce(0) { $0 + $1.master } }

    #if DEBUG
    func testdatenSetzen() {
        nurImSpeicher = true
        geladen = true
        let k = Self.kalender
        let heute = k.startOfDay(for: Date())
        let liste: [(tag: Int, stunde: Int, minute: Int, sekunde: Int, master: Int, test: Bool, geraet: String)] = [
            (0, 9, 12, 4, 1, true, "EZ 5"),
            (0, 9, 20, 31, 1, false, "EZ 5"),
            (0, 14, 9, 12, 1, false, "EZ 5"),
            (0, 14, 11, 40, 1, false, "EZ 5"),
            (0, 14, 12, 55, 1, false, "EZ 5"),
            (1, 11, 41, 7, 2, false, "MZ 7"),
            (3, 16, 2, 18, 1, false, "MZ 7"),
            (8, 10, 30, 2, 1, false, "EZ 5"),
            (8, 10, 31, 15, 1, false, "EZ 5"),
            (9, 15, 55, 49, 1, true, "SF 9"),
            (9, 16, 10, 3, 3, false, "SF 9"),
            (17, 12, 0, 26, 1, false, "EZ 5"),
            (340, 10, 15, 0, 2, false, "EZ 5"),
            (345, 9, 3, 33, 1, true, "EZ 5"),
            (345, 17, 40, 9, 1, false, "EZ 5"),
        ]
        eintraege = liste.compactMap { e in
            guard let tag = k.date(byAdding: .day, value: -e.tag, to: heute),
                  let zeit = k.date(bySettingHour: e.stunde, minute: e.minute, second: e.sekunde, of: tag) else { return nil }
            return VerlaufEintrag(zeit: zeit, master: e.master, testseite: e.test, geraet: e.geraet)
        }
        .sorted { $0.zeit > $1.zeit }
    }
    #endif
}
