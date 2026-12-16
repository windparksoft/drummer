import AppKit
import SwiftUI

nonisolated enum Erscheinung: String, CaseIterable, Sendable {
    case hell, dunkel, system

    static let schluessel = "erscheinung"

    var name: String {
        switch self {
        case .hell: String(localized: "Hell")
        case .dunkel: String(localized: "Dunkel")
        case .system: String(localized: "System")
        }
    }

    static var gewaehlt: Erscheinung {
        UserDefaults.standard.string(forKey: schluessel).flatMap(Erscheinung.init) ?? .hell
    }

    @MainActor func anwenden() {
        switch self {
        case .hell: NSApp.appearance = NSAppearance(named: .aqua)
        case .dunkel: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .system: NSApp.appearance = nil
        }
    }
}

nonisolated enum Sprache: String, CaseIterable, Sendable {
    case system, de, en

    static let schluessel = "sprache"

    var name: String {
        switch self {
        case .system: String(localized: "System")
        case .de: "Deutsch"
        case .en: "English"
        }
    }

    func setzen() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
    }
}

nonisolated enum Akzentfarbe: String, CaseIterable, Sendable {
    case gruen, lila, schwarz

    static let schluessel = "akzentfarbe"

    var name: String {
        switch self {
        case .gruen: String(localized: "Grün")
        case .lila: String(localized: "Lila")
        case .schwarz: String(localized: "Schwarz")
        }
    }
}

nonisolated struct WPFarben: Equatable, Sendable {
    var papier: Color
    var nebel: Color
    var tinte: Color
    var leise: Color
    var linie: Color
    var wahl: Color
    var wahlText: Color
    var warnung: Color
    var dunkel: Bool

    init(dunkel: Bool, akzent: Akzentfarbe) {
        self.dunkel = dunkel
        if dunkel {
            papier = Self.hex(0x171717)
            nebel = Self.hex(0x232627)
            tinte = Self.hex(0xF2EEEC)
            leise = Self.hex(0xA6A29F)
            linie = Self.hex(0xF2EEEC, 0.18)
            warnung = Self.hex(0xFF6B55)
        } else {
            papier = Self.hex(0xFDF9F8)
            nebel = Self.hex(0xE8ECED)
            tinte = Self.hex(0x141414)
            leise = Self.hex(0x6E6E6E)
            linie = Self.hex(0x141414, 0.2)
            warnung = Self.hex(0xE5402B)
        }
        switch akzent {
        case .gruen:
            wahl = Self.hex(dunkel ? 0x2F4537 : 0xCFE3D1)
            wahlText = tinte
        case .lila:
            wahl = Self.hex(dunkel ? 0x3E3644 : 0xE3DAE7)
            wahlText = tinte
        case .schwarz:
            wahl = tinte
            wahlText = papier
        }
    }

    static let hell = WPFarben(dunkel: false, akzent: .gruen)

    static let blattTinte = hex(0x141414)

    static let ampelRot = hex(0xFF5F57)
    static let ampelGelb = hex(0xFEBC2E)
    static let ampelGruen = hex(0x28C840)

    static let bannerGelb = hex(0xFFE24A)

    static func hex(_ v: UInt32, _ deckkraft: Double = 1) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255,
              blue: Double(v & 0xFF) / 255, opacity: deckkraft)
    }
}

private nonisolated struct WPSchluessel: EnvironmentKey {
    static let defaultValue = WPFarben.hell
}

private nonisolated struct WPKanteSchluessel: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private nonisolated struct WPBisZumRandSchluessel: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    nonisolated var wp: WPFarben {
        get { self[WPSchluessel.self] }
        set { self[WPSchluessel.self] = newValue }
    }

    nonisolated var wpKante: CGFloat? {
        get { self[WPKanteSchluessel.self] }
        set { self[WPKanteSchluessel.self] = newValue }
    }

    nonisolated var wpBisZumRand: Bool {
        get { self[WPBisZumRandSchluessel.self] }
        set { self[WPBisZumRandSchluessel.self] = newValue }
    }

    nonisolated var wpOffen: Bool {
        get { self[WPOffenSchluessel.self] }
        set { self[WPOffenSchluessel.self] = newValue }
    }
}

private nonisolated struct WPOffenSchluessel: EnvironmentKey {
    static let defaultValue = false
}

private struct OberflaecheWaehlen: ViewModifier {
    @AppStorage(Akzentfarbe.schluessel) private var akzent = Akzentfarbe.gruen
    @Environment(\.colorScheme) private var schema

    func body(content: Content) -> some View {
        let f = WPFarben(dunkel: schema == .dark, akzent: akzent)
        content
            .environment(\.wp, f)
            .tint(f.tinte)
            .foregroundStyle(f.tinte)
            .buttonStyle(WPKnopfStil())
            .toggleStyle(WPHakenStil())
            .labeledContentStyle(WPZeilenStil())
            .disclosureGroupStyle(WPAufklappStil())
    }
}

extension View {
    func oberflaeche() -> some View { modifier(OberflaecheWaehlen()) }

    func zeigerHand() -> some View {
        onHover { ueber in
            if ueber { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }

    func hakenStil() -> some View { toggleStyle(WPHakenStil()) }

    func hilfe(_ text: String?) -> some View { modifier(Hilfe(text: text)) }

    func anDerKante() -> some View { modifier(AnDerKante()) }
}

private struct AnDerKante: ViewModifier {
    @Environment(\.wpKante) private var kante

    func body(content: Content) -> some View {
        if let kante {
            content.padding(.leading, kante)
        } else {
            content
        }
    }
}

private struct Hilfe: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text, !text.isEmpty { content.help(text) } else { content }
    }
}

struct Abschnitt<Inhalt: View, Fuss: View>: View {
    @Environment(\.wp) private var wp
    let titel: Text?
    let inhalt: Inhalt
    let fuss: Fuss
    var info: (hilfe: LocalizedStringKey, aktion: () -> Void)?

    init(_ titel: LocalizedStringKey, @ViewBuilder inhalt: () -> Inhalt, @ViewBuilder fuss: () -> Fuss) {
        self.titel = Text(titel)
        self.inhalt = inhalt()
        self.fuss = fuss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let titel {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    titel.font(.system(size: 13, weight: .semibold))
                    if let info {
                        Button(action: info.aktion) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 12))
                                .foregroundStyle(wp.leise)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .zeigerHand()
                        .help(Text(info.hilfe))
                        .accessibilityLabel(Text(info.hilfe))
                    }
                }
            }
            inhalt
            fuss
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { WPLinie(farbe: wp.linie) }
    }
}

extension Abschnitt where Fuss == EmptyView {
    init(_ titel: LocalizedStringKey, @ViewBuilder inhalt: () -> Inhalt) {
        self.init(titel, inhalt: inhalt, fuss: { EmptyView() })
    }

    init(_ titel: LocalizedStringKey, info hilfe: LocalizedStringKey, aktion: @escaping () -> Void,
         @ViewBuilder inhalt: () -> Inhalt) {
        self.init(titel, inhalt: inhalt, fuss: { EmptyView() })
        self.info = (hilfe, aktion)
    }

    init(@ViewBuilder ohneTitel inhalt: () -> Inhalt) {
        self.titel = nil
        self.inhalt = inhalt()
        self.fuss = EmptyView()
    }
}

struct WPLinie: View {
    let farbe: Color
    var senkrecht = false

    var body: some View {
        Rectangle().fill(farbe)
            .frame(width: senkrecht ? 1 : nil, height: senkrecht ? nil : 1)
    }
}

struct WPKnopfStil: ButtonStyle {
    var an = false
    var klein = false
    var breit = false
    var feld: CGFloat?
    var hoehe: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        WPKnopf(inhalt: configuration.label, gedrueckt: configuration.isPressed,
                an: an, klein: klein, breit: breit, feld: feld, hoehe: hoehe)
    }
}

private struct WPKnopf<L: View>: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    @Environment(\.wpKante) private var kante
    @Environment(\.wpBisZumRand) private var bisZumRand
    let inhalt: L
    let gedrueckt: Bool
    let an: Bool
    let klein: Bool
    let breit: Bool
    let feld: CGFloat?
    let hoehe: CGFloat?

    var body: some View {
        let f = wp
        let fuellen = feld != nil && kante != nil && bisZumRand
        let rand = feld != nil ? f.linie : (aktiv ? f.tinte : f.leise)
        inhalt
            .font(.system(size: klein ? 11 : 12))
            .lineLimit(1)
            .padding(.horizontal, feld != nil ? 8 : (klein ? 6 : 10))
            .frame(width: fuellen ? nil : feld, alignment: .leading)
            .frame(maxWidth: breit || fuellen ? .infinity : nil, alignment: .leading)
            .frame(height: hoehe ?? (klein ? 20 : 24))
            .foregroundStyle(aktiv ? (an ? f.wahlText : f.tinte) : f.leise)
            .background(an ? f.wahl : f.papier, ignoresSafeAreaEdges: [])
            .overlay { if gedrueckt { Rectangle().fill(f.tinte.opacity(0.12)) } }
            .overlay(Rectangle().strokeBorder(rand, lineWidth: 1))
            .contentShape(Rectangle())
    }
}

struct WPDruckknopfStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        WPDruckknopf(inhalt: configuration.label, gedrueckt: configuration.isPressed)
    }
}

private struct WPDruckknopf<L: View>: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    let inhalt: L
    let gedrueckt: Bool

    var body: some View {
        let f = wp
        inhalt
            .font(.system(size: 14))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .foregroundStyle(f.papier)
            .background(f.tinte.opacity(aktiv ? (gedrueckt ? 0.8 : 1) : 0.3), ignoresSafeAreaEdges: [])
            .contentShape(Rectangle())
    }
}

struct WPHakenStil: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        WPHaken(configuration: configuration)
    }
}

private struct WPHaken: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    let configuration: ToggleStyleConfiguration

    var body: some View {
        let f = wp
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                WPKaestchen(an: configuration.isOn, rand: aktiv ? f.tinte : f.leise,
                            voll: aktiv ? f.tinte : f.leise, haken: f.papier, grund: f.papier)
                configuration.label
            }
            .frame(minHeight: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(aktiv ? f.tinte : f.leise)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

struct WPKaestchen: View {
    let an: Bool
    let rand: Color
    let voll: Color
    let haken: Color
    let grund: Color

    var body: some View {
        ZStack {
            Rectangle().fill(an ? voll : grund)
            Rectangle().strokeBorder(rand, lineWidth: 1)
            if an {
                Path { p in
                    p.move(to: CGPoint(x: 4.5, y: 7.7))
                    p.addLine(to: CGPoint(x: 6.7, y: 9.9))
                    p.addLine(to: CGPoint(x: 10.5, y: 5.3))
                }
                .stroke(haken, style: StrokeStyle(lineWidth: 1.6, lineCap: .square))
            }
        }
        .frame(width: 15, height: 15)
    }
}

struct WPZeilenStil: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        WPZeile(configuration: configuration)
    }
}

private struct WPZeile: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    @Environment(\.wpKante) private var kante
    let configuration: LabeledContentStyleConfiguration

    var body: some View {
        if let kante {
            HStack(spacing: 0) {
                configuration.label
                    .foregroundStyle(aktiv ? wp.tinte : wp.leise)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 6)
                    .frame(width: kante, alignment: .leading)
                configuration.content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 24)
        } else {
            HStack(spacing: 8) {
                configuration.label
                    .foregroundStyle(aktiv ? wp.tinte : wp.leise)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 8)
                configuration.content
            }
            .frame(minHeight: 24)
        }
    }
}

struct WPAufklappStil: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        WPAufklapper(configuration: configuration)
    }
}

private struct WPAufklapper: View {
    @Environment(\.wp) private var wp
    let configuration: DisclosureGroupStyleConfiguration

    var body: some View {
        let f = wp
        VStack(alignment: .leading, spacing: 8) {
            Button { configuration.isExpanded.toggle() } label: {
                HStack(spacing: 8) {
                    WPWinkel(farbe: f.tinte)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(f.nebel)
                .padding(.horizontal, -8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .environment(\.wpOffen, configuration.isExpanded)
            if configuration.isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    configuration.content
                }
            }
        }
    }
}

private struct WPWinkel: View {
    let farbe: Color

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 2, y: 1))
            p.addLine(to: CGPoint(x: 5.5, y: 4.5))
            p.addLine(to: CGPoint(x: 2, y: 8))
        }
        .stroke(farbe, style: StrokeStyle(lineWidth: 1.4, lineCap: .square))
        .frame(width: 8, height: 9)
        .accessibilityHidden(true)
    }
}

struct WPAufklappTitel<Zusammenfassung: View>: View {
    @Environment(\.wp) private var wp
    @Environment(\.wpOffen) private var offen
    let titel: LocalizedStringKey
    var custom = false
    @ViewBuilder let zusammenfassung: () -> Zusammenfassung

    var body: some View {
        let f = wp
        HStack(spacing: 6) {
            Text(titel)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 8)
            if custom {
                Text("Custom")
                    .font(.system(size: 12))
                    .foregroundStyle(f.wahlText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(f.wahl)
                    .fixedSize()
                    .help("Eigene Einstellung, keine der vier Vorlagen")
            }
            if !offen {
                zusammenfassung()
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(f.leise)
                    .lineLimit(1)
            }
        }
    }
}

struct WPOption<T: Hashable> {
    let wert: T
    let text: Text
    var hilfe: String?

    init(_ wert: T, _ titel: LocalizedStringKey, hilfe: String? = nil) {
        self.wert = wert
        self.text = Text(titel)
        self.hilfe = hilfe
    }

    init(_ wert: T, text: String, hilfe: String? = nil) {
        self.wert = wert
        self.text = Text(verbatim: text)
        self.hilfe = hilfe
    }
}

struct WPSegment<T: Hashable>: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    @Binding var auswahl: T
    let optionen: [WPOption<T>]
    var breite: CGFloat? = 160
    var gesperrt: Set<T> = []

    var body: some View {
        let f = wp
        WPSegmentReihe {
            ForEach(optionen.indices, id: \.self) { i in
                let o = optionen[i]
                let an = o.wert == auswahl
                let geht = aktiv && !gesperrt.contains(o.wert)
                if i > 0 {
                    WPLinie(farbe: aktiv ? f.tinte : f.leise, senkrecht: true)
                        .layoutValue(key: WPTrenner.self, value: true)
                }
                Button { auswahl = o.wert } label: {
                    o.text
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .foregroundStyle(an ? (aktiv ? f.wahlText : f.leise) : (geht ? f.tinte : f.leise))
                        .background(an ? f.wahl : Color.clear, ignoresSafeAreaEdges: [])
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(gesperrt.contains(o.wert))
                .hilfe(o.hilfe)
                .accessibilityAddTraits(an ? .isSelected : [])
            }
        }
        .frame(width: breite, height: 24)
        .frame(maxWidth: breite == nil ? .infinity : nil)
        .background(f.papier, ignoresSafeAreaEdges: [])
        .overlay(Rectangle().strokeBorder(aktiv ? f.tinte : f.leise, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

private nonisolated struct WPTrenner: LayoutValueKey {
    static let defaultValue = false
}

struct WPSegmentReihe: SwiftUI.Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let breite = proposal.width ?? subviews.reduce(0) { $0 + ceil($1.sizeThatFits(.unspecified).width) }
        return CGSize(width: breite, height: proposal.height ?? 24)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let b = breiten(bounds.width, subviews)
        var x = bounds.minX
        for (s, w) in zip(subviews, b) {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w
        }
    }

    private func breiten(_ gesamt: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        var trenner: [Bool] = []
        var ideal: [CGFloat] = []
        var fest: CGFloat = 0
        var summe: CGFloat = 0
        for s in subviews {
            let t = s[WPTrenner.self]
            let w = ceil(s.sizeThatFits(.unspecified).width)
            trenner.append(t)
            ideal.append(w)
            if t { fest += w } else { summe += w }
        }
        let n = CGFloat(trenner.filter { !$0 }.count)
        guard n > 0 else { return ideal }
        let platz = max(0, gesamt - fest)
        let gleich = platz / n
        var gleichPasst = true
        for i in ideal.indices where !trenner[i] && ideal[i] > gleich { gleichPasst = false }
        var b: [CGFloat] = []
        for i in ideal.indices {
            if trenner[i] {
                b.append(ideal[i])
            } else if gleichPasst || summe > platz {
                b.append(gleich)
            } else {
                b.append(ideal[i] + (platz - summe) / n)
            }
        }
        return b
    }
}

struct WPEintrag {
    var titel = ""
    var bild: NSImage?
    var an = false
    var trenner = false
    var ueberschrift = false
    var hilfe: String?
    var aus = false
    var aktion: () -> Void = {}

    static var linie: WPEintrag { WPEintrag(trenner: true) }

    static func kopf(_ titel: String) -> WPEintrag { WPEintrag(titel: titel, ueberschrift: true) }

    static func wahl<T: Hashable>(_ auswahl: Binding<T>, _ optionen: [(T, String)]) -> [WPEintrag] {
        optionen.map { wert, titel in
            WPEintrag(titel: titel, an: auswahl.wrappedValue == wert) { auswahl.wrappedValue = wert }
        }
    }
}

struct WPMenue: View {
    @Environment(\.wp) private var wp
    let text: String
    var bild: NSImage?
    var breite: CGFloat? = 160
    var pfeil = false
    let eintraege: () -> [WPEintrag]
    @State private var anker = WPMenueAnker()

    var body: some View {
        Button { anker.zeigen(eintraege()) } label: {
            HStack(spacing: 6) {
                if let bild { Image(nsImage: bild) }
                Text(verbatim: text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .truncationMode(.tail)
                if breite != nil || pfeil {
                    if breite != nil { Spacer(minLength: 0) }
                    Text(verbatim: "▾")
                        .font(.system(size: 10))
                        .foregroundStyle(wp.leise)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(WPKnopfStil(feld: breite))
        .background(WPAnkerAnsicht(anker: anker))
        .accessibilityValue(Text(verbatim: text))
    }
}

final class WPMenueAnker {
    weak var ansicht: NSView?
    private var ziele: [WPMenueZiel] = []

    func zeigen(_ eintraege: [WPEintrag]) {
        guard let v = ansicht else { return }
        let menue = NSMenu()
        menue.autoenablesItems = false
        ziele = []
        var gewaehlt: NSMenuItem?
        for e in eintraege {
            if e.trenner {
                menue.addItem(.separator())
                continue
            }
            if e.ueberschrift {
                menue.addItem(.sectionHeader(title: e.titel))
                continue
            }
            let z = WPMenueZiel(e.aktion)
            ziele.append(z)
            let item = NSMenuItem(title: e.titel, action: #selector(WPMenueZiel.los(_:)), keyEquivalent: "")
            item.target = z
            item.image = e.bild
            if e.bild != nil, #available(macOS 27, *) { item.preferredImageVisibility = .visible }
            item.toolTip = e.hilfe
            item.isEnabled = !e.aus
            item.state = e.an ? .on : .off
            if e.an && gewaehlt == nil { gewaehlt = item }
            menue.addItem(item)
        }
        menue.minimumWidth = v.bounds.width
        let punkt = gewaehlt != nil ? NSPoint(x: -12, y: 1) : NSPoint(x: 0, y: v.bounds.height + 2)
        menue.popUp(positioning: gewaehlt, at: punkt, in: v)
    }
}

final class WPMenueZiel: NSObject {
    let aktion: () -> Void

    init(_ aktion: @escaping () -> Void) {
        self.aktion = aktion
    }

    @objc func los(_ sender: Any?) { aktion() }
}

private final class GekippteAnsicht: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct WPAnkerAnsicht: NSViewRepresentable {
    let anker: WPMenueAnker

    func makeNSView(context: Context) -> NSView {
        let v = GekippteAnsicht()
        anker.ansicht = v
        return v
    }

    func updateNSView(_ v: NSView, context: Context) { anker.ansicht = v }
}

struct ZahlMitKnoepfen: View {
    @Binding var wert: Int
    let bereich: ClosedRange<Int>

    var body: some View {
        Zahlenfeld(ganz: $wert, bereich: bereich)
    }
}

struct WPPlusMinus: View {
    @Binding var wert: Double
    let bereich: ClosedRange<Double>
    let schritt: Double

    var body: some View {
        HStack(spacing: 4) {
            Button { wert = max(bereich.lowerBound, wert - schritt) } label: {
                Text(verbatim: "−").frame(width: 10)
            }
            .buttonStyle(WPKnopfStil())
            .disabled(wert <= bereich.lowerBound)
            .accessibilityLabel(Text("Weniger"))
            Button { wert = min(bereich.upperBound, wert + schritt) } label: {
                Text(verbatim: "+").frame(width: 10)
            }
            .buttonStyle(WPKnopfStil())
            .disabled(wert >= bereich.upperBound)
            .accessibilityLabel(Text("Mehr"))
        }
    }
}

struct WPRegler: View {
    @Environment(\.wp) private var wp
    @Environment(\.isEnabled) private var aktiv
    @Binding var wert: Int
    let einheit: String
    var breite: CGFloat = 44

    var body: some View {
        HStack {
            if aktiv {
                regler
            } else {
                regler
                    .colorMultiply(Color(white: wp.dunkel ? 0.6 : 0.7))
                    .opacity(0.5)
            }
            Text(verbatim: "\(wert) \(einheit)")
                .monospacedDigit()
                .foregroundStyle(aktiv ? wp.tinte : wp.leise)
                .frame(width: breite, alignment: .trailing)
        }
    }

    private var regler: some View {
        Slider(value: Binding(get: { Double(wert) }, set: { wert = Int($0.rounded()) }), in: 0...100, step: 5)
    }
}

struct RasterKreis: View {
    enum Art { case raster, korn, text, linie, flaeche }

    let art: Art
    var groesse: CGFloat = 26
    let farbe: Color
    let grund: Color
    var deckung = 0.8
    var zellen = 6
    var koerner = 32

    init(_ vorlage: Vorlage, groesse: CGFloat = 26, farbe: Color, grund: Color) {
        switch vorlage {
        case .fotoGerastert: art = .raster
        case .fotoGekoernt: art = .korn
        case .textLinie: art = .text
        case .flaechig: art = .flaeche
        }
        self.groesse = groesse
        self.farbe = farbe
        self.grund = grund
    }

    var body: some View {
        Canvas { ctx, size in
            let g = min(size.width, size.height)
            let kreis = Path(ellipseIn: CGRect(x: 0, y: 0, width: g, height: g))
            switch art {
            case .text:
                let t = Text(verbatim: "Aa")
                    .font(.system(size: g * 0.66, weight: .medium))
                    .tracking(-0.02 * g * 0.66)
                    .foregroundStyle(farbe)
                ctx.draw(t, at: CGPoint(x: g / 2, y: g / 2))
            case .linie:
                let b = max(1.5, g / 14)
                ctx.stroke(Path(ellipseIn: CGRect(x: b / 2, y: b / 2, width: g - b, height: g - b)),
                           with: .color(farbe), lineWidth: b)
            case .flaeche:
                ctx.fill(kreis, with: .color(farbe))
            case .raster, .korn:
                ctx.fill(kreis, with: .color(farbe))
                ctx.clip(to: kreis)
                ctx.fill(art == .raster ? Self.loecher(g, zellen, deckung) : Self.koerner(g, koerner, deckung),
                         with: .color(grund))
            }
        }
        .frame(width: groesse, height: groesse)
        .accessibilityHidden(true)
    }

    static func loecher(_ g: CGFloat, _ n: Int, _ deckung: Double) -> Path {
        let a = g / CGFloat(n)
        let d = 2 * a * sqrt((1 - deckung) / .pi)
        let c = sqrt(0.5)
        var p = Path()
        for i in -n...n {
            for j in -n...n {
                let x = g / 2 + a * c * CGFloat(i - j)
                let y = g / 2 + a * c * CGFloat(i + j)
                if hypot(x - g / 2, y - g / 2) < g / 2 + d / 2 {
                    p.addEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                }
            }
        }
        return p
    }

    static func koerner(_ g: CGFloat, _ k: Int, _ deckung: Double) -> Path {
        let s = g / CGFloat(k)
        var zellen: [CGPoint] = []
        for i in 0..<k {
            for j in 0..<k {
                let x = (CGFloat(i) + 0.5) * s, y = (CGFloat(j) + 0.5) * s
                if hypot(x - g / 2, y - g / 2) < g / 2 { zellen.append(CGPoint(x: x, y: y)) }
            }
        }
        var z = 7
        func zufall() -> Double {
            z = (z * 16807) % 2147483647
            return Double(z) / 2147483647
        }
        if zellen.count > 1 {
            for i in stride(from: zellen.count - 1, to: 0, by: -1) {
                let j = Int(zufall() * Double(i + 1))
                zellen.swapAt(i, j)
            }
        }
        let zahl = Int(((1 - deckung) * Double(zellen.count)).rounded())
        let w = s + 0.004 * g
        var p = Path()
        for q in zellen.prefix(zahl) {
            p.addRect(CGRect(x: q.x - w / 2, y: q.y - w / 2, width: w, height: w))
        }
        return p
    }
}

struct FensterStil: NSViewRepresentable {
    let wp: WPFarben
    var ganzOben = false

    func makeNSView(context: Context) -> FensterSpaeher { FensterSpaeher() }

    func updateNSView(_ v: FensterSpaeher, context: Context) {
        v.wp = wp
        v.ganzOben = ganzOben
        v.anwenden()
    }
}

final class FensterSpaeher: NSView {
    var wp = WPFarben.hell
    var ganzOben = false
    private var beobachter: [NSObjectProtocol] = []

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        beobachter.forEach(NotificationCenter.default.removeObserver)
        beobachter = []
        if let w = window {
            beobachter = [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification]
                .map { name in
                    NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in
                        MainActor.assumeIsolated { self?.anwenden() }
                    }
                }
        }
        anwenden()
    }

    func anwenden() {
        guard let w = window else { return }
        w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(wp.papier)
        if ganzOben {
            w.titleVisibility = .hidden
            w.toolbar?.isVisible = false
            if !w.styleMask.contains(.fullSizeContentView) { w.styleMask.insert(.fullSizeContentView) }
            Self.ampelZeigen(w, false)
        }
    }

    private static func ampelZeigen(_ w: NSWindow, _ zeigen: Bool) {
        for k in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            w.standardWindowButton(k)?.isHidden = !zeigen
        }
    }
}

struct WPFensterLeiste: View {
    @Environment(\.wp) private var wp
    let titel: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                WPAmpel()
                Text(verbatim: titel)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.leading, fensterEcke - WPAmpel.durchmesser / 2)
            .frame(height: 2 * fensterEcke)
            .background { wp.papier.modifier(FensterZiehen()) }
            WPLinie(farbe: wp.linie)
        }
        .background(FensterStil(wp: wp, ganzOben: true))
    }
}

struct WPFensterRahmen<Inhalt: View>: View {
    let titel: String
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(spacing: 0) {
            WPFensterLeiste(titel: titel).oberflaeche()
            inhalt
        }
        .ignoresSafeArea(.container, edges: .top)
    }
}

@MainActor
func wpFensterAnlegen<Inhalt: View>(_ titel: String, stil: NSWindow.StyleMask, panel: Bool = false,
                                    sizing: NSHostingSizingOptions = [],
                                    @ViewBuilder inhalt: () -> Inhalt) -> NSWindow {
    let wurzel = WPFensterRahmen(titel: titel, inhalt: inhalt)
    let vc = NSHostingController(rootView: wurzel)
    if !sizing.isEmpty { vc.sizingOptions = sizing }
    let maske = stil.union([.titled, .fullSizeContentView])
    let f: NSWindow = panel
        ? NSPanel(contentRect: .zero, styleMask: maske, backing: .buffered, defer: false)
        : NSWindow(contentRect: .zero, styleMask: maske, backing: .buffered, defer: true)
    f.contentViewController = vc
    f.title = titel
    f.isReleasedWhenClosed = false
    vc.view.layoutSubtreeIfNeeded()
    let g = vc.view.fittingSize
    if g.width > 0, g.height > 0 { f.setContentSize(g) }
    return f
}

let fensterEcke: CGFloat = 16

final class FensterBezug {
    weak var fenster: NSWindow?
}

private final class FensterGreiferAnsicht: NSView {
    var bezug: FensterBezug?
    var neu: ((NSWindow) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        bezug?.fenster = window
        if let window { neu?(window) }
    }
}

private struct FensterGreifer: NSViewRepresentable {
    let bezug: FensterBezug
    let neu: (NSWindow) -> Void

    func makeNSView(context: Context) -> FensterGreiferAnsicht {
        let v = FensterGreiferAnsicht()
        v.bezug = bezug
        v.neu = neu
        return v
    }

    func updateNSView(_ v: FensterGreiferAnsicht, context: Context) {
        v.bezug = bezug
        v.neu = neu
    }
}

struct WPAmpel: View {
    @Environment(\.wp) private var wp
    @Environment(\.controlActiveState) private var fensterZustand
    @State private var bezug = FensterBezug()
    #if DEBUG
    private static let foto = ProcessInfo.processInfo.environment["RISO_AMPEL"] ?? ""
    @State private var darueber = foto == "darueber" || foto == "option"
    @State private var option = foto == "option"
    private var immerFarbig: Bool { Self.foto == "aktiv" }
    #else
    @State private var darueber = false
    @State private var option = false
    private var immerFarbig: Bool { false }
    #endif
    @State private var vollbild = false
    @State private var minimierbar = true
    @State private var zoombar = true
    @State private var tastenWaechter: Any?

    static let durchmesser: CGFloat = 14
    static let abstand: CGFloat = 8.5

    private enum Art { case schliessen, minimieren, zoomen }

    var body: some View {
        HStack(spacing: Self.abstand) {
            knopf(.schliessen, farbe: WPFarben.ampelRot) { bezug.fenster?.performClose(nil) }
                .accessibilityLabel(Text("Schließen"))
            knopf(.minimieren, farbe: WPFarben.ampelGelb, gesperrt: vollbild || !minimierbar) { bezug.fenster?.performMiniaturize(nil) }
                .accessibilityLabel(Text("Minimieren"))
            knopf(.zoomen, farbe: WPFarben.ampelGruen, gesperrt: !zoombar) {
                if NSEvent.modifierFlags.contains(.option) && !vollbild {
                    bezug.fenster?.performZoom(nil)
                } else {
                    bezug.fenster?.toggleFullScreen(nil)
                }
            }
            .accessibilityLabel(Text("Vollbild"))
        }
        .onHover { ueber in
            darueber = ueber
            optionBeobachten(ueber)
        }
        .onDisappear { optionBeobachten(false) }
        .background(FensterGreifer(bezug: bezug) { w in
            vollbild = w.styleMask.contains(.fullScreen)
            minimierbar = w.styleMask.contains(.miniaturizable)
            zoombar = w.styleMask.contains(.resizable)
        })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) {
            if ($0.object as? NSWindow) === bezug.fenster { vollbild = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) {
            if ($0.object as? NSWindow) === bezug.fenster { vollbild = false }
        }
        .modifier(FensterAktivieren())
    }

    private func knopf(_ art: Art, farbe: Color, gesperrt: Bool = false,
                       aktion: @escaping () -> Void) -> some View {
        let f = wp
        let farbig = (fensterZustand != .inactive || darueber || immerFarbig) && !gesperrt
        return Button(action: aktion) {
            ZStack {
                Circle().fill(farbig ? farbe : f.linie)
                if darueber && !gesperrt {
                    symbol(art)
                        .stroke(WPFarben.blattTinte.opacity(0.75), lineWidth: 1.2)
                    if art == .zoomen && !option {
                        symbolFlaeche().fill(WPFarben.blattTinte.opacity(0.75))
                    }
                }
            }
            .frame(width: Self.durchmesser, height: Self.durchmesser)
            .contentShape(Circle())
        }
        .buttonStyle(AmpelKnopfStil())
        .disabled(gesperrt)
    }

    private func symbol(_ art: Art) -> Path {
        Path { p in
            switch art {
            case .schliessen:
                p.move(to: CGPoint(x: 4.5, y: 4.5)); p.addLine(to: CGPoint(x: 9.5, y: 9.5))
                p.move(to: CGPoint(x: 9.5, y: 4.5)); p.addLine(to: CGPoint(x: 4.5, y: 9.5))
            case .minimieren:
                p.move(to: CGPoint(x: 3.5, y: 7)); p.addLine(to: CGPoint(x: 10.5, y: 7))
            case .zoomen:
                if option && !vollbild {
                    p.move(to: CGPoint(x: 3.5, y: 7)); p.addLine(to: CGPoint(x: 10.5, y: 7))
                    p.move(to: CGPoint(x: 7, y: 3.5)); p.addLine(to: CGPoint(x: 7, y: 10.5))
                }
            }
        }
    }

    private func symbolFlaeche() -> Path {
        Path { p in
            if vollbild {
                p.addLines([CGPoint(x: 6.3, y: 6.3), CGPoint(x: 3, y: 6.3), CGPoint(x: 6.3, y: 3)])
                p.closeSubpath()
                p.addLines([CGPoint(x: 7.7, y: 7.7), CGPoint(x: 11, y: 7.7), CGPoint(x: 7.7, y: 11)])
                p.closeSubpath()
            } else {
                p.addLines([CGPoint(x: 4, y: 4), CGPoint(x: 7.8, y: 4), CGPoint(x: 4, y: 7.8)])
                p.closeSubpath()
                p.addLines([CGPoint(x: 10, y: 10), CGPoint(x: 6.2, y: 10), CGPoint(x: 10, y: 6.2)])
                p.closeSubpath()
            }
        }
    }

    private func optionBeobachten(_ an: Bool) {
        if let w = tastenWaechter {
            NSEvent.removeMonitor(w)
            tastenWaechter = nil
        }
        option = an && NSEvent.modifierFlags.contains(.option)
        if an {
            tastenWaechter = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { e in
                option = e.modifierFlags.contains(.option)
                return e
            }
        }
    }
}

private struct AmpelKnopfStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay { if configuration.isPressed { Circle().fill(Color.black.opacity(0.2)) } }
    }
}

private struct FensterAktivieren: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.allowsWindowActivationEvents(true)
        } else {
            content
        }
    }
}

struct WPSpaltenKnopf: View {
    @Binding var an: Bool

    var body: some View {
        Button { an.toggle() } label: {
            Text("Rechte Spalte")
        }
        .buttonStyle(WPRundKnopfStil(an: an))
        .help("Rechte Spalte ein- und ausblenden")
        .accessibilityLabel(Text("Rechte Spalte"))
        .accessibilityAddTraits(an ? .isSelected : [])
    }
}

private struct WPRundKnopfStil: ButtonStyle {
    let an: Bool

    func makeBody(configuration: Configuration) -> some View {
        WPRundKnopf(an: an, gedrueckt: configuration.isPressed)
    }
}

private struct WPRundKnopf: View {
    @Environment(\.wp) private var wp
    let an: Bool
    let gedrueckt: Bool

    static let durchmesser: CGFloat = 24

    var body: some View {
        let f = wp
        let farbe = an ? f.wahlText : f.tinte
        ZStack {
            Circle().fill(an ? f.wahl : f.papier)
            if gedrueckt { Circle().fill(f.tinte.opacity(0.12)) }
            Circle().strokeBorder(f.tinte, lineWidth: 1)
            ZStack {
                if an {
                    Path(CGRect(x: 9, y: 0.5, width: 4.5, height: 10)).fill(farbe)
                }
                Path { p in
                    p.addRect(CGRect(x: 0.5, y: 0.5, width: 13, height: 10))
                    p.move(to: CGPoint(x: 9, y: 0.5)); p.addLine(to: CGPoint(x: 9, y: 10.5))
                }
                .stroke(farbe, lineWidth: 1)
            }
            .frame(width: 14, height: 11)
        }
        .frame(width: Self.durchmesser, height: Self.durchmesser)
        .contentShape(Circle())
    }
}

struct FensterZiehen: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .gesture(WindowDragGesture())
                .allowsWindowActivationEvents(true)
                .onTapGesture(count: 2) { NSApp.keyWindow?.performZoom(nil) }
        } else {
            content.onTapGesture(count: 2) { NSApp.keyWindow?.performZoom(nil) }
        }
    }
}
