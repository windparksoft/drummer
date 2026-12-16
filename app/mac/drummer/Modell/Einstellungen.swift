import CoreGraphics
import Foundation

nonisolated enum Tonkurve: Int, CaseIterable, Codable, Sendable {
    case foto = 1, linie = 2

    var name: String {
        switch self {
        case .foto: String(localized: "Foto")
        case .linie: String(localized: "Linie")
        }
    }
}

nonisolated enum Halbton: Int, CaseIterable, Codable, Sendable {
    case gerastert = 3, gekoernt = 4, flaechig = 5

    var name: String {
        switch self {
        case .gerastert: String(localized: "Gerastert")
        case .gekoernt: String(localized: "Gekörnt")
        case .flaechig: String(localized: "Flächig")
        }
    }
}

nonisolated enum Rasterform: String, CaseIterable, Codable, Sendable {
    case punkt, superzelle, xm, spekta, smiley

    var name: String {
        switch self {
        case .punkt: String(localized: "Rasterpunkte")
        case .superzelle: String(localized: "Superzelle")
        case .xm: String(localized: "XM (hybrid)")
        case .spekta: String(localized: "Spekta (hybrid)")
        case .smiley: String(localized: "Smiley")
        }
    }

    var mitWeiteUndWinkel: Bool { self == .superzelle || self == .xm || self == .spekta }
}

nonisolated enum Kornverfahren: String, CaseIterable, Codable, Sendable {
    case floydSteinberg = "fs"
    case adaptiv
    case atkinson
    case blaurauschen
    case zulauf
    case jarvisJudiceNinke = "jjn"
    case riemersma
    case sierra
    case sierraLite = "sierra-lite"
    case stucki

    var name: String {
        switch self {
        case .floydSteinberg: String(localized: "Floyd-Steinberg")
        case .adaptiv: String(localized: "Adaptives FS 3×3")
        case .atkinson: String(localized: "Atkinson")
        case .blaurauschen: String(localized: "Blaues Rauschen")
        case .zulauf: String(localized: "Diffusion mit Zulauf")
        case .jarvisJudiceNinke: String(localized: "Jarvis-Judice-Ninke")
        case .riemersma: String(localized: "Riemersma")
        case .sierra: String(localized: "Sierra")
        case .sierraLite: String(localized: "Sierra-2-4A")
        case .stucki: String(localized: "Stucki")
        }
    }

    var kern: Int32 {
        switch self {
        case .floydSteinberg: 1
        case .stucki: 2
        case .adaptiv: 3
        case .atkinson: 4
        case .blaurauschen: 5
        case .jarvisJudiceNinke: 6
        case .riemersma: 7
        case .sierraLite: 8
        case .sierra: 9
        case .zulauf: 10
        }
    }

    var rauschenWirkt: Bool { self != .blaurauschen }

    var hilfe: String {
        switch self {
        case .floydSteinberg: String(localized: "Fein und scharf, der Standard")
        case .adaptiv: String(localized: "Wie Floyd-Steinberg, an Kanten nachgeschärft")
        case .atkinson: String(localized: "Kontrastreich, Lichter und Tiefen laufen aus")
        case .blaurauschen: String(localized: "Gleichmäßig gestreut, ohne Würmer und Muster")
        case .zulauf: String(localized: "Rechnet den Farbzulauf mit ein, dunkle Stellen bleiben offen und scharf")
        case .jarvisJudiceNinke: String(localized: "Weich und ruhig, Fehler weit verteilt")
        case .riemersma: String(localized: "Entlang einer Kurve, ohne Richtung, leicht wolkig")
        case .sierra: String(localized: "Ruhig wie Jarvis-Judice-Ninke, etwas schärfer")
        case .sierraLite: String(localized: "Schnell und scharf, mit leichten Mustern")
        case .stucki: String(localized: "Ruhig und sauber, Fehler weit verteilt")
        }
    }
}

nonisolated enum Smileygroesse: String, CaseIterable, Codable, Sendable {
    case grob, mittel, fein

    var name: String {
        switch self {
        case .grob: String(localized: "Groß (12,5 lpi)")
        case .mittel: String(localized: "Mittel (15 lpi)")
        case .fein: String(localized: "Klein (18,75 lpi)")
        }
    }
}

nonisolated struct Rasterwahl: Hashable, Sendable {
    var kurve: Tonkurve = .foto
    var halbton: Halbton = .gerastert
    var lpi = 71
    var winkel = 45
    var winkel2 = 15
    var verfahren: Kornverfahren = .floydSteinberg
    var korn = 1
    var rauschen = 15
    var zulauf = 25
    var zeichnung = 0
    var form: Rasterform = .punkt
    var smiley: Smileygroesse = .mittel

    static let rasterweiten = [43, 71, 106]
    static let winkel = [0, 15, 30, 45, 60, 75]
    static let koerner = [1, 2, 3, 4]

    static func kornName(_ k: Int) -> String { "\(k) px" }

    var kornText: String { String(localized: "\(verfahren.name), \(korn) px") }

    var lpiWirkt: Bool {
        halbton == .gerastert && (form.mitWeiteUndWinkel || (form == .punkt && kurve == .foto))
    }
    var winkelWirkt: Bool { halbton == .gerastert && form != .smiley }
    var kornWirkt: Bool { halbton == .gekoernt }
    var rauschenWirkt: Bool { kornWirkt && verfahren.rauschenWirkt }
    func zulaufWirkt(_ a: Aufloesung) -> Bool {
        kornWirkt && (korn > 1 || verfahren == .zulauf || a == .sf)
    }
    static let zulaufGrenze = 50
    var formWirkt: Bool { halbton == .gerastert }
    var smileyWirkt: Bool { halbton == .gerastert && form == .smiley }

    func rasterdatei(_ a: Aufloesung, trommel: Int = 1) -> String? {
        guard halbton == .gerastert else { return nil }
        let aufl = a == .ez ? "" : "_\(a.kuerzel)"
        switch form {
        case .punkt: return nil
        case .superzelle, .xm, .spekta:
            return "\(form.rawValue)\(aufl)_\(lpi)_\(trommel == 2 ? winkel2 : winkel)"
        case .smiley: return "smiley\(aufl)_\(smiley.rawValue)"
        }
    }

    var normiert: Rasterwahl {
        var r = self
        if !formWirkt { r.form = .punkt }
        if !r.smileyWirkt { r.smiley = .mittel }
        if !r.winkelWirkt { r.winkel2 = Rasterwahl().winkel2 }
        if !r.kornWirkt { r.verfahren = .floydSteinberg; r.korn = 1; r.zeichnung = 0 }
        return r
    }

    var punktgleich: Rasterwahl {
        var r = normiert
        let v = Rasterwahl()
        if !r.lpiWirkt { r.lpi = v.lpi }
        if !r.winkelWirkt { r.winkel = v.winkel }
        if !r.kornWirkt { r.zulauf = v.zulauf }
        if !r.rauschenWirkt { r.rauschen = v.rauschen }
        return r
    }
}

nonisolated enum Vorlage: String, CaseIterable, Identifiable, Sendable {
    case fotoGerastert, fotoGekoernt, textLinie, flaechig

    var id: String { rawValue }

    var name: String {
        switch self {
        case .fotoGerastert: String(localized: "Foto gerastert")
        case .fotoGekoernt: String(localized: "Foto gekörnt")
        case .textLinie: String(localized: "Text/Linie")
        case .flaechig: String(localized: "Flächig")
        }
    }

    var erklaerung: String {
        switch self {
        case .fotoGerastert: String(localized: "Rasterpunkte, 71 lpi, 45°")
        case .fotoGekoernt: String(localized: "Fehlerdiffusion, Floyd-Steinberg 1 px")
        case .textLinie: String(localized: "Kurve für Strich und Schrift, gekörnt mit 1 px")
        case .flaechig: String(localized: "Flächen ruhig, ohne Rasterpunkte")
        }
    }

    var symbol: String {
        switch self {
        case .fotoGerastert: "photo"
        case .fotoGekoernt: "circle.dotted"
        case .textLinie: "textformat"
        case .flaechig: "square.fill"
        }
    }

    var raster: Rasterwahl {
        var r = Rasterwahl()
        switch self {
        case .fotoGerastert: break
        case .fotoGekoernt: r.halbton = .gekoernt
        case .textLinie: r.kurve = .linie; r.halbton = .gekoernt
        case .flaechig: r.kurve = .linie; r.halbton = .flaechig
        }
        return r
    }

    func raster(zulauf: Int) -> Rasterwahl {
        var r = raster
        r.zulauf = zulauf
        return r
    }

    static func zu(_ r: Rasterwahl, zulauf: Int = Rasterwahl().zulauf) -> Vorlage? {
        let n = r.normiert
        return allCases.first { $0.raster(zulauf: zulauf) == n }
    }
}

nonisolated enum Ablauf: Int, CaseIterable, Codable, Sendable {
    case automatisch = 1, pauseVorMastern = 2, pauseVorDruck = 3, autodruckAus = 4

    var name: String {
        switch self {
        case .automatisch: String(localized: "Automatisch")
        case .pauseVorMastern: String(localized: "Pause vor dem Mastern")
        case .pauseVorDruck: String(localized: "Pause vor dem Drucken")
        case .autodruckAus: String(localized: "Autodruck aus")
        }
    }
}

nonisolated struct Druckwahl: Hashable, Sendable {
    var kopien = 1
    var dichte = 0
    var zweifarbig = false
    var dichte2 = 0
    var tempo = 0
    var ablauf: Ablauf = .automatisch
    var drehen180 = false
}

nonisolated enum Skalierung: Hashable, Sendable {
    case wieRisoDruck
    case nurVerkleinern
    case einpassen
    case original
    case prozent(Double)
}

nonisolated struct Nutzen: Hashable, Sendable {
    var spalten = 1
    var reihen = 1
    var abstand = 0.0
    var schnittmarken = false

    static let hoechstens = 10

    var anzahl: Int { spalten * reihen }
    var einfach: Bool { anzahl == 1 && !schnittmarken }
}

nonisolated struct Layout: Hashable, Sendable {
    var formatPPD: String? = "RA3"
    var skalierung: Skalierung = .original
    var drehung = 0
    var automatischDrehen = true
    var versatzX = 0.0
    var versatzY = 0.0
    var nutzen = Nutzen()

    static let wieRisoDruck = Layout(formatPPD: nil, skalierung: .wieRisoDruck, automatischDrehen: false)

    func wirksameDrehung(seite g0: CGSize, format f: Papierformat) -> Int {
        guard automatischDrehen else { return drehung }
        func passend(_ d: Int) -> Double {
            var l = self
            l.automatischDrehen = false
            l.drehung = d
            l.skalierung = .einpassen
            let g = d % 180 != 0 ? CGSize(width: g0.height, height: g0.width) : g0
            return Raster.anordnung(seite: g, format: f, layout: l).massstab
        }
        return passend(270) > passend(0) * 1.001 ? 270 : 0
    }

    func wirksam(seite g0: CGSize, format f: Papierformat) -> Layout {
        guard automatischDrehen else { return self }
        var l = self
        l.drehung = wirksameDrehung(seite: g0, format: f)
        l.automatischDrehen = false
        return l
    }
}

nonisolated extension riso_optionen {
    static func aus(raster: Rasterwahl, druck: Druckwahl, langcode: Int32,
                    aufloesung: Aufloesung, farbe: Farbauftrag = .vorgabe) -> riso_optionen {
        var o = riso_optionen()
        riso_optionen_vorgabe(&o)
        o.xdpi = UInt32(aufloesung.x)
        o.ydpi = UInt32(aufloesung.y)
        o.original = Int32(raster.kurve.rawValue)
        o.halftone = Int32(raster.halbton.rawValue)
        o.screenfreq = Int32(raster.lpi)
        o.angle = Int32(raster.winkel)
        o.diffusion = raster.verfahren.kern
        o.grain = Int32(raster.korn * 10)
        o.noise = Int32(raster.rauschen)
        o.spread = Int32(raster.zulauf)
        o.zeichnung = Int32(raster.zeichnung)
        o.copies = Int32(druck.kopien)
        o.density = Int32(25 + druck.dichte)
        o.speed = Int32(19 + druck.tempo)
        o.process = Int32(druck.ablauf.rawValue)
        o.rotate = druck.drehen180 ? 13 : 14
        o.langcode = langcode
        o.trommel = Int32(farbe.trommel)
        o.farbcode = Int32(farbe.farbcode)
        if farbe.zweifarbig {
            o.zweifarbig = 1
            o.farbcode2 = Int32(farbe.ink2.code)
            o.angle2 = Int32(raster.winkel2)
            o.density2 = Int32(25 + druck.dichte2)
        }
        riso_optionen_pruefen(&o, nil, nil)
        return o
    }
}

nonisolated func geraeteSprache() -> Int32 {
    let sprache = Locale.preferredLanguages.first ?? "en"
    if sprache.hasPrefix("de") { return 3 }
    if sprache.hasPrefix("fr") { return 4 }
    if sprache.hasPrefix("ja") { return 18 }
    return 1
}

nonisolated extension KeyedDecodingContainer {
    func wert<T: Decodable>(_ k: Key, sonst vorgabe: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: k)) ?? nil) ?? vorgabe
    }
}

nonisolated extension Rasterwahl: Codable {
    private enum CodingKeys: String, CodingKey {
        case kurve, halbton, lpi, winkel, winkel2, korn, rauschen, zulauf, form, smiley, verfahren, kornPx
        case zeichnung
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let v = Rasterwahl()
        kurve = c.wert(.kurve, sonst: v.kurve)
        halbton = c.wert(.halbton, sonst: v.halbton)
        lpi = c.wert(.lpi, sonst: v.lpi)
        winkel = c.wert(.winkel, sonst: v.winkel)
        if let vf = c.wert(.verfahren, sonst: Optional<Kornverfahren>.none) {
            verfahren = vf
            korn = c.wert(.kornPx, sonst: v.korn)
        } else {
            let alt = c.wert(.korn, sonst: 0)
            verfahren = alt < 10 ? .floydSteinberg : .stucki
            korn = alt < 10 ? 1 : (alt + 5) / 10
        }
        rauschen = c.wert(.rauschen, sonst: v.rauschen)
        zulauf = c.wert(.zulauf, sonst: v.zulauf)
        form = c.wert(.form, sonst: v.form)
        smiley = c.wert(.smiley, sonst: v.smiley)
        winkel2 = c.wert(.winkel2, sonst: v.winkel2)
        zeichnung = c.wert(.zeichnung, sonst: v.zeichnung)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kurve, forKey: .kurve)
        try c.encode(halbton, forKey: .halbton)
        try c.encode(lpi, forKey: .lpi)
        try c.encode(winkel, forKey: .winkel)
        try c.encode(winkel2, forKey: .winkel2)
        try c.encode(verfahren, forKey: .verfahren)
        try c.encode(korn, forKey: .kornPx)
        try c.encode(verfahren == .stucki ? korn * 10 : 0, forKey: .korn)
        try c.encode(rauschen, forKey: .rauschen)
        try c.encode(zulauf, forKey: .zulauf)
        try c.encode(zeichnung, forKey: .zeichnung)
        try c.encode(form, forKey: .form)
        try c.encode(smiley, forKey: .smiley)
    }

    var geprueft: Rasterwahl {
        var r = self
        if !Self.rasterweiten.contains(r.lpi) { r.lpi = Rasterwahl().lpi }
        if !Self.winkel.contains(r.winkel) { r.winkel = Rasterwahl().winkel }
        if !Self.winkel.contains(r.winkel2) { r.winkel2 = Rasterwahl().winkel2 }
        if !Self.koerner.contains(r.korn) { r.korn = 1 }
        r.rauschen = min(100, max(0, r.rauschen))
        r.zulauf = min(100, max(0, r.zulauf))
        r.zeichnung = min(100, max(0, r.zeichnung))
        return r
    }
}

nonisolated extension Druckwahl: Codable {
    private enum CodingKeys: String, CodingKey { case kopien, dichte, tempo, ablauf, drehen180, zweifarbig, dichte2 }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let v = Druckwahl()
        kopien = c.wert(.kopien, sonst: v.kopien)
        dichte = c.wert(.dichte, sonst: v.dichte)
        tempo = c.wert(.tempo, sonst: v.tempo)
        ablauf = c.wert(.ablauf, sonst: v.ablauf)
        drehen180 = c.wert(.drehen180, sonst: v.drehen180)
        zweifarbig = c.wert(.zweifarbig, sonst: v.zweifarbig)
        dichte2 = c.wert(.dichte2, sonst: v.dichte2)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kopien, forKey: .kopien)
        try c.encode(dichte, forKey: .dichte)
        try c.encode(tempo, forKey: .tempo)
        try c.encode(ablauf, forKey: .ablauf)
        try c.encode(drehen180, forKey: .drehen180)
        try c.encode(zweifarbig, forKey: .zweifarbig)
        try c.encode(dichte2, forKey: .dichte2)
    }

    var geprueft: Druckwahl {
        var d = self
        d.kopien = min(9999, max(1, d.kopien))
        d.dichte = min(5, max(0, d.dichte))
        d.tempo = min(5, max(0, d.tempo))
        d.dichte2 = min(5, max(0, d.dichte2))
        return d
    }
}

nonisolated extension Skalierung: Codable {
    private enum CodingKeys: String, CodingKey { case art, prozent }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch c.wert(.art, sonst: "original") {
        case "einpassen": self = .einpassen
        case "prozent": self = .prozent(c.wert(.prozent, sonst: 100.0))
        case "nurVerkleinern", "automatisch", "wieRisoDruck": self = .nurVerkleinern
        default: self = .original
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .wieRisoDruck: try c.encode("wieRisoDruck", forKey: .art)
        case .nurVerkleinern: try c.encode("nurVerkleinern", forKey: .art)
        case .einpassen: try c.encode("einpassen", forKey: .art)
        case .original: try c.encode("original", forKey: .art)
        case .prozent(let p):
            try c.encode("prozent", forKey: .art)
            try c.encode(p, forKey: .prozent)
        }
    }
}

nonisolated extension Nutzen: Codable {
    private enum CodingKeys: String, CodingKey { case spalten, reihen, abstand, schnittmarken }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spalten = c.wert(.spalten, sonst: 1)
        reihen = c.wert(.reihen, sonst: 1)
        abstand = c.wert(.abstand, sonst: 0.0)
        schnittmarken = c.wert(.schnittmarken, sonst: false)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(spalten, forKey: .spalten)
        try c.encode(reihen, forKey: .reihen)
        try c.encode(abstand, forKey: .abstand)
        try c.encode(schnittmarken, forKey: .schnittmarken)
    }
}

nonisolated extension Layout: Codable {
    private enum CodingKeys: String, CodingKey { case format, skalierung, drehung, automatischDrehen, versatzX, versatzY, nutzen }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        formatPPD = (try? c.decodeIfPresent(String.self, forKey: .format)) ?? nil
        skalierung = c.wert(.skalierung, sonst: Layout().skalierung)
        drehung = c.wert(.drehung, sonst: 0)
        automatischDrehen = c.wert(.automatischDrehen, sonst: drehung == 0)
        versatzX = c.wert(.versatzX, sonst: 0.0)
        versatzY = c.wert(.versatzY, sonst: 0.0)
        nutzen = c.wert(.nutzen, sonst: Nutzen())
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(formatPPD, forKey: .format)
        try c.encode(skalierung, forKey: .skalierung)
        try c.encode(drehung, forKey: .drehung)
        try c.encode(automatischDrehen, forKey: .automatischDrehen)
        try c.encode(versatzX, forKey: .versatzX)
        try c.encode(versatzY, forKey: .versatzY)
        try c.encode(nutzen, forKey: .nutzen)
    }

    var geprueft: Layout {
        var l = self
        if let f = l.formatPPD, Papierformat.mit(ppd: f) == nil { l.formatPPD = nil }
        if case .prozent(let p) = l.skalierung { l.skalierung = .prozent(min(400, max(10, p))) }
        if ![0, 90, 180, 270].contains(l.drehung) { l.drehung = 0; l.automatischDrehen = true }
        l.versatzX = min(200, max(-200, l.versatzX))
        l.versatzY = min(200, max(-200, l.versatzY))
        l.nutzen.spalten = min(Nutzen.hoechstens, max(1, l.nutzen.spalten))
        l.nutzen.reihen = min(Nutzen.hoechstens, max(1, l.nutzen.reihen))
        l.nutzen.abstand = min(50, max(0, l.nutzen.abstand))
        return l
    }
}
