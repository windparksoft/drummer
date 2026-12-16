import SwiftUI
import UniformTypeIdentifiers

struct EinstellungenFenster: View {
    private static var fenster: NSWindow?
    private static let wache = Bildschirmwache()

    static var reiterAmAnfang = "allgemein"
    static var inkBearbeitenAmAnfang = false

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
            wache.platzMessen(f)
            inhalt.view.layoutSubtreeIfNeeded()
            let groesse = inhalt.view.fittingSize
            if groesse.width > 0, groesse.height > 0 { f.setContentSize(groesse) }
            f.center()
            UserDefaults.standard.removeObject(forKey: "NSWindow Frame Einstellungen")
            UserDefaults.standard.removeObject(forKey: "einstellungenReiter")
            wache.oben = f.frame.maxY
            wache.platzMessen(f)
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private final class Bildschirmwache: NSObject, NSWindowDelegate {
        var oben: CGFloat?

        func platzMessen(_ f: NSWindow) {
            func flaeche(_ s: NSScreen) -> CGFloat {
                let r = s.frame.intersection(f.frame)
                return r.isNull ? 0 : r.width * r.height
            }
            let s = f.screen ?? NSScreen.screens.max { flaeche($0) < flaeche($1) }
            if let h = s?.visibleFrame.height { Platz.shared.hoehe = h }
        }

        func windowDidChangeScreen(_ n: Notification) {
            if let f = n.object as? NSWindow { platzMessen(f) }
        }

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

    @Observable
    final class Platz {
        static let shared = Platz()
        var hoehe: CGFloat = 800
    }

    static let breite: CGFloat = 580
    static let wpKante: CGFloat = 130
    static let feldbreite: CGFloat = 280

    var body: some View {
        EinstellungenInhalt().oberflaeche()
    }
}

private struct EinstellungenInhalt: View {
    @State private var reiter = EinstellungenFenster.reiterAmAnfang
    @Environment(\.wp) private var f
    private static let alle = ["allgemein", "formate", "inks", "ueber"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                WPAmpel()
                Text("Einstellungen")
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, fensterEcke - WPAmpel.durchmesser / 2)
            .frame(height: 2 * fensterEcke)
            .background { f.papier.modifier(FensterZiehen()) }
            WPSegment(auswahl: $reiter, optionen: [
                WPOption("allgemein", "Allgemein"),
                WPOption("formate", "Formate"),
                WPOption("inks", "Inks"),
                WPOption("ueber", "Über"),
            ], breite: nil)
            .onChange(of: reiter, initial: true) {
                if !Self.alle.contains(reiter) { reiter = "allgemein" }
            }
            .padding(EdgeInsets(top: 0, leading: 16, bottom: 16, trailing: 16))
            WPLinie(farbe: f.linie)
            switch reiter {
            case "formate": FormateReiter()
            case "inks": InkReiter()
            case "ueber": UeberReiter()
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
        ScrollViewReader { leser in
            ScrollView(.vertical) {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inhaltHoehe = $0 }
                    .id("inhalt")
            }
            .frame(height: inhaltHoehe.map { min($0, Self.hoehe) })
            #if DEBUG
            .onChange(of: inhaltHoehe) {
                guard ProcessInfo.processInfo.environment["RISO_LEISTE_UNTEN"] != nil else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { leser.scrollTo("inhalt", anchor: .bottom) }
            }
            #endif
        }
    }

    static var hoehe: CGFloat {
        max(300, EinstellungenFenster.Platz.shared.hoehe - fensterrand)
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
    @AppStorage(Versionspruefung.schluessel) private var versionSuchen = false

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
                BlattKnopf("Testseite", "Testseite drucken (DIN A3)", art: .testseite) { m.testseiteDrucken() }
                    .help("Druckt alle Raster und Körnungen auf DIN A3 mit den aktuellen Druckeinstellungen.")
            }
            Abschnitt("Vorschau") {
                LabeledContent("Zweifarbig zeigen") {
                    WPMenue(text: m.zweifarbvorschau.name, breite: EinstellungenFenster.feldbreite) {
                        WPEintrag.wahl($m.zweifarbvorschau, Zweifarbvorschau.allCases.map { ($0, $0.name) })
                    }
                }
            } fuss: {
                Fusstext("Für den Zweifarbendruck am MZ. In den Ink-Farben: beide Master übereinander, die Farben angenähert. Schwarz-weiß: beide Master schwarz übereinander, unter der Vorschau auch einer allein.")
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
            Abschnitt("Neue Versionen") {
                Toggle("Beim Start nach einer neuen Version suchen", isOn: $versionSuchen)
                    .anDerKante()
                    .onChange(of: versionSuchen) { _, an in Versionspruefung.shared.umgeschaltet(an) }
            } fuss: {
                Fusstext("Fragt GitHub nach der neuesten Version von drummer. Sonst geht drummer nie ins Netz.")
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
            ExperimentellAbschnitt()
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

private struct ExperimentellAbschnitt: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View {
        @Bindable var m = m
        Abschnitt("Experimentell") {
            Toggle("Druckansicht und Probeblatt", isOn: $m.druckansichtAn)
                .anDerKante()
            if m.druckansichtAn {
                BlattKnopf("Messblatt", "Messblatt drucken (DIN A3)", art: .messblatt) { m.messblattDrucken() }
                    .help("Druckt dreizehn Felder von 10 bis 70 µm. Wo die Grenze im Feld verschwindet, steht der Farbzulauf.")
                LabeledContent("Farbzulauf \(m.profil.name)") {
                    HStack(spacing: 8) {
                        Zahlenfeld(ganz: Binding(get: { m.zulaufGemessen ?? Druckansicht.geschaetzt },
                                                 set: { m.zulaufGemessen = $0 }),
                                   bereich: Druckansicht.messbereich, einheit: "µm")
                            .frame(width: 150)
                        Button("Zurück auf \(Druckansicht.geschaetzt) µm") { m.zulaufGemessen = nil }
                            .disabled(m.zulaufGemessen == nil)
                            .help("Verwirft den Messwert dieses Geräts; es gilt wieder der geschätzte Wert.")
                    }
                }
                Text(m.zulaufGemessen == nil ? "Geschätzt, noch nicht gemessen" : "Gemessen")
                    .font(.system(size: 11))
                    .foregroundStyle(wp.leise)
                    .anDerKante()
            }
        } fuss: {
            Fusstext(m.druckansichtAn
                     ? "Unter der Vorschau schaltet „Master | Druck“ um: die Punkte auf dem Master oder ungefähr der Druck, jeder Punkt um den Farbzulauf gewachsen. Im erweiterten Modus steht unter „Raster“ das Probeblatt. Der gemessene Farbzulauf ist die Vorgabe in den Raster-Details."
                     : "Zeigt die Vorschau auf Wunsch so, wie der Druck ungefähr aussieht, druckt einen Ausschnitt der Seite mit sechs Rastern nebeneinander und misst, wie weit die Farbe ins Papier läuft.")
        }
    }
}

private struct BlattKnopf: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    let bezeichnung: LocalizedStringKey
    let titel: LocalizedStringKey
    let art: Sonderblatt.Art
    let drucken: () -> Void

    init(_ bezeichnung: LocalizedStringKey, _ titel: LocalizedStringKey, art: Sonderblatt.Art,
         drucken: @escaping () -> Void) {
        self.bezeichnung = bezeichnung
        self.titel = titel
        self.art = art
        self.drucken = drucken
    }

    var body: some View {
        LabeledContent(bezeichnung) {
            HStack(spacing: 8) {
                Button(titel) { drucken() }
                    .disabled(!m.kannTestseite)
                if let z = zustand {
                    Text(z)
                        .font(.system(size: 11))
                        .foregroundStyle(wp.leise)
                }
            }
        }
    }

    private var zustand: String? {
        switch m.sendezustand {
        case .blatt(let a, _, _): a == art ? String(localized: "Rechne …") : nil
        case .verbinden, .senden: String(localized: "Sende …")
        default: m.risoDa ? nil : String(localized: "Kein Riso am USB")
        }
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
    @State private var exportFehler: String?
    @FocusState private var fokus: String?

    private let spalten = [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading),
                           GridItem(.flexible(), alignment: .leading)]

    var body: some View {
        @Bindable var m = m
        Blaetter {
            Abschnitt("Inks") {
                VStack(alignment: .leading, spacing: 6) {
                    LazyVGrid(columns: spalten, alignment: .leading, spacing: 6) {
                        ForEach(Ink.standard) { ink in
                            haken(ink) { Text(verbatim: ink.name) }
                        }
                    }
                    ForEach(m.inks.eigene) { ink in
                        EigeneInkZeile(id: ink.id, name: ink.name, farbe: ink.farbe, fokus: $fokus)
                    }
                    haken(Ink.custom) { Text(verbatim: Ink.custom.name) }
                }
                Button { hinzufuegen() } label: {
                    Text(verbatim: "+").frame(width: 10)
                }
                .help("Eigene Ink hinzufügen")
                .accessibilityLabel(Text("Eigene Ink hinzufügen"))
                Button("Als Farbfelder sichern …") { fokus = nil; exportieren() }
                    .padding(.top, 4)
                    .disabled(ASE.inks(m.inks.zurWahl).isEmpty)
                    .help("Die angehakten Inks als Schmuckfarben (ASE), für Illustrator, InDesign und Affinity")
            }
            .background(Color.clear.contentShape(Rectangle()).onTapGesture { fokus = nil })
        }
        .onAppear {
            guard EinstellungenFenster.inkBearbeitenAmAnfang, let id = m.inks.eigene.first?.id else { return }
            DispatchQueue.main.async { fokus = id }
        }
        .alert("Farbfelder nicht gesichert", isPresented: Binding(get: { exportFehler != nil },
                                                                  set: { if !$0 { exportFehler = nil } })) {
            Button("OK") { exportFehler = nil }
        } message: {
            Text(verbatim: exportFehler ?? "")
        }
    }

    private func hinzufuegen() {
        let id = m.inks.eigeneHinzufuegen(name: String(localized: "Neue Ink"), farbe: 0x808080)
        DispatchQueue.main.async { fokus = id }
    }

    private func exportieren() {
        let p = NSSavePanel()
        p.allowedContentTypes = [UTType(filenameExtension: "ase") ?? .data]
        p.nameFieldStringValue = ASE.dateiname
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try ASE.daten(m.inks.zurWahl).write(to: url, options: .atomic)
            Protokoll.shared.schreib(.app, "Inks als ASE gesichert: \(ASE.inks(m.inks.zurWahl).map(\.name).joined(separator: ", "))")
        } catch {
            exportFehler = error.localizedDescription
        }
    }

    private func haken<L: View>(_ ink: Ink, @ViewBuilder name: () -> L) -> some View {
        let an = m.inks.angehakt.contains(ink.id)
        return Toggle(isOn: Binding(get: { an }, set: { fokus = nil; m.inks.haken(ink.id, an: $0) })) {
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

private struct EigeneInkZeile: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    let id: String
    @State private var name: String
    @State private var farbe: UInt32
    var fokus: FocusState<String?>.Binding

    init(id: String, name: String, farbe: UInt32, fokus: FocusState<String?>.Binding) {
        self.id = id
        _name = State(initialValue: name)
        _farbe = State(initialValue: farbe)
        self.fokus = fokus
    }

    private var bearbeitet: Bool { fokus.wrappedValue == id }

    var body: some View {
        let an = m.inks.angehakt.contains(id)
        HStack(spacing: 8) {
            Toggle(isOn: Binding(get: { an }, set: { fokus.wrappedValue = nil; m.inks.haken(id, an: $0) })) {
                EmptyView()
            }
            .hakenStil()
            .disabled(an && m.inks.angehakt.count == 1)
            .accessibilityLabel(Text(verbatim: name))
            .help(String(localized: "Farbcode \(Ink.custom.code), Farbwert \(Ink.eigene(id: id, name: name, farbe: farbe).hex)"))
            Button {
                fokus.wrappedValue = nil
                Farbfenster.shared.oeffnen(id, farbe) { farbe = $0 }
            } label: {
                Image(nsImage: Inkmuster.bild(Ink.eigene(id: id, name: name, farbe: farbe), eckig: true))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -6)
            .padding(.trailing, -9)
            .help("Farbe für die Vorschau")
            .accessibilityLabel(Text("Farbe für die Vorschau"))
            HStack(spacing: 2) {
                namensfeld
                Button { loeschen() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(wp.leise)
                        .frame(width: 14, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Löschen")
                .accessibilityLabel(Text("Löschen"))
            }
        }
        .frame(minHeight: 24)
        .contextMenu {
            Button("Löschen") { loeschen() }
        }
        .onChange(of: fokus.wrappedValue) { alt, neu in
            if alt == id, neu != id { beenden() }
        }
        .task(id: farbe) {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { farbeUebernehmen() }
        }
        .onDisappear {
            beenden()
            farbeUebernehmen()
            Farbfenster.shared.loslassen(id)
        }
    }

    private var namensfeld: some View {
        Text(verbatim: name.isEmpty ? String(localized: "Name") : name)
            .lineLimit(1)
            .padding(.trailing, 3)
            .fixedSize()
            .hidden()
            .overlay(alignment: .leading) {
                TextField("Name", text: $name)
                    .textFieldStyle(.plain)
                    .labelsHidden()
                    .focused(fokus, equals: id)
                    .onSubmit { fokus.wrappedValue = nil }
                    .onExitCommand {
                        name = m.inks.ink(id: id)?.name ?? name
                        fokus.wrappedValue = nil
                    }
            }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(bearbeitet ? (fehler == nil ? wp.tinte : wp.warnung) : .clear)
                .frame(height: 1)
                .offset(y: 3)
        }
        .help(bearbeitet ? (fehler ?? "") : "")
    }

    private var fehler: String? {
        if Ink.vergleichsname(name).isEmpty { return String(localized: "Name fehlt") }
        if !m.inks.nameFrei(name, ohne: id) { return String(localized: "Name schon vergeben") }
        return nil
    }

    private func beenden() {
        guard let ink = m.inks.ink(id: id) else { return }
        let n = name.trimmingCharacters(in: .whitespaces)
        if fehler == nil {
            name = n
            if ink.name != n { m.inks.eigeneAendern(id, name: n) }
        } else {
            name = ink.name
        }
    }

    private func loeschen() {
        if bearbeitet { fokus.wrappedValue = nil }
        Farbfenster.shared.loslassen(id)
        m.inks.eigeneEntfernen(id)
    }

    private func farbeUebernehmen() {
        guard let ink = m.inks.ink(id: id), ink.farbe != farbe else { return }
        m.inks.eigeneAendern(id, farbe: farbe)
    }
}

@MainActor
private final class Farbfenster: NSObject {
    static let shared = Farbfenster()
    private var aendern: ((UInt32) -> Void)?

    private var inkID: String?

    func oeffnen(_ id: String, _ farbe: UInt32, aendern: @escaping (UInt32) -> Void) {
        let p = NSColorPanel.shared
        self.aendern = nil
        p.showsAlpha = false
        p.color = NSColor(srgbRed: CGFloat((farbe >> 16) & 0xff) / 255, green: CGFloat((farbe >> 8) & 0xff) / 255,
                          blue: CGFloat(farbe & 0xff) / 255, alpha: 1)
        p.setTarget(self)
        p.setAction(#selector(geaendert(_:)))
        p.isContinuous = true
        self.aendern = aendern
        inkID = id
        p.orderFront(nil)
    }

    func loslassen(_ id: String) {
        guard inkID == id else { return }
        aendern = nil
        inkID = nil
    }

    @objc private func geaendert(_ p: NSColorPanel) {
        guard let s = p.color.usingColorSpace(.sRGB) else { return }
        func teil(_ v: CGFloat) -> UInt32 { UInt32((min(1, max(0, v)) * 255).rounded()) }
        aendern?(teil(s.redComponent) << 16 | teil(s.greenComponent) << 8 | teil(s.blueComponent))
    }
}

struct UeberReiter: View {
    @Environment(\.wp) private var wp
    @State private var maus = false
    @State private var dankMaus = false
    @State private var lizenzenOffen = UeberReiter.lizenzenOffenAmAnfang

    static var lizenzenOffenAmAnfang = false

    private static let windpark = URL(string: "https://www.windparkbooks.de")!
    private static let github = URL(string: "https://github.com/windparksoft/drummer")!
    private static let skeuomorph = URL(string: "https://en.wikipedia.org/wiki/Skeuomorph")!

    private static let lizenzen: [(name: String, ziel: URL, lizenz: String)] = [
        ("drummer", URL(string: "https://github.com/windparksoft/drummer/blob/main/LICENSE")!, "GPL 3"),
        ("MuPDF \(String(cString: auszug_mupdf_version()))", URL(string: "https://mupdf.com")!, "AGPL 3"),
        ("FreeType", URL(string: "https://freetype.org")!, "FreeType License"),
        ("jbig2dec", URL(string: "https://jbig2dec.com")!, "AGPL 3"),
        ("Little CMS", URL(string: "https://www.littlecms.com")!, "MIT"),
        ("libjpeg", URL(string: "https://ijg.org")!, "IJG"),
        ("OpenJPEG", URL(string: "https://www.openjpeg.org")!, "BSD 2"),
        ("zlib", URL(string: "https://zlib.net")!, "zlib License"),
        ("URW++", URL(string: "https://github.com/ArtifexSoftware/urw-base35-fonts")!, "SIL OFL 1.1"),
    ]

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private var masterText: String {
        let verlauf = Verlauf.shared
        guard let erster = verlauf.eintraege.last?.zeit else { return "0" }
        let datum = Self.tagMonatJahr.string(from: erster)
        return "\(verlauf.summe) " + String(localized: "(seit \(datum))")
    }

    private static let tagMonatJahr: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "dd.MM.yyyy"
        return f
    }()

    private var kopf: some View {
        HStack(alignment: .center, spacing: 10) {
            Link(destination: Self.skeuomorph) {
                Image("UeberFoto")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 56, height: 56)
                    .overlay {
                        if !wp.dunkel {
                            Rectangle().strokeBorder(wp.linie, lineWidth: 1)
                        }
                    }
            }
            .buttonStyle(.plain)
            .zeigerHand()
            .help(Self.skeuomorph.absoluteString)
            .accessibilityLabel(Text(verbatim: "Skeuomorph"))
            VStack(alignment: .leading, spacing: 0) {
                name
                Text(verbatim: version)
                    .foregroundStyle(wp.leise)
                    .textSelection(.enabled)
            }
        }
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

    private func verweis(_ text: String, _ ziel: URL, hilfe: String? = nil) -> some View {
        Link(destination: ziel) {
            Text(verbatim: text).underline()
        }
        .buttonStyle(.plain)
        .foregroundStyle(wp.tinte)
        .zeigerHand()
        .help(hilfe ?? ziel.absoluteString)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            kopf
                .padding(.bottom, 2)
            zeile(Text("Entwicklung")) { verweis("windpark soft", Self.windpark) }
            zeile(Text("GitHub")) { verweis("windparksoft/drummer", Self.github) }
            zeile(dankMaus ? Text(verbatim: "ba-dum-tss") : Text("Dank an")) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: "Felix")
                        .onHover { dankMaus = $0 }
                        .help("für die sehr gute Namensidee")
                    Text(verbatim: ", Johannes")
                }
            }
            zeile("Master", masterText)
            lizenzAufklapper
            NurMitAlt {
                zeile(Text("Verlauf")) {
                    Button { VerlaufFenster.zeigen() } label: {
                        Text("Zeigen …").underline()
                    }
                    .buttonStyle(.plain)
                    .zeigerHand()
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 32, leading: 32, bottom: 40, trailing: 32))
        .frame(width: EinstellungenFenster.breite)
        .onAppear { Verlauf.shared.laden() }
        .hoechstensBildschirmhoch()
    }

    private var lizenzAufklapper: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                lizenzenOffen.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Lizenzen")
                        .foregroundStyle(lizenzenOffen ? wp.wahlText : wp.leise)
                    Spacer(minLength: 16)
                    Text(lizenzenOffen ? "Schließen" : "Zeigen")
                        .foregroundStyle(lizenzenOffen ? wp.wahlText : wp.tinte)
                }
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(lizenzenOffen ? wp.wahl : .clear)
                        .padding(EdgeInsets(top: -3, leading: -8, bottom: -3, trailing: -8))
                )
            }
            .buttonStyle(.plain)
            .zeigerHand()
            .accessibilityValue(lizenzenOffen ? Text("aufgeklappt") : Text("zugeklappt"))
            if lizenzenOffen {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Self.lizenzen, id: \.name) { l in
                        HStack(alignment: .firstTextBaseline) {
                            verweis(l.name, l.ziel)
                            Spacer(minLength: 16)
                            Text(verbatim: l.lizenz)
                                .foregroundStyle(wp.leise)
                        }
                    }
                    if let datei = Bundle.main.url(forResource: "Lizenzen", withExtension: "txt") {
                        HStack(alignment: .firstTextBaseline) {
                            Button { NSWorkspace.shared.open(datei) } label: {
                                Text("Lizenztexte").underline()
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(wp.tinte)
                            .zeigerHand()
                            .help("Alle Lizenztexte in einer Datei")
                            Spacer(minLength: 16)
                            Text("alle in einer Datei")
                                .foregroundStyle(wp.leise)
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.top, 3)
            }
        }
    }
}
