import CoreGraphics
import Foundation

nonisolated enum PDFFarbe: Hashable, Sendable, Comparable {
    case schmuck(String)
    case uebrige

    var name: String {
        switch self {
        case .schmuck(let n): n
        case .uebrige: String(localized: "Übrige Farben")
        }
    }

    var protokollName: String {
        switch self {
        case .schmuck(let n): "„\(n)“"
        case .uebrige: "Übrige"
        }
    }

    static func < (a: PDFFarbe, b: PDFFarbe) -> Bool {
        switch (a, b) {
        case (.schmuck(let x), .schmuck(let y)): x < y
        case (.schmuck, .uebrige): true
        default: false
        }
    }
}

nonisolated struct PDFFarbinfo: Hashable, Sendable, Identifiable {
    let farbe: PDFFarbe
    let ersatz: UInt32
    var id: PDFFarbe { farbe }
    var name: String { farbe.name }
    var muster: Ink { Ink(id: "pdf:" + farbe.protokollName, name: name, farbe: ersatz, code: 0) }

    static let uebrigeErsatz: UInt32 = 0x808080
}

nonisolated struct Farbanalyse: Sendable, Equatable {
    let farben: [PDFFarbinfo]
    let jeSeite: [Set<PDFFarbe>]

    var umschalter: Bool { jeSeite.contains { $0.count >= 2 } }

    func hatSchmuck(_ nr: Int) -> Bool {
        guard jeSeite.indices.contains(nr - 1) else { return false }
        return jeSeite[nr - 1].contains { $0 != .uebrige }
    }

    func farben(seite nr: Int) -> Set<PDFFarbe> {
        jeSeite.indices.contains(nr - 1) ? jeSeite[nr - 1] : []
    }

    func info(_ f: PDFFarbe) -> PDFFarbinfo? { farben.first { $0.farbe == f } }

    var protokollText: String {
        var z = ["Farben im PDF: " + (farben.isEmpty ? "keine"
            : farben.map { "\($0.farbe.protokollName) #\(String(format: "%06X", $0.ersatz))" }.joined(separator: ", "))]
        for (i, s) in jeSeite.enumerated().prefix(40) {
            z.append("  Seite \(i + 1): " + (s.isEmpty ? "leer" : s.sorted().map(\.protokollName).joined(separator: ", ")))
        }
        if jeSeite.count > 40 { z.append("  …") }
        z.append(umschalter ? "  Seiten | Farben wird angeboten" : "  keine Seite mit zwei Auszügen: nur Seiten")
        return z.joined(separator: "\n")
    }
}

nonisolated struct Auszugwahl: Hashable, Sendable {
    var farben: Set<PDFFarbe>?
    var ueberdrucken: Bool

    var leer: Bool { farben?.isEmpty ?? false }

    var protokollText: String {
        guard let farben else { return "ganze Seite" + (ueberdrucken ? ", alles überdruckt" : "") }
        if farben.isEmpty { return "keine Farbe (leerer Master)" }
        return farben.sorted().map(\.protokollName).joined(separator: " + ") + (ueberdrucken ? ", alles überdruckt" : "")
    }
}

nonisolated enum AuszugFehler: LocalizedError {
    case oeffnen(String)
    case rechnen(Int, String)

    var errorDescription: String? {
        switch self {
        case .oeffnen(let t): String(localized: "Die Farben des PDF ließen sich nicht lesen (\(t)).")
        case .rechnen(let s, let t): String(localized: "Der Auszug von Seite \(s) ließ sich nicht rechnen (\(t)).")
        }
    }
}

nonisolated final class Auszugdokument: @unchecked Sendable {
    private let d: OpaquePointer

    init(url: URL) throws {
        var fehler = [CChar](repeating: 0, count: 512)
        guard let d = auszug_oeffnen(url.path, &fehler, Int32(fehler.count)) else {
            throw AuszugFehler.oeffnen(String(decoding: fehler.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self))
        }
        self.d = d
    }

    deinit { auszug_schliessen(d) }

    private var letzterFehler: String { String(cString: auszug_fehler(d)) }

    func analysieren(abbrechen: () -> Bool = { false }) throws -> Farbanalyse {
        let n = Int(auszug_seitenzahl(d))
        guard n >= 0 else { throw AuszugFehler.oeffnen(letzterFehler) }
        var farben: [PDFFarbinfo] = []
        var jeSeite: [Set<PDFFarbe>] = []
        var puffer = [auszug_farbe](repeating: auszug_farbe(), count: 64)
        var uebrigeIrgendwo = false
        for s in 0..<n {
            if abbrechen() { throw KernFehler.abgebrochen }
            var uebrige: Int32 = 0
            let k = puffer.withUnsafeMutableBufferPointer {
                Int(auszug_farben(d, Int32(s), $0.baseAddress, Int32($0.count), &uebrige))
            }
            guard k >= 0 else { throw AuszugFehler.rechnen(s + 1, letzterFehler) }
            var hier = Set<PDFFarbe>()
            for i in 0..<k {
                let f = puffer[i]
                let name = withUnsafeBytes(of: f.name) { roh -> String in
                    let bytes = roh.bindMemory(to: UInt8.self).prefix { $0 != 0 }
                    return String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? "?"
                }
                guard f.benutzt != 0 else { continue }
                let farbe = PDFFarbe.schmuck(name)
                hier.insert(farbe)
                if !farben.contains(where: { $0.farbe == farbe }) {
                    farben.append(PDFFarbinfo(farbe: farbe, ersatz: f.ersatz))
                }
            }
            if uebrige != 0 {
                hier.insert(.uebrige)
                uebrigeIrgendwo = true
            }
            jeSeite.append(hier)
        }
        if uebrigeIrgendwo { farben.append(PDFFarbinfo(farbe: .uebrige, ersatz: PDFFarbinfo.uebrigeErsatz)) }
        return Farbanalyse(farben: farben, jeSeite: jeSeite)
    }

    func grau(seite nr: Int, wahl: Auszugwahl, matrizen: [CGAffineTransform],
              breite w: Int, hoehe h: Int) throws -> [UInt8] {
        var m: [Double] = []
        for t in matrizen { m += [t.a, t.b, t.c, t.d, t.tx, t.ty] }
        var px = [UInt8](repeating: 255, count: w * h)
        let schmuck = (wahl.farben ?? []).compactMap { f -> String? in
            if case .schmuck(let n) = f { return n }
            return nil
        }
        let uebrige: Int32 = wahl.farben?.contains(.uebrige) == true ? 1 : 0
        let ganz: Int32 = wahl.farben == nil ? 1 : 0
        let namen = schmuck.map { strdup($0) }
        defer { namen.forEach { free($0) } }
        let rc = namen.map { UnsafePointer($0) }.withUnsafeBufferPointer { n in
            px.withUnsafeMutableBufferPointer { p in
                auszug_rechnen(d, Int32(nr - 1), wahl.ueberdrucken ? 1 : 0, m, Int32(matrizen.count),
                               Int32(w), Int32(h), n.baseAddress, Int32(n.count), uebrige, ganz, p.baseAddress)
            }
        }
        guard rc == 0 else { throw AuszugFehler.rechnen(nr, letzterFehler) }
        return px
    }
}

nonisolated struct Seitenquelle: @unchecked Sendable {
    let dokument: CGPDFDocument
    let auszuege: Auszugdokument?
    let analyse: Farbanalyse?

    func ueberCoreGraphics(_ nr: Int, _ wahl: Auszugwahl?) -> Bool {
        guard let wahl, auszuege != nil, let analyse else { return true }
        guard let f = wahl.farben else { return !wahl.ueberdrucken || !analyse.hatSchmuck(nr) }
        return !analyse.hatSchmuck(nr) && f.contains(.uebrige)
    }

    func grau(_ nr: Int, wahl: Auszugwahl?, format f: Papierformat, layout: Layout,
              aufloesung aufl: Aufloesung) throws -> Graubild {
        guard let p = dokument.page(at: nr) else { throw KernFehler.rastern(nr) }
        if ueberCoreGraphics(nr, wahl) {
            guard let g = Raster.seite(p, format: f, layout: layout, aufloesung: aufl) else { throw KernFehler.rastern(nr) }
            return g
        }
        let (w, h) = f.rastermass(aufl)
        guard let wahl, let auszuege, !wahl.leer,
              wahl.farben == nil || !(wahl.farben ?? []).isDisjoint(with: analyse?.farben(seite: nr) ?? [])
        else {
            return Graubild(breite: w, hoehe: h, aufloesung: aufl, pixel: [UInt8](repeating: 255, count: w * h))
        }
        let l = Raster.lagen(p, format: f, layout: layout, aufloesung: aufl)
        var px = try auszuege.grau(seite: nr, wahl: wahl, matrizen: l.matrizen, breite: w, hoehe: h)
        Raster.markenZeichnen(l.marken, in: &px, breite: w, hoehe: h, format: f, aufloesung: aufl)
        return Graubild(breite: w, hoehe: h, aufloesung: aufl, pixel: px)
    }

    func vorschaubild(_ nr: Int, wahl: Auszugwahl, kante: Int) throws -> Bildbau.Uebersicht {
        guard let p = dokument.page(at: nr) else { throw KernFehler.rastern(nr) }
        let g = Raster.seitengroesse(p)
        let s = Double(kante) / max(g.width, g.height)
        let w = max(1, Int((g.width * s).rounded())), h = max(1, Int((g.height * s).rounded()))
        guard let auszuege, !wahl.leer else {
            return Bildbau.Uebersicht(breite: w, hoehe: h, grau: [UInt8](repeating: 255, count: w * h))
        }
        let px = try auszuege.grau(seite: nr, wahl: wahl, matrizen: [CGAffineTransform(scaleX: s, y: s)],
                                   breite: w, hoehe: h)
        return Bildbau.Uebersicht(breite: w, hoehe: h, grau: px)
    }
}

nonisolated enum Auszugplan {
    static func wahlen(seite nr: Int, analyse: Farbanalyse, trommel1: Set<PDFFarbe>, trommel2: Set<PDFFarbe>?,
                       ueberdrucken: Bool) -> [Auszugwahl] {
        let hier = analyse.farben(seite: nr)
        return ([trommel1] + (trommel2.map { [$0] } ?? [])).map {
            Auszugwahl(farben: $0.intersection(hier), ueberdrucken: ueberdrucken)
        }
    }

    static func druckbar(_ wahlen: [Auszugwahl]) -> Bool { wahlen.contains { !$0.leer } }

    static func stellen(seiten: [Int], analyse: Farbanalyse, trommel1: Set<PDFFarbe>, trommel2: Set<PDFFarbe>?,
                        ueberdrucken: Bool) -> (seiten: [Int], wahlen: [Auszugwahl]) {
        var s: [Int] = [], w: [Auszugwahl] = []
        for nr in seiten {
            let ws = wahlen(seite: nr, analyse: analyse, trommel1: trommel1, trommel2: trommel2, ueberdrucken: ueberdrucken)
            guard druckbar(ws) else { continue }
            s += Array(repeating: nr, count: ws.count)
            w += ws
        }
        return (s, w)
    }
}

nonisolated struct Farbzuordnung: Hashable, Sendable {
    var farbe: PDFFarbe?
    var inks: [PDFFarbe: String] = [:]

    static func vorbelegt(_ a: Farbanalyse, inks: [Ink]) -> Farbzuordnung {
        var z = Farbzuordnung(farbe: a.farben.first?.farbe)
        for f in a.farben {
            guard case .schmuck(let name) = f.farbe, let ink = inks.first(where: { passt(name, $0) }) else { continue }
            z.inks[f.farbe] = ink.id
        }
        return z
    }

    static func passt(_ name: String, _ ink: Ink) -> Bool {
        guard ink.id != Ink.eigenID else { return false }
        return Ink.vergleichsname(name) == Ink.vergleichsname(ink.name)
    }

    func farben(ink: Ink) -> Set<PDFFarbe> {
        Set(inks.filter { $0.value == ink.id }.keys)
    }
}
