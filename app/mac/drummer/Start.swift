import AppKit
import SwiftUI

@main
enum Start {
    static func main() {
        let a = CommandLine.arguments
        if a.count > 1 && a[1] == Kommandozeile.erkennung {
            exit(Kommandozeile.laufen(Array(a.dropFirst(2))))
        }
        #if DEBUG
        let foto = ProcessInfo.processInfo.environment["RISO_FENSTERFOTO"] != nil
        #else
        let foto = false
        #endif
        Protokoll.shared.einrichten(ziel: foto ? .keins : .ordner(Protokoll.standardOrdner), osLog: !foto, anzeige: true)
        Protokoll.beiNeuem = { ProtokollStand.shared.zaehler += 1 }
        Protokoll.shared.umgebung("drummer gestartet")
        DrummerApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let modell = AppModell()
    private var fenster: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ProtokollFenster.druckLaeuft = { [weak self] in self?.modell.sendezustand.laeuft ?? false }
        Erscheinung.gewaehlt.anwenden()
        fensterZeigen()
        if let pfad = CommandLine.arguments.dropFirst().first(where: { $0.lowercased().hasSuffix(".pdf") }) {
            modell.oeffnen(URL(fileURLWithPath: pfad))
        }
        #if DEBUG
        if ProcessInfo.processInfo.environment["RISO_FENSTERFOTO"] != nil {
            fensterfotoPlanen()
            return
        }
        #endif
        Versionspruefung.shared.beimStart()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        fensterZeigen()
        let vorlagen = urls.filter { $0.pathExtension.lowercased() == "drummer" }
        vorlagen.forEach { modell.vorlagenImportieren($0) }
        let pdfs = urls.filter { !vorlagen.contains($0) }
        if let url = pdfs.first(where: { $0.pathExtension.lowercased() == "pdf" }) ?? pdfs.first {
            modell.oeffnen(url)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { fensterZeigen() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        Protokoll.shared.schreib(.app, "drummer beendet")
    }

    func fensterZeigen() {
        if fenster == nil {
            let inhalt = NSHostingController(rootView: Hauptfenster().environment(modell))
            inhalt.sceneBridgingOptions = [.toolbars, .title]
            let f = NSWindow(contentViewController: inhalt)
            f.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            f.setContentSize(NSSize(width: 1240, height: 840))
            f.minSize = NSSize(width: 900, height: 600)
            f.toolbarStyle = .unified
            f.isReleasedWhenClosed = false
            f.setFrameAutosaveName("Hauptfenster")
            if !f.setFrameUsingName("Hauptfenster") { f.center() }
            if let platz = (f.screen ?? NSScreen.main)?.visibleFrame {
                var r = f.frame
                r.size.width = min(r.width, platz.width)
                r.size.height = min(r.height, platz.height)
                r.origin.x = min(max(r.minX, platz.minX), platz.maxX - r.width)
                r.origin.y = min(max(r.minY, platz.minY), platz.maxY - r.height)
                if r != f.frame { f.setFrame(r, display: false) }
            }
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    #if DEBUG
    private func fensterfotoPlanen() {
        let umgebung = ProcessInfo.processInfo.environment
        guard let ziel = umgebung["RISO_FENSTERFOTO"] else { return }
        Einstellungssatz.nurImSpeicher = true
        Verlauf.shared.nurImSpeicher = umgebung["RISO_VERLAUF_ORDNER"] == nil
        modell.eigeneVorlagen = []
        Versionspruefung.shared.fuerFoto()
        if !CommandLine.arguments.contains("-vorschauZulauf") { modell.druckansichtFuerFoto() }
        modell.einfach = false
        let sek = Double(umgebung["RISO_FENSTERFOTO_SEK"] ?? "") ?? 4
        if umgebung["RISO_DUNKEL"] == "1" { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if let b = umgebung["RISO_FENSTER_BREITE"].flatMap(Double.init),
           let h = umgebung["RISO_FENSTER_HOEHE"].flatMap(Double.init) {
            fenster?.setContentSize(NSSize(width: b, height: h))
        }
        let aktionen = (umgebung["RISO_FENSTERFOTO_AKTION"] ?? "").split(separator: ",")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let m = self?.modell else { return }
            for a in aktionen {
                switch a {
                case "einfach": m.einfach = true
                case "ohnet1":
                    if let s = m.stellen.first, let s, m.auswahl.count > 1 {
                        m.auswahlSetzen(m.auswahl.subtracting([s]))
                    }
                case "cmdklick3":
                    m.auswahlSetzen(m.auswahl.union([3]))
                    m.seiteAngeklickt(3)
                case "koernig": m.vorlageWaehlen(.fotoGekoernt)
                case "textlinie": m.vorlageWaehlen(.textLinie)
                case "fein": m.raster.form = .superzelle; m.raster.lpi = 106
                case "smiley": m.raster.form = .smiley
                case "smileygrob": m.raster.smiley = .grob
                case "xm": m.raster.form = .xm
                case "atkinson3": m.raster.halbton = .gekoernt; m.raster.verfahren = .atkinson; m.raster.korn = 3
                case "stucki4": m.raster.halbton = .gekoernt; m.raster.verfahren = .stucki; m.raster.korn = 4
                case "diffzulauf": m.raster.halbton = .gekoernt; m.raster.verfahren = .zulauf; m.raster.zeichnung = 50
                case "blaurauschen": m.raster.halbton = .gekoernt; m.raster.verfahren = .blaurauschen
                case "details": UserDefaults.standard.set(true, forKey: "detailsOffen")
                case "a3": m.layout.formatPPD = "RA3"
                case "drehen90": m.layout.automatischDrehen = false; m.layout.drehung = 90
                case "versatz": m.layout.versatzX = 20; m.layout.versatzY = 30
                case "nutzen4":
                    m.layout.nutzen = Nutzen(spalten: 2, reihen: 2, abstand: 4, schnittmarken: true)
                case "nutzen2": m.layout.nutzen.spalten = 2
                case "vorlagen":
                    m.eigeneVorlagen = [
                        m.vorlageAusAktuellem(name: "Zine-Text", raster: true, blatt: true, druck: false),
                        Einstellungssatz(name: "Foto fein", raster: Rasterwahl(lpi: 106)),
                        Einstellungssatz(name: "Flyer körnig", raster: Vorlage.fotoGekoernt.raster,
                                         druck: Druckwahl(dichte: 4, ablauf: .pauseVorDruck)),
                    ]
                case "vorlagegeaendert":
                    m.zuletztGewaehlt = m.eigeneVorlagen.first?.id
                    m.raster.lpi = 43
                case "jeseite": UserDefaults.standard.set(true, forKey: "jeSeiteOffen")
                case "geraetauto": m.geraetewahl = .automatisch
                case "geraetez5": m.geraetewahl = .fest(.ez5)
                case "geraetsf9": m.geraetewahl = .fest(.sf9)
                case "geraetmz7": m.geraetewahl = .fest(.mz7)
                case "kuvert": m.layout.formatPPD = "REnvC5"
                case "a4": m.layout.formatPPD = "RA4"
                case "a4quer": m.layout.formatPPD = "RA4_landscape"
                case "frei": m.layout.formatPPD = "Custom.200x300mm"
                case "a5": m.layout.formatPPD = "RA5"
                case "nurverkleinern": m.layout.skalierung = .nurVerkleinern
                case "einpassen": m.layout.skalierung = .einpassen
                case "prozent": m.layout.skalierung = .prozent(70)
                case "nichtdrehen": m.layout.automatischDrehen = false; m.layout.drehung = 0
                case "kopf180": m.druck.drehen180 = true
                case "positionoffen": UserDefaults.standard.set(true, forKey: "positionOffen")
                case "trommel2": m.trommelwahl.trommel = 2
                case "zweifarbig": m.druck.zweifarbig = true
                case "vorschaufarbig": m.zweifarbvorschau = .farbig
                case "vorschautrommel": m.zweifarbvorschau = .schwarzweiss
                case "vorschaueiner": m.vorschauEinMaster = true
                case "vorschaut2": m.vorschauTrommel(2); m.vorschauEinMaster = true
                case "seite3": m.aktuelleSeite = 3
                case "auswahl":
                    m.auswahlSetzen([2, 3, 4])
                    m.seiteAngeklickt(4)
                case "haekchenweg": m.haekchenSetzen(m.aktuelleSeite, false)
                case "ohne5": m.haekchenSetzen(5, false)
                case "gesendet": if let url = m.url { m.gesendetEintragen([1, 2], url: url) }
                case "filter": m.gesendeteAusgrauen = true
                case "leistefokus":
                    func tabelle(_ v: NSView) -> NSTableView? {
                        if let t = v as? NSTableView { return t }
                        return v.subviews.lazy.compactMap(tabelle).first
                    }
                    if let f = self?.fenster, let inhalt = f.contentView, let t = tabelle(inhalt) {
                        f.makeFirstResponder(t)
                    }
                case "inksblaugelb":
                    m.inks = InkListe(angehakt: ["black", "red", "blue", "yellow", "fluopink"])
                    m.trommelwahl.ink1 = "blue"
                    m.trommelwahl.ink2 = "fluopink"
                case "winkel2": m.raster.winkel2 = 75
                case "dichte2": m.druck.dichte = 3; m.druck.dichte2 = 4
                case "inks":
                    m.inks = InkListe(angehakt: ["black", "red", "blue", "fluopink", "teal", "yellow", Ink.eigenID])
                    m.trommelwahl.ink1 = "blue"
                    m.trommelwahl.ink2 = "fluopink"
                case "inksreiter": EinstellungenFenster.reiterAmAnfang = "inks"
                case "inkbearbeiten": EinstellungenFenster.inkBearbeitenAmAnfang = true
                case "experimentellreiter": EinstellungenFenster.reiterAmAnfang = "experimentell"
                case "gruppe": m.druckansichtAn = true
                case "gruppeaus": m.druckansichtAn = false
                case "zulauf35": var r = m.raster; r.zulauf = 35; m.rasterVonHand(r)
                case "korn2": var r = m.raster; r.korn = 2; m.rasterVonHand(r)
                case "druckansicht": m.druckansichtAn = true; m.vorschauansicht = .druck
                case "gemessen40": m.druckansichtAn = true; m.zulaufGemessen = 40
                case "gemessen32": m.druckansichtAn = true; m.zulaufGemessen = 32
                case "probeblatt": m.druckansichtAn = true; m.probeblattOeffnen()
                case "probeblattlinks": m.probeblatt?.mitte = CGPoint(x: 90, y: 90)
                case "probefeld6": m.probeblatt?.offen = 5
                case "probefeld6korn1": m.probeblatt?.offen = 5; m.probeblatt?.felder[5].korn = 1
                case "probeblattgedruckt":
                    m.druckansichtAn = true
                    m.probeblattMerken(LetztesProbeblatt(zeit: Date(), geraet: m.profil.name,
                                                         spalten: m.probeblattAnordnung?.spalten ?? 2,
                                                         felder: Probeblatt.vorbelegt(aktuell: m.rechenRaster)))
                case "probefeld5waehlen":
                    if let r = m.letztesProbeblatt?.felder[4] { m.rasterUebernehmen(r) }
                case "probeblattohneusb": if umgebung["RISO_USB_AUS"] == "1" { m.probeblattDrucken() }
                case "allgemeinreiter": EinstellungenFenster.reiterAmAnfang = "allgemein"
                case "formatereiter": EinstellungenFenster.reiterAmAnfang = "formate"
                case "ueberreiter": EinstellungenFenster.reiterAmAnfang = "ueber"
                case let a where a == "rasterinfo" || a.hasPrefix("rasterinfo="):
                    RasterInfoAnsicht.fotoEintrag = Int(a.dropFirst("rasterinfo=".count))
                    RasterInfoFenster.zeigen(m)
                    if let b = umgebung["RISO_FENSTER_BREITE"].flatMap(Double.init),
                       let h = umgebung["RISO_FENSTER_HOEHE"].flatMap(Double.init) {
                        RasterInfoFenster.setzeGroesse(NSSize(width: b, height: h))
                    }
                case "lizenzen": UeberReiter.lizenzenOffenAmAnfang = true
                case "formateaus": m.formateAus = ["ra3", "rb4", "rlegal", "rletter", "rtabloid", "rfoolscap"]
                case "inkvorgabe":
                    m.inks = InkListe()
                    m.trommelwahl = Trommelwahl()
                case "eigeneinks":
                    let gold = m.inks.eigeneHinzufuegen(name: "Gold", farbe: 0xC9A13B)
                    m.inks.eigeneHinzufuegen(name: "Neon Mint", farbe: 0x3EE6B0)
                    m.trommelwahl.ink1 = gold
                case "verlauf":
                    Verlauf.shared.testdatenSetzen()
                    VerlaufFenster.zeigen()
                    if let b = umgebung["RISO_FENSTER_BREITE"].flatMap(Double.init),
                       let h = umgebung["RISO_FENSTER_HOEHE"].flatMap(Double.init) {
                        VerlaufFenster.setzeGroesse(NSSize(width: b, height: h))
                    }
                case "verlaufleer": VerlaufFenster.zeigen()
                case "verlaufoffen": VerlaufAnsicht.alleOffen = true
                case "verlaufknopf": VerlaufKnopf.immer = true
                case "verlaufeintrag":
                    Verlauf.shared.eintragen(master: Verlauf.master(seiten: 3, zweifarbig: true), geraet: "MZ 7")
                    Verlauf.shared.eintragen(master: 1, blatt: .testseite, geraet: "MZ 7")
                    Verlauf.shared.eintragen(master: 1, blatt: .probeblatt, geraet: "MZ 7")
                    Verlauf.shared.eintragen(master: 1, blatt: .messblatt, geraet: "MZ 7")
                case "protokoll":
                    ProtokollFenster.zeigen()
                    if let b = umgebung["RISO_FENSTER_BREITE"].flatMap(Double.init),
                       let h = umgebung["RISO_FENSTER_HOEHE"].flatMap(Double.init) {
                        ProtokollFenster.setzeGroesse(NSSize(width: b, height: h))
                    }
                case "auftrag":
                    if let doc = m.dokument, let f = m.format, let url = m.url,
                       let auftrag = m.auftragBauen(dokument: doc, format: f, url: url) {
                        let ziel = umgebung["RISO_FOTO_STROM"].map { URL(fileURLWithPath: $0) }
                        Task {
                            let e = try? await Rechenwerk.rechnen { try auftrag.strom(protokoll: true) }
                            if let e, let ziel { try? e.strom.write(to: ziel) }
                        }
                    }
                case "gesendetpause": m.fotoGesendet(.pauseVorDruck)
                case "neueversion": Versionspruefung.shared.fotoSetzen("9.9")
                case "bannerweg": Versionspruefung.shared.wegklicken()
                case "versionsuchen": Versionspruefung.shared.fotoSuchen()
                case "masterhilfe": break
                case "druckenohneusb":
                    if umgebung["RISO_USB_AUS"] == "1" { m.druckenStarten() }
                case "einstellungen":
                    if let app = NSApp.mainMenu?.items.first?.submenu,
                       let i = app.items.firstIndex(where: { $0.keyEquivalent == "," }) {
                        app.performActionForItem(at: i)
                    }
                case "allesueberdrucken": m.allesUeberdrucken = true
                case "farbenzuordnen": FarbenZuordnenFenster.zeigen(m)
                case let a where a.hasPrefix("farbe="):
                    let name = String(a.dropFirst(6))
                    Task { @MainActor in
                        for _ in 0..<100 where m.farbanalyse == nil { try? await Task.sleep(for: .milliseconds(200)) }
                        m.farbzuordnung.farbe = .schmuck(name)
                    }
                default: break
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + sek) { [weak self] in
            let andere = NSApp.windows.first { $0 !== self?.fenster && $0.isVisible && $0.frame.width > 200
                && $0.styleMask.contains(.titled) }
            guard let f = andere ?? self?.fenster,
                  let bild = CGWindowListCreateImage(.null, .optionIncludingWindow,
                                                     CGWindowID(f.windowNumber), [.boundsIgnoreFraming])
                      ?? Self.gezeichnet(f)
            else { exit(1) }
            let platz = (f.screen ?? NSScreen.main)?.visibleFrame ?? .zero
            FileHandle.standardError.write(Data(("Fenster \(Int(f.frame.width)) × \(Int(f.frame.height)) bei "
                + "\(Int(f.frame.minX)), \(Int(f.frame.minY)); sichtbar \(Int(platz.width)) × \(Int(platz.height)) bei "
                + "\(Int(platz.minX)), \(Int(platz.minY))\n").utf8))
            if let app = NSApp.mainMenu?.items.first?.submenu { app.delegate?.menuNeedsUpdate?(app) }
            let menue = NSApp.mainMenu?.items.first?.submenu?.items.filter { !$0.isSeparatorItem }.map(\.title) ?? []
            FileHandle.standardError.write(Data("App-Menü: \(menue.joined(separator: " | "))\n".utf8))
            let rep = NSBitmapImageRep(cgImage: Self.mitPopovern(bild, fenster: f) ?? bild)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ziel))
            exit(0)
        }
    }

    private static func gezeichnet(_ f: NSWindow) -> CGImage? {
        guard let v = f.contentView?.superview ?? f.contentView,
              let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
        v.cacheDisplay(in: v.bounds, to: rep)
        return rep.cgImage
    }

    private static func mitPopovern(_ bild: CGImage, fenster f: NSWindow) -> CGImage? {
        let popover = NSApp.windows.filter { $0.isVisible && $0 !== f && String(describing: type(of: $0)).contains("Popover") }
        guard !popover.isEmpty else { return nil }
        let skala = CGFloat(bild.width) / f.frame.width
        guard let ctx = CGContext(data: nil, width: bild.width, height: bild.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(bild, in: CGRect(x: 0, y: 0, width: bild.width, height: bild.height))
        for p in popover {
            guard let pb = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(p.windowNumber),
                                                   [.boundsIgnoreFraming]) else { continue }
            let r = CGRect(x: (p.frame.minX - f.frame.minX) * skala, y: (p.frame.minY - f.frame.minY) * skala,
                           width: p.frame.width * skala, height: p.frame.height * skala)
            ctx.draw(pb, in: r)
        }
        return ctx.makeImage()
    }
    #endif
}

struct DrummerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
            .commands {
                CommandGroup(after: .appInfo) {
                    if let v = Versionspruefung.shared.neue {
                        Button("Neue Version \(v) laden …") { NSWorkspace.shared.open(Versionspruefung.download) }
                    }
                }
                CommandGroup(replacing: .appSettings) {
                    Button("Einstellungen …") { EinstellungenFenster.zeigen(delegate.modell) }
                        .keyboardShortcut(",")
                }
                CommandGroup(replacing: .newItem) {
                    Button("PDF öffnen …") { delegate.fensterZeigen(); delegate.modell.pdfWaehlen() }
                        .keyboardShortcut("o")
                }
                CommandGroup(after: .importExport) {
                    Button("Vorlagen importieren …") { delegate.fensterZeigen(); delegate.modell.vorlagenImportierenWaehlen() }
                    Button("Alle Vorlagen exportieren …") { delegate.modell.vorlagenExportieren(delegate.modell.eigeneVorlagen) }
                        .disabled(delegate.modell.eigeneVorlagen.isEmpty)
                }
                CommandGroup(replacing: .printItem) {
                    Button("Drucken") { delegate.modell.druckenStarten() }
                        .keyboardShortcut("p")
                        .disabled(!delegate.modell.kannDrucken)
                }
                CommandGroup(after: .sidebar) {
                    Toggle("Erweiterter Modus", isOn: Binding(get: { !delegate.modell.einfach },
                                                              set: { delegate.modell.einfach = !$0 }))
                        .keyboardShortcut("+")
                }
                CommandGroup(replacing: .windowList) {
                    Button("drummer") { delegate.fensterZeigen() }
                        .keyboardShortcut("1")
                }
                CommandGroup(replacing: .help) {
                    Button("Protokoll") { ProtokollFenster.zeigen() }
                        .keyboardShortcut("l", modifiers: [.command, .option])
                    Button("Fehlerbericht sichern …") { Fehlerbericht.sichern() }
                }
            }
    }
}
