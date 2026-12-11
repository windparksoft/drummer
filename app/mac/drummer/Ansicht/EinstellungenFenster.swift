import SwiftUI

struct EinstellungenFenster: View {
    private static var fenster: NSWindow?
    private static let wache = Bildschirmwache()

    static func zeigen(_ modell: AppModell) {
        if fenster == nil {
            let inhalt = NSHostingController(rootView: EinstellungenFenster().environment(modell))
            inhalt.sizingOptions = [.preferredContentSize]
            inhalt.safeAreaRegions = []
            let f = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: true)
            f.contentViewController = inhalt
            f.delegate = wache
            f.title = String(localized: "Einstellungen")
            f.isReleasedWhenClosed = false
            f.setFrameAutosaveName("Einstellungen")
            if !f.setFrameUsingName("Einstellungen") { f.center() }
            wache.oben = f.frame.maxY
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private final class Bildschirmwache: NSObject, NSWindowDelegate {
        var oben: CGFloat?

        func windowDidMove(_ n: Notification) {
            if let f = n.object as? NSWindow { oben = f.frame.maxY }
        }

        func windowDidResize(_ n: Notification) {
            guard let f = n.object as? NSWindow, let platz = (f.screen ?? NSScreen.main)?.visibleFrame else { return }
            var r = f.frame
            if let oben { r.origin.y = oben - r.height }
            r.origin.y = min(max(r.minY, platz.minY), platz.maxY - r.height)
            r.origin.x = min(max(r.minX, platz.minX), platz.maxX - r.width)
            if r.origin != f.frame.origin { f.setFrameOrigin(r.origin) }
            oben = f.frame.maxY
        }
    }

    static let breite: CGFloat = 580
    static let wpKante: CGFloat = 130
    static let feldbreite: CGFloat = 280

    var body: some View {
        EinstellungenInhalt().oberflaeche()
    }
}

private struct EinstellungenInhalt: View {
    @AppStorage("einstellungenReiter") private var reiter = "allgemein"
    @Environment(\.wp) private var f

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                WPAmpel()
                    .padding(.leading, fensterEcke - WPAmpel.durchmesser / 2)
                Spacer(minLength: 0)
            }
            .frame(height: 2 * fensterEcke)
            .background { f.papier.modifier(FensterZiehen()) }
            WPSegment(auswahl: $reiter, optionen: [
                WPOption("allgemein", "Allgemein"),
                WPOption("formate", "Formate"),
                WPOption("inks", "Inks"),
                WPOption("ueber", "Über"),
                WPOption("experimentell", "Experimentell"),
            ], breite: nil)
            .padding(EdgeInsets(top: 0, leading: 16, bottom: 16, trailing: 16))
            WPLinie(farbe: f.linie)
            switch reiter {
            case "formate": FormateReiter()
            case "inks": InkReiter()
            case "ueber": UeberReiter()
            case "experimentell": ExperimentellReiter()
            default: AllgemeinReiter()
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .background(f.papier)
        .background(FensterStil(wp: f, ganzOben: true))
    }
}

private struct HoechstensBildschirmhoch: ViewModifier {
    static let fensterrand: CGFloat = 110

    @State private var inhaltHoehe: CGFloat?

    func body(content: Content) -> some View {
        ScrollView(.vertical) {
            content
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inhaltHoehe = $0 }
        }
        .defaultScrollAnchor(ProcessInfo.processInfo.environment["RISO_LEISTE_UNTEN"] != nil ? .bottom : nil)
        .frame(height: inhaltHoehe.map { min($0, Self.hoehe) })
    }

    static var hoehe: CGFloat {
        let platz = (NSApp.keyWindow?.screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        return max(300, platz - fensterrand)
    }
}

private extension View {
    func hoechstensBildschirmhoch() -> some View { modifier(HoechstensBildschirmhoch()) }
}

private struct Blaetter<Inhalt: View>: View {
    @Environment(\.wp) private var wp
    let breite = EinstellungenFenster.breite
    @ViewBuilder let inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { inhalt }
            .environment(\.wpKante, EinstellungenFenster.wpKante)
            .environment(\.wpBisZumRand, false)
            .frame(width: breite)
            .background(wp.papier)
            .hoechstensBildschirmhoch()
    }
}

private struct Fusstext: View {
    @Environment(\.wp) private var wp
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(wp.leise)
            .fixedSize(horizontal: false, vertical: true)
            .anDerKante()
    }
}

private struct AllgemeinReiter: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @AppStorage(Erscheinung.schluessel) private var erscheinung = Erscheinung.hell
    @AppStorage(Akzentfarbe.schluessel) private var akzent = Akzentfarbe.gruen
    @AppStorage(Sprache.schluessel) private var sprache = Sprache.system
    @AppStorage(AppModell.erweitertStartenSchluessel) private var erweitertStarten = false
    @AppStorage("eigeneVorlagenZeigen") private var eigeneVorlagenZeigen = true
    @AppStorage("vorlagenGesperrt") private var vorlagenGesperrt = false
    @AppStorage("zeitlimit") private var zeitlimit = 60.0
    @AppStorage("protokollAusfuehrlich") private var ausfuehrlich = false
    @AppStorage("stromAufheben") private var stromAufheben = false

    var body: some View {
        @Bindable var m = m
        Blaetter {
            Abschnitt("Darstellung") {
                LabeledContent("Erscheinungsbild") {
                    WPSegment(auswahl: $erscheinung, optionen: Erscheinung.allCases.map { WPOption($0, text: $0.name) },
                              breite: EinstellungenFenster.feldbreite)
                }
                .onChange(of: erscheinung) { _, e in e.anwenden() }
                LabeledContent("Akzentfarbe") {
                    WPSegment(auswahl: $akzent, optionen: Akzentfarbe.allCases.map { WPOption($0, text: $0.name) },
                              breite: EinstellungenFenster.feldbreite)
                }
            }
            Abschnitt("Sprache") {
                LabeledContent("Sprache") {
                    WPSegment(auswahl: $sprache, optionen: Sprache.allCases.map { WPOption($0, text: $0.name) },
                              breite: EinstellungenFenster.feldbreite)
                }
                .onChange(of: sprache) { _, s in s.setzen() }
            } fuss: {
                Fusstext("Gilt nach einem Neustart von drummer.")
            }
            Abschnitt("Modus") {
                Toggle("Erweiterter Modus (⌘+)", isOn: Binding(get: { !m.einfach }, set: { m.einfach = !$0 }))
                    .anDerKante()
                Toggle("drummer immer im erweiterten Modus starten", isOn: $erweitertStarten)
                    .anDerKante()
            } fuss: {
                Fusstext("Erweitert druckt mehrere Seiten in einem Auftrag, mit Kopien, Druckdichte, Tempo und Ablauf. Dazu kommen Lage, Drehen und Position des Blatts, das Smiley-Raster und der Verbrauch über dem Druckknopf.")
            }
            Abschnitt("Gerät") {
                GeraeteWahl()
                LabeledContent("Jetzt") { Text(m.geraet.kurzText) }
                if let e = m.erkennung, m.risoDa {
                    LabeledContent("Kennung") {
                        Text(kennungText(e)).textSelection(.enabled)
                    }
                }
                if let s = m.geraet.sperre {
                    Text(s).foregroundStyle(wp.leise).fixedSize(horizontal: false, vertical: true)
                        .anDerKante()
                }
                TestseiteKnopf()
            }
            Abschnitt("Vorschau") {
                LabeledContent("Zweifarbig zeigen") {
                    WPMenue(text: m.zweifarbvorschau.name, breite: EinstellungenFenster.feldbreite) {
                        WPEintrag.wahl($m.zweifarbvorschau, Zweifarbvorschau.allCases.map { ($0, $0.name) })
                    }
                }
            } fuss: {
                Fusstext("Für den Zweifarbendruck am MZ. Je Trommel schwarz-weiß zeigt die Punkte eines Masters, übereinander beide Auszüge in den Ink-Farben (angenähert).")
            }
            Abschnitt("Eigene Vorlagen") {
                Toggle("Eigene Vorlagen zeigen", isOn: $eigeneVorlagenZeigen)
                    .anDerKante()
                Toggle("Vorlagen nur wählen, nicht ändern", isOn: $vorlagenGesperrt)
                    .disabled(!eigeneVorlagenZeigen)
                    .anDerKante()
            }
            Abschnitt("Senden") {
                Toggle("Nach dem Master immer anhalten", isOn: $m.immerPause)
                    .anDerKante()
                LabeledContent("Wartezeit") {
                    WPSegment(auswahl: $zeitlimit, optionen: [
                        WPOption(30.0, "30 s"), WPOption(60.0, "1 min"), WPOption(120.0, "2 min"), WPOption(300.0, "5 min"),
                    ], breite: EinstellungenFenster.feldbreite)
                }
            } fuss: {
                Fusstext("Angehalten macht der Riso den Master und wartet, bis man am Gerät „Pause“ antippt; im einfachen Modus immer. Die Wartezeit: so lange wartet drummer, bis der Riso den nächsten Auftrag annimmt, danach bricht es ab.")
            }
            Abschnitt("Protokoll") {
                Toggle("Ausführlich", isOn: $ausfuehrlich)
                    .anDerKante()
                    .onChange(of: ausfuehrlich) { _, an in
                        Protokoll.shared.schreib(.app, "Einstellung: Ausführlich \(an ? "an" : "aus")")
                    }
                Toggle("Letzten Auftrag aufheben", isOn: $stromAufheben)
                    .anDerKante()
                    .onChange(of: stromAufheben) { _, an in
                        Protokoll.shared.schreib(.app, "Einstellung: Strom aufheben \(an ? "an" : "aus")")
                        if !an, let d = Protokoll.shared.stromDatei { try? FileManager.default.removeItem(at: d) }
                    }
                HStack {
                    Button("Protokoll zeigen") { ProtokollFenster.zeigen() }
                    Button("Fehlerbericht sichern …") { Fehlerbericht.sichern() }
                }
                .anDerKante()
            } fuss: {
                Fusstext("Ausführlich protokolliert jeden gesendeten Block. Der aufgehobene Auftrag kann einem Fehlerbericht beigelegt werden.")
            }
        }
    }

    private func kennungText(_ e: Geraeteprofil.Erkennung) -> String {
        switch e {
        case .erkannt(_, let mdl, _): "MDL: \(mdl)"
        case .unbekannt(let mdl, let k): mdl.map { "MDL: \($0)" } ?? k
        case .nichtGelesen: String(localized: "nicht gelesen")
        }
    }
}

private struct TestseiteKnopf: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View {
        LabeledContent("Testseite") {
            HStack(spacing: 8) {
                Button("Testseite drucken (DIN A3)") { m.testseiteDrucken() }
                    .disabled(!m.kannTestseite)
                if let z = zustand { zustandText(z) }
            }
        }
        .help(hilfe)
    }

    private func zustandText(_ z: String) -> some View {
        Text(z)
            .font(.system(size: 11))
            .foregroundStyle(wp.leise)
    }

    private var zustand: String? {
        switch m.sendezustand {
        case .testseite: String(localized: "Rechne …")
        case .verbinden, .senden: String(localized: "Sende …")
        default: m.risoDa ? nil : String(localized: "Kein Riso am USB")
        }
    }

    private var hilfe: String {
        String(localized: "Druckt alle Raster und Körnungen auf DIN A3 mit den aktuellen Druckeinstellungen.")
    }
}

private struct FormateReiter: View {
    @Environment(AppModell.self) private var m

    private let spalten = [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)]

    var body: some View {
        let groessen = Papierformat.groessen(aus: m.profil.formate)
        let alleAn = groessen.allSatisfy { !m.formateAus.contains($0.groesse) }
        let alleAus = groessen.allSatisfy { m.formateAus.contains($0.groesse) }
        Blaetter {
            Abschnitt("Papierformate des \(m.profil.name)") {
                LazyVGrid(columns: spalten, alignment: .leading, spacing: 6) {
                    ForEach(groessen, id: \.groesse) { g in
                        Toggle(isOn: Binding(get: { !m.formateAus.contains(g.groesse) },
                                             set: { an in
                                                 if an { m.formateAus.remove(g.groesse) }
                                                 else { m.formateAus.insert(g.groesse) }
                                             })) {
                            Text(verbatim: g.formate[0].groessenLangName)
                        }
                        .hakenStil()
                    }
                }
                HStack {
                    Button("Alle anhaken") { m.formateAus.subtract(groessen.map(\.groesse)) }
                        .disabled(alleAn)
                    Button("Alle abhaken") { m.formateAus.formUnion(groessen.map(\.groesse)) }
                        .disabled(alleAus)
                }
            }
        }
    }
}

private struct InkReiter: View {
    @Environment(AppModell.self) private var m

    private let spalten = [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading),
                           GridItem(.flexible(), alignment: .leading)]

    var body: some View {
        @Bindable var m = m
        Blaetter {
            Abschnitt("Inks") {
                LazyVGrid(columns: spalten, alignment: .leading, spacing: 6) {
                    ForEach(m.inks.alle) { ink in
                        haken(ink) { Text(verbatim: ink.name) }
                    }
                }
            }
        }
    }

    private func haken<L: View>(_ ink: Ink, @ViewBuilder name: () -> L) -> some View {
        let an = m.inks.angehakt.contains(ink.id)
        return Toggle(isOn: Binding(get: { an }, set: { m.inks.haken(ink.id, an: $0) })) {
            HStack(spacing: 5) {
                Image(nsImage: Inkmuster.bild(ink, eckig: true))
                name()
            }
        }
        .hakenStil()
        .disabled(an && m.inks.angehakt.count == 1)
        .help(String(localized: "Farbcode \(ink.code), Farbwert \(ink.hex)"))
    }
}

private struct ExperimentellReiter: View {
    @Environment(AppModell.self) private var m

    var body: some View {
        @Bindable var m = m
        Blaetter {
            Abschnitt("Vorschau") {
                Toggle("Zulauf der Farbe zeigen", isOn: $m.zulaufZeigen)
                    .anDerKante()
            } fuss: {
                Fusstext("Zeigt die Übersicht ungefähr so, wie der Druck aussieht: jeder Punkt wächst rundum um den Farbzulauf aus den Raster-Details (Vorgabe 25 µm, beim Korn einstellbar), so wie die Farbe ins Papier läuft. Sie wird dadurch dunkler und ruhiger als die Punkte auf dem Master. Der Wert ist geschätzt und noch nicht am Gerät bestätigt. Die Lupe zeigt immer die Punkte auf dem Master; am Druck ändert sich nichts.")
            }
        }
    }
}

struct UeberReiter: View {
    @Environment(\.wp) private var wp
    @State private var maus = false
    @State private var dankMaus = false
    @State private var rasterOffen = UeberReiter.rasterOffenAmAnfang

    static var rasterOffenAmAnfang = false

    private static let windpark = URL(string: "https://www.windparkbooks.de")!
    private static let github = URL(string: "https://github.com/windparksoft/drummer")!

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private var name: some View {
        Text(verbatim: maus ? "ドラ間" : "drummer")
            .contentShape(Rectangle())
            .onHover { maus = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "drummer"))
    }

    private func zeile<I: View>(_ bezeichnung: Text, @ViewBuilder inhalt: () -> I) -> some View {
        HStack(alignment: .firstTextBaseline) {
            bezeichnung
                .foregroundStyle(wp.leise)
            Spacer(minLength: 16)
            inhalt()
        }
    }

    private func zeile(_ bezeichnung: LocalizedStringKey, _ inhalt: String) -> some View {
        zeile(Text(bezeichnung)) {
            Text(verbatim: inhalt).textSelection(.enabled)
        }
    }

    private func verweis(_ text: String, _ ziel: URL) -> some View {
        Link(destination: ziel) {
            Text(verbatim: text).underline()
        }
        .buttonStyle(.plain)
        .foregroundStyle(wp.tinte)
        .zeigerHand()
        .help(ziel.absoluteString)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            name
                .padding(.bottom, 4)
            zeile(Text("Entwicklung")) { verweis("windpark soft", Self.windpark) }
            zeile(Text("GitHub")) { verweis("windparksoft/drummer", Self.github) }
            zeile("Version", version)
            zeile(dankMaus ? Text(verbatim: "ba-dum-tss") : Text("Dank an")) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("Felix (für die sehr gute ")
                    Text("Namensidee").onHover { dankMaus = $0 }
                    Text(verbatim: ")")
                }
            }
            NurMitAlt {
                zeile(Text("Verlauf")) {
                    Button { VerlaufFenster.zeigen() } label: {
                        Text("Zeigen …").underline()
                    }
                    .buttonStyle(.plain)
                    .zeigerHand()
                }
            }
            rasterAufklapper
                .padding(.top, 14)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 32, leading: 32, bottom: 40, trailing: 32))
        .frame(width: EinstellungenFenster.breite)
        .hoechstensBildschirmhoch()
    }

    private var rasterAufklapper: some View {
        DisclosureGroup("Über die Raster", isExpanded: $rasterOffen) {
            RasterInfo().padding(.top, 8)
        }
    }
}

private extension View {
    func zeigerHand() -> some View {
        onHover { ueber in
            if ueber { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}
