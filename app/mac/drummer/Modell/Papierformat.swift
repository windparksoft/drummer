import CoreGraphics
import Foundation

nonisolated struct Papierformat: Identifiable, Hashable, Sendable {
    let ppd: String
    let breite100, laenge100: Int
    let mmBreite, mmLaenge: Int
    let randLinksPt, randObenPt, randUntenPt: Double
    let rasterBreite, rasterHoehe: Int
    let bildBreite, bildZeilen: Int
    let rasterBreite6x6, rasterHoehe6x6: Int
    var ptBreite = 0, ptLaenge = 0

    var id: String { ppd }
    var istFrei: Bool { Self.istFrei(ppd) }
    static func istFrei(_ ppd: String) -> Bool { ppd.hasPrefix("Custom.") }
    var breiteMM: Double { Double(breite100) / 100 }
    var laengeMM: Double { Double(laenge100) / 100 }
    var breitePt: Double { breiteMM * 72 / 25.4 }
    var laengePt: Double { laengeMM * 72 / 25.4 }
    var quer: Bool { ppd.hasSuffix("_landscape") }

    var name: String {
        if istFrei { return freierName }
        return quer ? String(localized: "\(groessenName) quer") : groessenName
    }

    private var freierName: String {
        let zahl = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        return "\(breiteMM.formatted(zahl)) × \(laengeMM.formatted(zahl)) mm"
    }

    var liegtQuer: Bool { breite100 > laenge100 }

    var groesse: String {
        istFrei ? Self.freieGroesse : ppd.lowercased().replacingOccurrences(of: "_landscape", with: "")
    }
    static let freieGroesse = "custom"

    var groessenLangName: String {
        if istFrei { return String(localized: "Benutzerdefiniert") }
        return "\(groessenName) (\(min(mmBreite, mmLaenge)) × \(max(mmBreite, mmLaenge)) mm)"
    }

    static func groessen(aus formate: [Papierformat]) -> [(groesse: String, formate: [Papierformat])] {
        var liste: [(groesse: String, formate: [Papierformat])] = []
        for f in formate {
            if let i = liste.firstIndex(where: { $0.groesse == f.groesse }) { liste[i].formate.append(f) }
            else { liste.append((f.groesse, [f])) }
        }
        return liste
    }

    var groessenName: String {
        if istFrei { return freierName }
        var stamm = String(ppd.dropFirst())
        if let q = stamm.range(of: "_landscape") { stamm.removeSubrange(q) }
        let namen = [
            "Postcard": String(localized: "Postkarte"), "EnvC4": String(localized: "Kuvert C4"),
            "EnvC5": String(localized: "Kuvert C5"), "EnvC6": String(localized: "Kuvert C6"),
            "EnvDL": String(localized: "Kuvert DL"), "Env9x12": String(localized: "Kuvert 9 × 12″"),
            "Env10x13": String(localized: "Kuvert 10 × 13″"), "Env10": String(localized: "Kuvert Nr. 10"),
            "EightK": "8K", "SixteenK": "16K", "SixTeenK": "16K",
        ]
        return namen[stamm] ?? stamm
    }

    var langerName: String {
        if istFrei { return String(localized: "Benutzerdefiniert (\(freierName))") }
        return "\(name) (\(mmBreite) × \(mmLaenge) mm)"
    }

    func passt(_ seite: CGSize) -> Bool {
        abs(seite.width * 25.4 / 72 - breiteMM) <= 2 && abs(seite.height * 25.4 / 72 - laengeMM) <= 2
    }

    static let alle: [Papierformat] = {
        var liste: [Papierformat] = []
        for i in 0..<riso_formate_anzahl() {
            var f = riso_format()
            guard riso_format_bei(i, &f) == 0, let ppd = f.ppd else { continue }
            liste.append(Papierformat(f, ppd: String(cString: ppd)))
        }
        return liste
    }()

    static func mit(ppd: String) -> Papierformat? {
        if istFrei(ppd) { return frei(ppd: ppd) }
        return alle.first { $0.ppd == ppd }
    }

    static let freiBreiten: ClosedRange<Double> = Double(RISO_FREI_MIN_MM)...Double(RISO_FREI_MAX_BREITE)
    static let freiLaengen: ClosedRange<Double> = Double(RISO_FREI_MIN_MM)...Double(RISO_FREI_MAX_HOEHE)

    static func frei(breite: Double, laenge: Double) -> Papierformat? {
        var f = riso_format()
        guard riso_format_frei(breite, laenge, &f) == 0, let ppd = f.ppd else { return nil }
        var p = Papierformat(f, ppd: String(cString: ppd))
        p.ptBreite = Int(f.pt_breite)
        p.ptLaenge = Int(f.pt_laenge)
        return p
    }

    private static func frei(ppd: String) -> Papierformat? {
        let teile = ppd.dropFirst("Custom.".count).replacingOccurrences(of: "mm", with: "")
            .split(separator: "x")
        guard teile.count == 2, let b = Double(teile[0]), let l = Double(teile[1]) else { return nil }
        return frei(breite: b, laenge: l)
    }

    static func frei(nahe f: Papierformat?) -> Papierformat? {
        let b = min(freiBreiten.upperBound, max(freiBreiten.lowerBound, Double(f?.mmBreite ?? 210)))
        let l = min(freiLaengen.upperBound, max(freiLaengen.lowerBound, Double(f?.mmLaenge ?? 297)))
        return frei(breite: b, laenge: l)
    }

    func rastermass(_ a: Aufloesung) -> (breite: Int, hoehe: Int) {
        if a == .ez { return (rasterBreite, rasterHoehe) }
        if a == .sf, rasterBreite6x6 > 0 { return (rasterBreite6x6, rasterHoehe6x6) }
        return (rasterBreite * a.x / Aufloesung.ez.x, rasterHoehe * a.y / Aufloesung.ez.y)
    }

    static func mit(name: String) -> Papierformat? {
        if istFrei(name) { return frei(ppd: name) }
        if let z = name.first, z.isNumber {
            let teile = name.lowercased().replacingOccurrences(of: "mm", with: "")
                .replacingOccurrences(of: " ", with: "").split(separator: "x")
            guard teile.count == 2, let b = Double(teile[0]), let l = Double(teile[1]) else { return nil }
            return frei(breite: b, laenge: l)
        }
        var such = name.lowercased().filter { $0 != "-" && $0 != "_" && $0 != " " }
        if such.hasSuffix("quer") { such = String(such.dropLast(4)) + "landscape" }
        return alle.first {
            let kand = $0.ppd.lowercased().filter { $0 != "_" }
            return kand == such || kand.dropFirst() == such
        }
    }

    static func zurSeite(_ seite: CGSize, aus formate: [Papierformat]) -> (format: Papierformat, genau: Bool)? {
        if let f = formate.first(where: { $0.passt(seite) }) { return (f, true) }
        let bmm = seite.width * 25.4 / 72, hmm = seite.height * 25.4 / 72
        let passend = formate.filter { $0.breiteMM + 0.5 >= bmm && $0.laengeMM + 0.5 >= hmm }
        guard let f = passend.min(by: { $0.breite100 * $0.laenge100 < $1.breite100 * $1.laenge100 })
        else { return nil }
        return (f, false)
    }
}

nonisolated extension Papierformat {
    fileprivate init(_ f: riso_format, ppd: String) {
        self.init(ppd: ppd,
                  breite100: Int(f.breite), laenge100: Int(f.laenge),
                  mmBreite: Int(f.mm_breite), mmLaenge: Int(f.mm_laenge),
                  randLinksPt: f.rand_links_pt, randObenPt: f.rand_oben_pt,
                  randUntenPt: f.rand_unten_pt,
                  rasterBreite: Int(f.rw), rasterHoehe: Int(f.rh),
                  bildBreite: Int(f.breite_px), bildZeilen: Int(f.zeilen),
                  rasterBreite6x6: Int(f.rw_6x6), rasterHoehe6x6: Int(f.rh_6x6))
    }
}
