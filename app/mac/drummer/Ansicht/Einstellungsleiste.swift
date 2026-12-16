import SwiftUI

struct Einstellungsleiste: View {
    @Environment(AppModell.self) private var m
    @AppStorage("detailsOffen") private var detailsOffen = false
    @AppStorage("positionOffen") private var positionOffen = false
    @AppStorage("eigeneVorlagenZeigen") private var eigeneVorlagenZeigen = true
    @Environment(\.wp) private var wp

    static let wpBreite: CGFloat = 328

    static let wpKante: CGFloat = 90

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { abschnitte }
                .environment(\.wpKante, Self.wpKante)
        }
        #if DEBUG
        .defaultScrollAnchor(ProcessInfo.processInfo.environment["RISO_LEISTE_UNTEN"] != nil ? .bottom : nil)
        #endif
        .background(wp.papier)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Druckleiste()
        }
    }

    @ViewBuilder private var abschnitte: some View {
        if m.probeblatt != nil {
            ProbeblattWahl()
        } else {
            einstellungen
        }
    }

    @ViewBuilder private var einstellungen: some View {
        if eigeneVorlagenZeigen {
            Abschnitt(ohneTitel: { EigeneVorlagen() })
        }
        Abschnitt("Raster", info: "Über die Raster", aktion: { RasterInfoFenster.zeigen(m) }) {
            VorlagenWahl()
            DisclosureGroup(isExpanded: $detailsOffen) {
                RasterDetails()
            } label: {
                RasterTitel()
            }
            if m.probeblattZeigen { ProbeblattZeile() }
        }
        Abschnitt("Blatt") { BlattWahl(positionOffen: $positionOffen) }
        Abschnitt("Mehrfachnutzen") { NutzenWahl() }
        if !m.einfach {
            Abschnitt("Drucken") { DruckWahl() }
        } else if m.profil.trommeln >= 2 {
            Abschnitt("Drucken") { TrommelWahl() }
        }
    }
}

extension WPOption {
    init(_ wert: T, blatt: Bool?, _ titel: LocalizedStringKey, hilfe: String? = nil) {
        self.wert = wert
        if let blatt {
            self.text = Text(Image(nsImage: Self.blatt(quer: blatt))).accessibilityLabel(Text(titel))
        } else {
            self.text = Text(titel)
        }
        self.hilfe = hilfe
    }

    private static func blatt(quer: Bool) -> NSImage {
        let g = quer ? NSSize(width: 13, height: 9) : NSSize(width: 9, height: 13)
        let bild = NSImage(size: g, flipped: false) { r in
            NSColor.black.setStroke()
            let pfad = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
            pfad.lineWidth = 1
            pfad.stroke()
            return true
        }
        bild.isTemplate = true
        return bild
    }
}

private struct VorlagenWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View { wpKacheln(wp) }

    private func wpKacheln(_ f: WPFarben) -> some View {
        let aktuell = m.rasterVorlage(m.rechenRaster)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(Vorlage.allCases) { v in
                let an = aktuell == v
                Button { m.vorlageWaehlen(v) } label: {
                    VStack(spacing: 7) {
                        RasterKreis(v, groesse: 26, farbe: an ? f.wahlText : f.tinte, grund: an ? f.wahl : f.papier)
                        Text(v.name).font(.system(size: 12)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .foregroundStyle(an ? f.wahlText : f.tinte)
                    .background(an ? f.wahl : f.papier)
                    .overlay(Rectangle().strokeBorder(f.tinte, lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(v.erklaerung)
                .accessibilityAddTraits(an ? .isSelected : [])
            }
        }
    }

}

private struct RasterTitel: View {
    @Environment(AppModell.self) private var m

    var body: some View {
        let r = m.rechenRaster
        WPAufklappTitel(titel: "Details", custom: m.rasterVorlage(r) == nil) {
            ViewThatFits(in: .horizontal) {
                Text(verbatim: zeile(r, kurve: true, form: true))
                Text(verbatim: zeile(r, kurve: false, form: true))
                Text(verbatim: zeile(r, kurve: false, form: false))
            }
        }
    }

    private func zeile(_ r: Rasterwahl, kurve: Bool, form: Bool) -> String {
        var t: [String] = []
        if kurve { t.append(r.kurve.name) }
        switch r.halbton {
        case .gerastert:
            if r.smileyWirkt {
                t.append(r.form.name)
                t.append(r.smiley.name)
            } else {
                if form && r.form != .punkt { t.append(r.form.name) }
                if r.lpiWirkt { t.append("\(r.lpi) lpi") }
                t.append(m.zweifarbig ? "\(r.winkel)°/\(r.winkel2)°" : "\(r.winkel)°")
            }
        case .gekoernt:
            t.append(r.verfahren.name)
            t.append(Rasterwahl.kornName(r.korn))
        case .flaechig:
            t.append(r.halbton.name)
        }
        return t.joined(separator: " · ")
    }
}

private struct RasterDetails: View {
    @Environment(AppModell.self) private var m

    var body: some View {
        RasterRegler(raster: Binding(get: { m.raster }, set: { m.rasterVonHand($0) }),
                     aufloesung: m.profil.rechenaufloesung, einfach: m.einfach, winkel: m.zweifarbig ? .beide : .einer)
        if m.rasterVorlage(m.rechenRaster) == nil {
            let v = m.letzteVorlage
            Button("Zurück zu „\(v.name)“") { m.vorlageWaehlen(v) }
                .anDerKante()
        }
    }
}

struct RasterRegler: View {
    enum Winkel {
        case einer
        case beide
        case trommel2
    }

    @Binding var raster: Rasterwahl
    let aufloesung: Aufloesung
    var einfach = false
    var winkel = Winkel.einer

    var body: some View {
        LabeledContent("Tonwertkurve") {
            WPSegment(auswahl: $raster.kurve, optionen: Tonkurve.allCases.map { WPOption($0, text: $0.name) }, breite: nil)
        }
        LabeledContent("Verfahren") {
            WPSegment(auswahl: $raster.halbton, optionen: Halbton.allCases.map { WPOption($0, text: $0.name) }, breite: nil)
        }
        let r = rechenRaster
        if raster.halbton == .gerastert {
            LabeledContent("Rasterform") {
                WPMenue(text: r.form.name) {
                    WPEintrag.wahl(Binding(get: { r.form }, set: { raster.form = $0 }),
                                   Rasterform.allCases.filter { !einfach || $0 != .smiley }.map { ($0, $0.name) })
                }
            }
            .help(formHilfe)
            if r.smileyWirkt {
                LabeledContent("Smiley-Größe") {
                    WPMenue(text: raster.smiley.name) {
                        WPEintrag.wahl($raster.smiley, Smileygroesse.allCases.map { ($0, $0.name) })
                    }
                }
                .help("Größe der Gesichter; am besten erkennbar bei „Groß“")
            } else {
                LabeledContent("Rasterweite") {
                    WPSegment(auswahl: $raster.lpi, optionen: Rasterwahl.rasterweiten.map { WPOption($0, "\($0) lpi") }, breite: nil)
                }
                .disabled(!r.lpiWirkt)
                .help(r.lpiWirkt ? "" : "Bei der Kurve „Linie“ fest")
                LabeledContent(winkel == .beide ? "Winkel Trommel 1" : "Winkel") {
                    WPSegment(auswahl: winkel == .trommel2 ? $raster.winkel2 : $raster.winkel, optionen: Rasterwahl.winkel.map { WPOption($0, "\($0)°") }, breite: nil)
                }
                .help("Rasterwinkel")
                if winkel == .beide {
                    LabeledContent("Winkel Trommel 2") {
                        WPSegment(auswahl: $raster.winkel2, optionen: Rasterwahl.winkel.map { WPOption($0, "\($0)°") }, breite: nil)
                    }
                    .help("Rasterwinkel der Trommel 2. 30° Abstand zu Trommel 1 vermeidet Moiré.")
                }
            }
        }
        if raster.halbton == .gekoernt {
            LabeledContent("Algorithmus") {
                WPMenue(text: raster.verfahren.name) {
                    WPEintrag.wahl($raster.verfahren, Kornverfahren.allCases.map { ($0, $0.name) })
                }
            }
            .help(raster.verfahren.hilfe)
            LabeledContent("Korn") {
                WPSegment(auswahl: $raster.korn, optionen: Rasterwahl.koerner.map { WPOption($0, text: Rasterwahl.kornName($0)) }, breite: nil)
            }
            .help("1 px ist ein Gerätepixel; ab 2 px quadratische Körner, gröber und ruhiger")
            LabeledContent("Rauschen") {
                WPRegler(wert: $raster.rauschen, einheit: "%")
            }
            .disabled(!raster.rauschenWirkt)
            .help(raster.rauschenWirkt ? "" : "Bei Blauem Rauschen ohne Wirkung")
            LabeledContent("Farbzulauf") {
                WPRegler(wert: $raster.zulauf, einheit: "µm", breite: 52)
            }
            .disabled(!raster.zulaufWirkt(aufloesung))
            .help(zulaufHilfe)
            LabeledContent("Zeichnung") {
                WPRegler(wert: $raster.zeichnung, einheit: "%")
            }
            .help("Hebt schwachen Kontrast an, für flache und dunkle Bilder")
        }
    }

    private var rechenRaster: Rasterwahl {
        guard einfach, raster.form == .smiley else { return raster }
        var r = raster
        r.form = .punkt
        return r
    }

    private var zulaufHilfe: String {
        if !raster.zulaufWirkt(aufloesung) {
            String(localized: "Bei Korn 1 px ohne Wirkung auf den Druck")
        } else if raster.verfahren != .zulauf {
            String(localized: "Wie weit die Farbe ins Papier läuft; wird in der Tonwertkurve ausgeglichen")
        } else if raster.korn == 1 {
            String(localized: "Wie weit die Farbe ins Papier läuft. Höher lässt dunkle Stellen offener, bei 1 px bis \(Rasterwahl.zulaufGrenze) µm.")
        } else {
            String(localized: "Wie weit die Farbe ins Papier läuft. Höher lässt dunkle Stellen offener.")
        }
    }

    private var formHilfe: String {
        switch raster.form {
        case .punkt: String(localized: "Ein Punkt je Rasterzelle")
        case .superzelle: String(localized: "Punkte wachsen versetzt, für mehr Tonstufen (bis 255)")
        case .xm: String(localized: "Rasterpunkte in der Mitte, in Lichtern und Tiefen fehlen Punkte statt zu schrumpfen")
        case .spekta: String(localized: "Rasterpunkte in der Mitte, Lichter und Tiefen gestreut wie gekörnt")
        case .smiley: String(localized: "Kleine Gesichter statt Punkten")
        }
    }
}

private struct BlattWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @Binding var positionOffen: Bool

    var body: some View {
        @Bindable var m = m
        wpPapier
        if let h = m.formatHinweis {
            Text(h).font(.system(size: 11)).foregroundStyle(wp.warnung)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let s = seitenangabe {
            Text(s.text).font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(s.warnung ? wp.warnung : wp.leise)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        if let f = m.format, f.istFrei {
            LabeledContent("Breite") {
                Zahlenfeld(wert: Binding(get: { f.breiteMM }, set: { b in
                    if let neu = Papierformat.frei(breite: b, laenge: f.laengeMM) { m.layout.formatPPD = neu.ppd }
                }), bereich: Papierformat.freiBreiten, einheit: "mm")
            }
            .help("Kante, die zuerst einläuft (10–340 mm)")
            LabeledContent("Länge") {
                Zahlenfeld(wert: Binding(get: { f.laengeMM }, set: { l in
                    if let neu = Papierformat.frei(breite: f.breiteMM, laenge: l) { m.layout.formatPPD = neu.ppd }
                }), bereich: Papierformat.freiLaengen, einheit: "mm")
            }
            .help("Länge in Laufrichtung (10–440 mm)")
        }
        LabeledContent("Größe") {
            WPMenue(text: groessenText) {
                WPEintrag.wahl(skalierungsArt, Self.skalierungsNamen)
            }
        }
        .help("Nur verkleinern passt zu große Seiten ein, Einpassen füllt das Blatt.")
        if case .prozent(let p) = m.layout.skalierung {
            LabeledContent("Maßstab") {
                Zahlenfeld(wert: Binding(get: { p }, set: { m.layout.skalierung = .prozent($0) }),
                           bereich: 10...400, schritt: 5, einheit: "%")
            }
        }
        if !m.einfach {
        LabeledContent("Drehen") {
            WPSegment(auswahl: drehWahl, optionen: [
                WPOption(-1, "Auto", hilfe: String(localized: "Seite an die Lage des Blatts anpassen")),
                WPOption(0, text: "0°", hilfe: String(localized: "nicht drehen")),
                WPOption(90, text: "90°", hilfe: String(localized: "90° im Uhrzeigersinn")),
                WPOption(180, text: "180°", hilfe: String(localized: "180°")),
                WPOption(270, text: "270°", hilfe: String(localized: "90° gegen den Uhrzeigersinn")),
            ], breite: nil)
        }
        }
        if !m.einfach {
            DisclosureGroup(isExpanded: $positionOffen) {
                mmFeld("Nach rechts", $m.layout.versatzX)
                mmFeld("Nach unten", $m.layout.versatzY)
                if m.layout.versatzX != 0 || m.layout.versatzY != 0 {
                    Button("Zurück in die Mitte") { m.layout.versatzX = 0; m.layout.versatzY = 0 }
                        .anDerKante()
                }
            } label: {
                WPAufklappTitel(titel: "Position") { Text(verbatim: positionText) }
            }
        }
    }

    private var positionText: String {
        let x = m.layout.versatzX, y = m.layout.versatzY
        if x == 0 && y == 0 { return String(localized: "mittig") }
        func mm(_ v: Double) -> String { abs(v).formatted(.number.precision(.fractionLength(0...1))) }
        var t: [String] = []
        if x > 0 { t.append(String(localized: "\(mm(x)) mm rechts")) }
        if x < 0 { t.append(String(localized: "\(mm(x)) mm links")) }
        if y > 0 { t.append(String(localized: "\(mm(y)) mm unten")) }
        if y < 0 { t.append(String(localized: "\(mm(y)) mm oben")) }
        return t.joined(separator: " · ")
    }

    private var wpPapier: some View {
        let gruppen = Papierformat.groessen(aus: m.profil.formate).filter {
            !m.formateAus.contains($0.groesse) || $0.groesse == m.format?.groesse
        }
        let jetzt = m.format?.groesse
        let moeglich = Set(lagen.map(\.liegtQuer))
        return LabeledContent("Papier") {
            HStack(spacing: 6) {
                WPMenue(text: m.format?.groessenLangName ?? "", breite: 166) {
                    var e = gruppen.map { g in
                        WPEintrag(titel: g.formate[0].groessenLangName, an: g.groesse == jetzt) {
                            groessenWahl.wrappedValue = g.groesse
                        }
                    }
                    e.append(.linie)
                    e.append(WPEintrag(titel: String(localized: "Benutzerdefiniert"), an: jetzt == Papierformat.freieGroesse) {
                        groessenWahl.wrappedValue = Papierformat.freieGroesse
                    })
                    return e
                }
                .help(String(localized: "Papierformate des \(m.profil.name) und freies Maß"))
                if !m.einfach {
                    WPSegment(auswahl: lageWahl, optionen: [
                        WPOption(false, blatt: false, "Hoch",
                                 hilfe: String(localized: "Hoch: kurze Kante voraus")),
                        WPOption(true, blatt: true, "Quer",
                                 hilfe: String(localized: "Quer: lange Kante voraus")),
                    ], breite: 48, gesperrt: Set([false, true]).subtracting(moeglich))
                    .help(lagen.count < 2 ? lageHinweis : String(localized: "Lage des Blatts beim Einzug"))
                }
            }
        }
    }

    private var groessenText: String {
        let art = skalierungsArt.wrappedValue
        let name = Self.skalierungsNamen[art].1
        guard art == 1 || art == 2, let a = m.anordnung else { return name }
        return "\(name) (\(Int((a.massstab * 100).rounded())) %)"
    }

    private static let skalierungsNamen: [(Int, String)] = [
        (0, String(localized: "100 %")),
        (1, String(localized: "Nur verkleinern")),
        (2, String(localized: "Einpassen")),
        (3, String(localized: "Eigener Wert")),
    ]

    private var lagen: [Papierformat] {
        guard let f = m.format else { return [] }
        return m.profil.formate.filter { $0.groesse == f.groesse }
    }

    private var lageHinweis: String {
        if m.format?.istFrei == true {
            return String(localized: "Beim freien Maß ergibt sich die Lage aus Breite und Länge.")
        }
        guard let f = lagen.first else { return "" }
        return f.liegtQuer ? String(localized: "\(f.groessenName) gibt es beim \(m.profil.name) nur quer.")
                           : String(localized: "\(f.groessenName) gibt es beim \(m.profil.name) nur hoch. Querformatige Seiten dreht „Auto“ um 90° gegen den Uhrzeigersinn.")
    }

    private var groessenWahl: Binding<String> {
        Binding(get: { m.format?.groesse ?? "" }, set: { g in
            if g == Papierformat.freieGroesse {
                if m.format?.istFrei != true, let f = Papierformat.frei(nahe: m.format) {
                    m.layout.formatPPD = f.ppd
                }
                return
            }
            let kandidaten = m.profil.formate.filter { $0.groesse == g }
            let quer = m.format?.liegtQuer ?? false
            if let f = kandidaten.first(where: { $0.liegtQuer == quer }) ?? kandidaten.first {
                m.layout.formatPPD = f.ppd
            }
        })
    }

    private var lageWahl: Binding<Bool> {
        Binding(get: { m.format?.liegtQuer ?? false }, set: { quer in
            if let f = lagen.first(where: { $0.liegtQuer == quer }) { m.layout.formatPPD = f.ppd }
        })
    }

    private var drehWahl: Binding<Int> {
        Binding(get: { m.layout.automatischDrehen ? -1 : m.layout.drehung }, set: { d in
            if d < 0 {
                m.layout.automatischDrehen = true
            } else {
                m.layout.automatischDrehen = false
                m.layout.drehung = d
            }
        })
    }

    private var skalierungsArt: Binding<Int> {
        Binding(get: {
            switch m.layout.skalierung {
            case .original: 0
            case .nurVerkleinern, .wieRisoDruck: 1
            case .einpassen: 2
            case .prozent: 3
            }
        }, set: { art in
            switch art {
            case 1: m.layout.skalierung = .nurVerkleinern
            case 2: m.layout.skalierung = .einpassen
            case 3:
                if case .prozent = m.layout.skalierung { return }
                m.layout.skalierung = .prozent(100)
            default: m.layout.skalierung = .original
            }
        })
    }

    private var seitenangabe: (text: String, warnung: Bool)? {
        guard let f = m.format, let p = m.dokument?.page(at: m.aktuelleSeite), let a = m.anordnung else { return nil }
        func mm(_ pt: Double) -> Int { Int((pt * 25.4 / 72).rounded()) }
        let g0 = Raster.seitengroesse(p)
        let text = String(localized: "PDF-Seite \(mm(g0.width)) × \(mm(g0.height)) mm")
        let r = Raster.markeRand
        let u = a.marken.isEmpty ? a.umriss : a.umriss.insetBy(dx: -r, dy: -r)
        let ueberPt = max(0, -u.minX, -u.minY, u.maxX - f.breitePt, u.maxY - f.laengePt)
        return (text, ueberPt * 25.4 / 72 > 0.5)
    }

    private func mmFeld(_ titel: LocalizedStringKey, _ wert: Binding<Double>) -> some View {
        LabeledContent(titel) {
            Zahlenfeld(wert: wert, bereich: -200...200, einheit: "mm")
        }
    }
}

private struct NutzenWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    private static let vorschlaege: [(spalten: Int, reihen: Int)] = [(1, 1), (2, 1), (1, 2), (2, 2), (3, 3), (2, 4), (4, 2)]

    var body: some View {
        @Bindable var m = m
        let n = m.layout.nutzen
        LabeledContent("Anordnung") {
            WPMenue(text: Self.name((n.spalten, n.reihen))) {
                Self.vorschlaege.map { v in
                    WPEintrag(titel: Self.name(v), an: v == (n.spalten, n.reihen)) {
                        m.layout.nutzen.spalten = v.spalten
                        m.layout.nutzen.reihen = v.reihen
                    }
                }
            }
        }
        if n.anzahl > 1 {
            LabeledContent("Spalten") {
                ZahlMitKnoepfen(wert: $m.layout.nutzen.spalten, bereich: 1...Nutzen.hoechstens)
            }
            LabeledContent("Reihen") {
                ZahlMitKnoepfen(wert: $m.layout.nutzen.reihen, bereich: 1...Nutzen.hoechstens)
            }
            LabeledContent("Abstand") {
                Zahlenfeld(wert: $m.layout.nutzen.abstand, bereich: 0...50, einheit: "mm")
            }
        }
        Toggle("Schnittmarken", isOn: $m.layout.nutzen.schnittmarken)
            .help("Marken für den Schnitt. Nur verkleinern und Einpassen lassen Platz dafür.")
            .anDerKante()
        if schnittmarkenDraussen {
                Text("Die Schnittmarken liegen teils außerhalb des Druckbereichs.")
                    .font(.system(size: 11)).foregroundStyle(wp.warnung)
                    .fixedSize(horizontal: false, vertical: true)
        }
        if let besser = m.gedrehtPasst {
            Button("Gedreht passt es 1:1 auf \(besser.format.name)") { m.layout = besser.layout }
                .help("Dreht die Seite um 90° und tauscht Spalten und Reihen")
                .anDerKante()
        }
    }

    static func name(_ a: (spalten: Int, reihen: Int)) -> String {
        switch a {
        case (1, 1): String(localized: "Einmal")
        case (2, 1): String(localized: "2 nebeneinander")
        case (1, 2): String(localized: "2 übereinander")
        default: String(localized: "\(a.spalten) × \(a.reihen)")
        }
    }

    private var schnittmarkenDraussen: Bool {
        guard !m.layout.nutzen.einfach, let a = m.anordnung, let f = m.format, !a.marken.isEmpty else { return false }
        let r = Raster.markeRand
        let ganz = a.umriss.insetBy(dx: -r, dy: -r)
        if ganz.minX < -0.5 || ganz.minY < -0.5 || ganz.maxX > f.breitePt + 0.5 || ganz.maxY > f.laengePt + 0.5 { return false }
        return !Raster.druckbereich(f).insetBy(dx: -0.5, dy: -0.5).contains(ganz)
    }
}

private struct TrommelWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View {
        @Bindable var m = m
        if m.profil.trommeln >= 2 {
            LabeledContent("Drucken auf") {
                WPSegment(auswahl: Binding(get: { m.zweifarbigGewaehlt ? Self.beide : m.trommelwahl.trommel },
                                           set: { wert in
                                               if wert == Self.beide {
                                                   m.druck.zweifarbig = true
                                               } else {
                                                   if m.beideGeht { m.druck.zweifarbig = false }
                                                   m.trommelwahl.trommel = wert
                                               }
                                           }),
                          optionen: [WPOption(1, "Trommel 1", hilfe: String(localized: "Ein Master für Trommel 1")),
                                     WPOption(2, "Trommel 2", hilfe: String(localized: "Ein Master für Trommel 2")),
                                     WPOption(Self.beide, "Beide",
                                              hilfe: m.farbmodus
                                                  ? String(localized: "Zwei Master je Seite: auf jede Trommel die Farben ihrer Ink")
                                                  : m.beideGeht
                                                  ? String(localized: "Zwei Master aus zwei PDF-Seiten: die erste auf Trommel 1, die zweite auf Trommel 2")
                                                  : String(localized: "Geht erst ab zwei PDF-Seiten. Dieses PDF hat eine."))],
                          breite: nil, gesperrt: m.beideGeht ? [] : [Self.beide])
                .hilfe(m.beideGeht ? nil : String(localized: "Geht erst ab zwei PDF-Seiten. Dieses PDF hat eine."))
            }
            InkPicker(titel: "Ink in Trommel 1", nummer: 1)
            InkPicker(titel: "Ink in Trommel 2", nummer: 2)
        } else {
            InkPicker(titel: "Ink in der Trommel", nummer: 1)
                .help(String(localized: "Nur für das Protokoll; der \(m.profil.name) erhält den Farbcode für Schwarz"))
            if m.zweifarbigGehtNicht {
                    Text(String(localized: "Zweifarbig gewählt (aus einer Vorlage), aber der \(m.profil.name) hat eine Trommel: gedruckt wird einfarbig."))
                        .font(.system(size: 11))
                        .foregroundStyle(wp.warnung)
                        .fixedSize(horizontal: false, vertical: true)
                Button("Zweifarbig ausschalten") { m.druck.zweifarbig = false }
                    .anDerKante()
            }
        }
    }

    private static let beide = 3
}

private struct InkPicker: View {
    @Environment(AppModell.self) private var m
    let titel: LocalizedStringKey
    let nummer: Int

    var body: some View {
        let wahl = Binding(
            get: { m.trommelwahl.ink(nummer, in: m.inks).id },
            set: { id in
                if nummer == 2 { m.trommelwahl.ink2 = id } else { m.trommelwahl.ink1 = id }
            })
    let jetzt = m.trommelwahl.ink(nummer, in: m.inks)
        LabeledContent(titel) {
            WPMenue(text: jetzt.name, bild: Inkmuster.bild(jetzt, groesse: 10, eckig: true)) {
                m.inks.zurWahl.map { ink in
                    WPEintrag(titel: ink.name, bild: Inkmuster.bild(ink, eckig: true), an: ink.id == jetzt.id) {
                        wahl.wrappedValue = ink.id
                    }
                }
            }
        }
    }
}

private struct DruckWahl: View {
    @Environment(AppModell.self) private var m

    var body: some View {
        @Bindable var m = m
        TrommelWahl()
        LabeledContent("Kopien") {
            Zahlenfeld(ganz: $m.druck.kopien, bereich: 1...9999)
        }
        dichtePicker(m.zweifarbig ? "Dichte Trommel 1" : "Druckdichte", $m.druck.dichte)
        if m.zweifarbig {
            dichtePicker("Dichte Trommel 2", $m.druck.dichte2)
        }
        LabeledContent("Tempo") {
            WPMenue(text: Self.stufenName(m.druck.tempo, hell: false)) { Self.stufen($m.druck.tempo, hell: false) }
        }
        LabeledContent("Ablauf") {
            WPMenue(text: m.rechenDruck.ablauf.name) {
                WPEintrag.wahl(Binding(get: { m.rechenDruck.ablauf }, set: { m.druck.ablauf = $0 }),
                               Ablauf.allCases.filter { !m.immerPause || $0 != .automatisch }.map { ($0, $0.name) })
            }
        }
        .help(m.immerPause ? String(localized: "Nach dem Master hält der Riso immer an (Einstellungen → Senden).") : "")
        Toggle("Um 180° gedreht ausgeben", isOn: $m.druck.drehen180)
            .help("Der Riso dreht beim Druck; die Vorschau bleibt aufrecht.")
            .anDerKante()
    }

    private func dichtePicker(_ titel: LocalizedStringKey, _ wert: Binding<Int>) -> some View {
        LabeledContent(titel) {
            WPMenue(text: Self.stufenName(wert.wrappedValue, hell: true)) { Self.stufen(wert, hell: true) }
        }
    }

    static func stufenName(_ s: Int, hell: Bool) -> String {
        switch s {
        case 0: String(localized: "Wie am Gerät")
        case 1: hell ? String(localized: "1 – am hellsten") : String(localized: "1 – am langsamsten")
        case 5: hell ? String(localized: "5 – am dunkelsten") : String(localized: "5 – am schnellsten")
        default: "\(s)"
        }
    }

    static func stufen(_ wert: Binding<Int>, hell: Bool) -> [WPEintrag] {
        var e = WPEintrag.wahl(wert, [(0, stufenName(0, hell: hell))])
        e.append(.linie)
        e += WPEintrag.wahl(wert, (1...5).map { ($0, stufenName($0, hell: hell)) })
        return e
    }
}

private enum Verbrauch {
    static func zeilenName(_ nr: Int, _ m: AppModell) -> String {
        if m.zweifarbig, !m.farbBlatt, let bt = m.blattUndTrommel(nr) {
            return String(localized: "Seite \(nr) (T\(bt.trommel))")
        }
        return String(localized: "Seite \(nr)")
    }

    static func prozent(_ d: Double) -> String {
        String(localized: "\(d, format: .number.precision(.fractionLength(1))) %")
    }
}

private struct VerbrauchZeile: View {
    @Environment(AppModell.self) private var m
    let f: WPFarben

    private static let hoechstensSeiten = 24

    var body: some View {
        Text(verbatim: zeile)
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(f.leise)
            .lineLimit(1)
            .help(hilfe)
    }

    private var seiten: [Int] { m.gedruckteSeiten }
    private var blaetter: Int { m.zweifarbig ? m.blaetter.count : seiten.count }
    private var masters: Int { m.zweifarbig ? 2 * blaetter : seiten.count }
    private var blatt: Int { blaetter * m.druck.kopien }

    private var zeile: String {
        var t: [String] = []
        if m.zweifarbig, let bt = m.blattUndTrommel(m.aktuelleSeite) {
            t.append(String(localized: "Deckung \(deckung(bt.blatt, 1)) und \(deckung(bt.blatt, 2))"))
        } else {
            let d = m.vorschau.map { Verbrauch.prozent($0.punkte.deckung) } ?? "–"
            t.append(String(localized: "Deckung \(d)"))
        }
        t.append(masters == 1 ? String(localized: "1 Master") : String(localized: "\(masters) Master"))
        t.append(blatt == 1 ? String(localized: "1 Blatt") : String(localized: "\(blatt) Blatt"))
        if m.layout.nutzen.anzahl > 1 {
            t.append(String(localized: "\(blatt * m.layout.nutzen.anzahl) Stück"))
        }
        return t.joined(separator: " · ")
    }

    private func deckung(_ b: Int, _ t: Int) -> String {
        guard m.blattStellen(b)[t - 1] != nil else { return "–" }
        return m.deckung(blatt: b, trommel: t).map(Verbrauch.prozent) ?? "…"
    }

    private var hilfe: String {
        var z: [String] = []
        if m.zweifarbig, let bt = m.blattUndTrommel(m.aktuelleSeite) {
            z.append(String(localized: "Blatt \(bt.blatt): Anteil der eingefärbten Punkte am Bildbereich"))
        } else {
            z.append(String(localized: "Anteil der eingefärbten Punkte am Bildbereich"))
        }
        if seiten.count > 1 {
            if m.zweifarbig {
                for t in 1...2 {
                    if let d = m.deckungImMittel(trommel: t) {
                        z.append(String(localized: "Im Mittel Trommel \(t): \(Verbrauch.prozent(d))"))
                    } else {
                        z.append(String(localized: "Im Mittel Trommel \(t): wird gerechnet (\(m.deckungGerechnet) von \(seiten.count))"))
                    }
                }
            } else if let d = m.deckungImMittel {
                z.append(String(localized: "Im Mittel: \(Verbrauch.prozent(d))"))
            } else {
                z.append(String(localized: "Im Mittel: wird gerechnet (\(m.deckungGerechnet) von \(masters))"))
            }
            for nr in seiten.prefix(Self.hoechstensSeiten) {
                if m.farbBlatt, let bt = m.blattUndTrommel(nr) {
                    z.append(Verbrauch.zeilenName(nr, m) + ": "
                             + String(localized: "\(deckung(bt.blatt, 1)) und \(deckung(bt.blatt, 2))"))
                } else {
                    z.append(Verbrauch.zeilenName(nr, m) + ": " + (m.deckung(seite: nr).map(Verbrauch.prozent) ?? "…"))
                }
            }
            if seiten.count > Self.hoechstensSeiten { z.append("…") }
        }
        z.append(m.zweifarbig ? String(localized: "Zwei Masters je Blatt, einer je Trommel")
                              : String(localized: "Ein Master je Seite"))
        return z.joined(separator: "\n")
    }
}

struct Druckleiste: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View { wpLeiste(wp) }

    private func wpLeiste(_ f: WPFarben) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            status
            if m.einfach, m.profil.trommeln >= 2, m.dokument != nil, m.probeblatt == nil,
               m.geraet.sperre == nil, !m.sendezustand.laeuft {
                einfachZuordnung
            } else if m.zweifarbig, m.geraet.sperre == nil, !m.sendezustand.laeuft {
                let a = m.farbauftrag
                HStack(spacing: 6) {
                    Image(nsImage: Inkmuster.bild(a.ink, groesse: 10, eckig: true))
                    Image(nsImage: Inkmuster.bild(a.ink2, groesse: 10, eckig: true))
                    Text("Zweifarbig: \(a.ink.name) und \(a.ink2.name)")
                }
                .font(.system(size: 12))
                .help(String(localized: "Farbcodes: Trommel 1 \(a.ink.code), Trommel 2 \(a.ink2.code). Ändern unter „Drucken“."))
                if !m.farbBlatt, m.gedruckteSeiten.count % 2 == 1 {
                    Text("Ungerade Seitenzahl: auf dem letzten Blatt bleibt Trommel 2 leer.")
                        .font(.system(size: 11))
                        .foregroundStyle(f.leise)
                }
            } else if m.profil.trommeln >= 2, m.geraet.sperre == nil, !m.sendezustand.laeuft {
                let a = m.farbauftrag
                HStack(spacing: 6) {
                    Image(nsImage: Inkmuster.bild(a.ink, groesse: 10, eckig: true))
                    Text("Auf Trommel \(a.trommel): \(a.ink.name)")
                }
                .font(.system(size: 12))
                .help(String(localized: "Trommel \(a.trommel), Farbcode \(a.farbcode). Ändern unter „Drucken“."))
            }
            if !m.sendezustand.laeuft, m.probeblatt == nil {
                ForEach(m.farbHinweise, id: \.self) { h in
                    Text(verbatim: h)
                        .font(.system(size: 11))
                        .foregroundStyle(f.leise)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let s = m.geraet.sperre, !m.sendezustand.laeuft {
                Text(s)
                    .font(.system(size: 11))
                    .foregroundStyle(f.leise)
            }
            if m.probeblatt != nil {
                if !m.sendezustand.laeuft {
                    Text("1 Master · 1 Blatt")
                        .font(.system(size: 11))
                        .foregroundStyle(f.leise)
                }
            } else if !m.einfach, !m.sendezustand.laeuft {
                VerbrauchZeile(f: f)
            }
            HStack(spacing: 8) {
                if m.sendezustand.laeuft {
                    Button("Abbrechen", role: .cancel) { m.druckenAbbrechen() }
                        .buttonStyle(WPKnopfStil(hoehe: 36))
                } else if m.probeblatt != nil {
                    Button("Abbrechen", role: .cancel) { m.probeblatt = nil }
                        .buttonStyle(WPKnopfStil(hoehe: 36))
                        .keyboardShortcut(.cancelAction)
                }
                if m.probeblatt != nil {
                    Button("Probeblatt drucken") { m.probeblattDrucken() }
                        .buttonStyle(WPDruckknopfStil())
                        .keyboardShortcut(.defaultAction)
                        .disabled(!m.kannProbeblattDrucken)
                } else {
                    Button { m.druckenStarten() } label: {
                        Text(druckText)
                    }
                    .buttonStyle(WPDruckknopfStil())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!m.kannDrucken)
                }
            }
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16))
        .background(f.papier)
        .overlay(alignment: .top) { WPLinie(farbe: f.linie) }
    }


    private var einfachZuordnung: some View {
        let a = m.farbauftrag
        let st = m.blattStellen(1)
        func seite(_ s: Int?, _ t: Int) -> Int? {
            guard let s, m.farbBlatt else { return s }
            return m.wahl(seite: s, stelle: t)?.leer == true ? nil : s
        }
        let zeilen: [(trommel: Int, ink: Ink, seite: Int?)] = a.zweifarbig
            ? [(1, a.ink, seite(st[0], 1)), (2, a.ink2, seite(st[1], 2))]
            : [(a.trommel, a.ink, m.gedruckteSeiten.first)]
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(zeilen, id: \.trommel) { z in
                HStack(spacing: 6) {
                    Image(nsImage: Inkmuster.bild(z.ink, groesse: 10, eckig: true))
                    if let s = z.seite {
                        Text("Trommel \(z.trommel): PDF-Seite \(s)")
                    } else {
                        Text("Trommel \(z.trommel): leerer Master")
                    }
                }
                .help(String(localized: "Trommel \(z.trommel): \(z.ink.name), Farbcode \(z.ink.code). Ändern unter „Drucken“."))
            }
        }
        .font(.system(size: 12))
        .monospacedDigit()
    }

    private var druckText: String {
        if m.einfach {
            if m.zweifarbig { return String(localized: "2 Master erstellen") }
            let t = m.farbauftrag.trommel
            return t > 0 ? String(localized: "Master für Trommel \(t) erstellen") : String(localized: "Master erstellen")
        }
        if m.zweifarbig {
            let b = m.blaetter.count
            return b == 1 ? String(localized: "1 Blatt drucken") : String(localized: "\(b) Blatt drucken")
        }
        let n = m.gedruckteSeiten.count
        return n == 1 ? String(localized: "1 Seite drucken") : String(localized: "\(n) Seiten drucken")
    }

    @ViewBuilder private var status: some View {
        switch m.sendezustand {
        case .bereit:
            EmptyView()
        case .rastern(let fertig, let gesamt):
            VStack(alignment: .leading, spacing: 4) {
                Text("Rechne Seite \(min(fertig + 1, gesamt)) von \(gesamt) …").font(.callout)
                ProgressView(value: Double(fertig), total: Double(max(gesamt, 1)))
            }
        case .blatt(let art, let fertig, let gesamt):
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: art.rechnet).font(.callout)
                ProgressView(value: Double(fertig), total: Double(max(gesamt, 1)))
            }
        case .verbinden:
            HStack {
                ProgressView().controlSize(.small)
                Text("Verbinde mit dem Riso …").font(.callout)
            }
        case .senden(let gesendet, let gesamt, _, let letzte):
            TimelineView(.periodic(from: .now, by: 1)) { kontext in
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sende \(USBFehler.mb(gesendet)) von \(USBFehler.mb(gesamt)) …").font(.callout)
                    ProgressView(value: Double(gesendet), total: Double(max(gesamt, 1)))
                    if kontext.date.timeIntervalSince(letzte) > 3 {
                        Text("Der Riso nimmt gerade nichts an. Druckt er noch? Es wird bis zu \(Int(m.zeitlimit)) s gewartet.")
                            .font(.system(size: 11))
                            .foregroundStyle(wp.warnung)
                    }
                }
            }
        case .fertig(let bytes, let sekunden, let ablauf):
            meldung(symbol: "checkmark.circle.fill", farbe: .green,
                    titel: String(localized: "An den Riso gesendet"),
                    text: String(localized: "\(USBFehler.mb(bytes)) in \(sekunden, format: .number.precision(.fractionLength(1))) s. ")
                        + ablaufHinweis(ablauf),
                    masterHilfe: true)
        case .fehler(let titel, let hinweis):
            meldung(symbol: "exclamationmark.triangle.fill", farbe: .red, titel: titel, text: hinweis, protokoll: true)
        }
    }

    private func ablaufHinweis(_ a: Ablauf) -> String {
        switch a {
        case .automatisch: String(localized: "Der Riso druckt jetzt.")
        case .pauseVorMastern: String(localized: "Der Riso wartet vor dem Mastern: am Gerät Start drücken.")
        case .pauseVorDruck: ""
        case .autodruckAus: String(localized: "Autodruck ist aus: am Gerät weiter bedienen.")
        }
    }

    @ViewBuilder
    private func meldung(symbol: String, farbe: Color, titel: String, text: String, protokoll: Bool = false,
                         masterHilfe: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Rectangle()
                .fill(protokoll ? wp.warnung : wp.tinte)
                .frame(width: 10, height: 10)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.system(size: 13, weight: .semibold))
                Text(text).font(.system(size: 11)).foregroundStyle(wp.leise)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if masterHilfe {
                    MasterHilfeZeile()
                }
                if protokoll {
                    Button("Protokoll zeigen") { ProtokollFenster.zeigen() }
                        .buttonStyle(WPKnopfStil(klein: true))
                        .padding(.top, 4)
                        .help("Protokoll von Rechnen und Senden")
                }
            }
            Spacer(minLength: 0)
            Button("Schließen") { m.meldungSchliessen() }
                .buttonStyle(WPKnopfStil(klein: true))
                .help("Meldung schließen")
        }
    }
}

private struct MasterHilfeZeile: View {
    @Environment(\.wp) private var wp
    @State private var offen = false

    private static let bildBreite: CGFloat = 320
    private static var bildName: String {
        Bundle.main.preferredLocalizations.first == "en" ? "RisoPauseHilfe-en" : "RisoPauseHilfe"
    }

    var body: some View {
        Button { offen.toggle() } label: {
            HStack(spacing: 5) {
                Text("Master wird nicht erstellt?").font(.system(size: 11)).foregroundStyle(wp.leise)
                ZStack {
                    Circle().strokeBorder(wp.tinte, lineWidth: 1)
                    Text(verbatim: "?").font(.system(size: 10, weight: .semibold)).foregroundStyle(wp.tinte)
                }
                .frame(width: 15, height: 15)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Wo am Riso weitermachen?")
        .popover(isPresented: $offen, arrowEdge: .leading) {
            VStack(alignment: .leading, spacing: 8) {
                if let bild = NSImage(named: Self.bildName) {
                    Image(nsImage: bild)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: Self.bildBreite)
                        .accessibilityLabel(Text("Display des Riso: unten rechts den Knopf „Pause“ antippen"))
                }
                Text("Tippe am Riso unten rechts auf „Pause“, um im darauffolgenden Menü den Master zu erstellen.")
                    .font(.system(size: 11))
                    .foregroundStyle(wp.tinte)
                    .frame(width: Self.bildBreite, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(wp.papier)
        }
        #if DEBUG
        .onAppear {
            let aktionen = ProcessInfo.processInfo.environment["RISO_FENSTERFOTO_AKTION"] ?? ""
            if aktionen.split(separator: ",").contains("masterhilfe") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { offen = true }
            }
        }
        #endif
    }
}
