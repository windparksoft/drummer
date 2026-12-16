import Foundation
import Observation

nonisolated struct Versionsnummer: Comparable, Sendable {
    let text: String
    private let teile: [Int]

    init?(_ roh: String) {
        let t = roh.hasPrefix("v") ? String(roh.dropFirst()) : roh
        let stuecke = t.split(separator: ".", omittingEmptySubsequences: false)
        guard stuecke.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }) else { return nil }
        var zahlen = stuecke.compactMap { Int($0) }
        guard zahlen.count == stuecke.count else { return nil }
        while zahlen.count > 1, zahlen.last == 0 { zahlen.removeLast() }
        text = t
        teile = zahlen
    }

    static func == (a: Self, b: Self) -> Bool { a.teile == b.teile }
    static func < (a: Self, b: Self) -> Bool { a.teile.lexicographicallyPrecedes(b.teile) }
}

@Observable
final class Versionspruefung {
    static let shared = Versionspruefung()

    nonisolated static let schluessel = "neueVersionSuchen"
    nonisolated static let weggeklicktSchluessel = "neueVersionWeggeklickt"

    nonisolated static let download = URL(string: "https://github.com/windparksoft/drummer/releases/latest/download/drummer.dmg")!
    private nonisolated static let abfrage = URL(string: "https://api.github.com/repos/windparksoft/drummer/releases/latest")!

    private(set) var neue: String?
    private var weggeklickt: String?
    @ObservationIgnored private var nurImSpeicher = false

    private init() {
        weggeklickt = UserDefaults.standard.string(forKey: Self.weggeklicktSchluessel)
    }

    var banner: String? { neue == weggeklickt ? nil : neue }

    static var an: Bool { UserDefaults.standard.bool(forKey: schluessel) }

    func beimStart() {
        guard Self.an else { return }
        Task { await suchen() }
    }

    func umgeschaltet(_ an: Bool) {
        Protokoll.shared.schreib(.app, "Einstellung: Nach neuer Version suchen \(an ? "an" : "aus")")
        if an { Task { await suchen() } } else { neue = nil }
    }

    func wegklicken() {
        weggeklickt = neue
        if !nurImSpeicher { UserDefaults.standard.set(neue, forKey: Self.weggeklicktSchluessel) }
    }

    private func suchen() async {
        let eigene = Self.eigeneVersion
        do {
            let gefunden = try Self.neuere(als: eigene, antwort: try await Self.fragen())
            guard Self.an || nurImSpeicher else { return }
            neue = gefunden
            Protokoll.shared.schreib(.app, gefunden.map { "Neue Version \($0) gefunden, hier läuft \(eigene)" }
                ?? "Keine neuere Version als \(eigene)")
        } catch {
            Protokoll.shared.schreib(.app, "Suche nach neuer Version ging nicht: \(error.localizedDescription)")
        }
    }

    private static var eigeneVersion: String {
        #if DEBUG
        if let v = ProcessInfo.processInfo.environment["RISO_EIGENE_VERSION"] { return v }
        #endif
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    nonisolated enum Fehler: LocalizedError {
        case rueckgabe(Int), antwort

        var errorDescription: String? {
            switch self {
            case .rueckgabe(let r): "GitHub antwortet mit \(r)"
            case .antwort: "Antwort von GitHub nicht verstanden"
            }
        }
    }

    private nonisolated static func fragen() async throws -> Data {
        let k = URLSessionConfiguration.ephemeral
        k.timeoutIntervalForRequest = 15
        k.urlCache = nil
        k.httpShouldSetCookies = false
        let sitzung = URLSession(configuration: k)
        defer { sitzung.finishTasksAndInvalidate() }
        var anfrage = URLRequest(url: abfrage)
        anfrage.setValue("drummer", forHTTPHeaderField: "User-Agent")
        anfrage.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (daten, antwort) = try await sitzung.data(for: anfrage)
        let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Fehler.rueckgabe(code) }
        return daten
    }

    private nonisolated struct Release: Decodable {
        struct Datei: Decodable { let name: String; let state: String }
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Datei]
    }

    nonisolated static func neuere(als eigene: String, antwort: Data) throws -> String? {
        guard let r = try? JSONDecoder().decode(Release.self, from: antwort),
              let neu = Versionsnummer(r.tag_name), let alt = Versionsnummer(eigene) else { throw Fehler.antwort }
        let dmg = download.lastPathComponent
        guard !r.draft, !r.prerelease, r.assets.contains(where: { $0.name == dmg && $0.state == "uploaded" }),
              neu > alt else { return nil }
        return neu.text
    }

    #if DEBUG
    func fuerFoto() { nurImSpeicher = true }

    func fotoSetzen(_ version: String) { neue = version }

    func fotoSuchen() { Task { await suchen() } }
    #endif
}
