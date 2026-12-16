import AppKit
import SwiftUI

enum RasterInfoFenster {
    private static var fenster: NSWindow?

    static func zeigen(_ m: AppModell) {
        if fenster == nil {
            let f = wpFensterAnlegen(String(localized: "Über die Raster"),
                                     stil: [.closable, .miniaturizable, .resizable]) {
                RasterInfoAnsicht().environment(m).oberflaeche()
            }
            f.setContentSize(NSSize(width: 560, height: 680))
            f.minSize = NSSize(width: 420, height: 300)
            f.setFrameAutosaveName("UeberDieRaster")
            if !f.setFrameUsingName("UeberDieRaster") { f.center() }
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    static func setzeGroesse(_ g: NSSize) {
        fenster?.setFrameAutosaveName("")
        fenster?.setContentSize(g)
    }
}

struct RasterInfoAnsicht: View {
    @Environment(\.wp) private var wp

    static var fotoEintrag: Int?

    var body: some View {
        ScrollViewReader { leser in
            ScrollView(.vertical) {
                RasterInfo()
                    .padding(EdgeInsets(top: 24, leading: 28, bottom: 32, trailing: 28))
            }
            .onAppear {
                if let i = Self.fotoEintrag, RasterInfo.alle.indices.contains(i) {
                    leser.scrollTo(RasterInfo.alle[i], anchor: .top)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 300)
        .background(wp.papier)
    }
}

struct RasterInfo: View {
    @Environment(\.wp) private var wp
    @Environment(AppModell.self) private var m

    private struct Eintrag {
        let name: LocalizedStringKey
        let was: LocalizedStringKey
        let charakter: LocalizedStringKey
        let gutFuer: LocalizedStringKey
        let raster: Rasterwahl
    }

    private static func form(_ f: Rasterform) -> Rasterwahl {
        var r = Rasterwahl()
        r.form = f
        return r
    }

    private static func korn(_ v: Kornverfahren) -> Rasterwahl {
        var r = Rasterwahl()
        r.halbton = .gekoernt
        r.verfahren = v
        return r
    }

    private static let gerastert: [Eintrag] = [
        Eintrag(name: "Rasterpunkte",
                was: "Ein Punkt je Rasterzelle, wächst mit dem Tonwert.",
                charakter: "Ruhig, sichtbares Punktmuster; bei 106 lpi wenige Tonstufen.",
                gutFuer: "Fotos und Flächen klassisch, Zweifarbdruck.",
                raster: form(.punkt)),
        Eintrag(name: "Superzelle",
                was: "Mehrere Punkte je Zelle wachsen versetzt nacheinander.",
                charakter: "Bis 255 Tonstufen, Verläufe ohne Treppen.",
                gutFuer: "Verläufe, Himmel, Haut, besonders bei 106 lpi.",
                raster: form(.superzelle)),
        Eintrag(name: "XM (hybrid)",
                was: "Rasterpunkte; in Lichtern und Tiefen fehlen Punkte, statt zu schrumpfen.",
                charakter: "Keine Kleinstpunkte, zarte Lichter, offene Tiefen.",
                gutFuer: "Fotos mit hellen Lichtern und dunklen Schatten.",
                raster: form(.xm)),
        Eintrag(name: "Spekta (hybrid)",
                was: "Wie XM, die Punkte in Lichtern und Tiefen zufällig versetzt.",
                charakter: "Lichter körnig, Mitten ruhig, kein Gitter im Hellen.",
                gutFuer: "Fotos mit viel Hellem: Haut, Himmel, Nebel.",
                raster: form(.spekta)),
        Eintrag(name: "Smiley",
                was: "Die Punkte sind kleine, zufällig gedrehte Gesichter.",
                charakter: "Fun Fun Fun!",
                gutFuer: "For when you are having a good day.",
                raster: form(.smiley)),
    ]

    private static let gekoernt: [Eintrag] = [
        Eintrag(name: "Floyd-Steinberg (Standard)",
                was: "Gibt den Fehler jedes Punkts an vier Nachbarn weiter.",
                charakter: "Fein und scharf; im Hellen leichte Würmer.",
                gutFuer: "Fast alles, Fotos wie Text.",
                raster: korn(.floydSteinberg)),
        Eintrag(name: "Adaptives FS 3×3",
                was: "Floyd-Steinberg, das an Kanten nachschärft.",
                charakter: "Flächen wie Floyd-Steinberg, Kanten klarer, leichter Saum.",
                gutFuer: "Fotos mit Schrift, Zeichnungen, Bildschirmfotos.",
                raster: korn(.adaptiv)),
        Eintrag(name: "Atkinson",
                was: "Gibt nur drei Viertel des Fehlers weiter.",
                charakter: "Hart und offen: Lichter weiß, Tiefen schwarz.",
                gutFuer: "Grafik, kontrastreiche Motive, früher Mac-Look.",
                raster: korn(.atkinson)),
        Eintrag(name: "Blaues Rauschen",
                was: "Eine feste Maske verteilt die Körner möglichst gleichmäßig.",
                charakter: "Sehr ruhig, ohne Würmer und Richtung, etwas weich.",
                gutFuer: "Flächen, Verläufe, Zweifarbdruck.",
                raster: korn(.blaurauschen)),
        Eintrag(name: "Diffusion mit Zulauf",
                was: "Rechnet mit, wie die Farbe auf dem Papier zuläuft.",
                charakter: "Dunkle Stellen offen und scharf, helle etwas körniger.",
                gutFuer: "Dunkle und flache Fotos, Mauerwerk, Laub.",
                raster: korn(.zulauf)),
        Eintrag(name: "Jarvis-Judice-Ninke",
                was: "Verteilt den Fehler weit, auf zwölf Nachbarn.",
                charakter: "Weich und ruhig, etwas weniger scharf.",
                gutFuer: "Porträts, große ruhige Flächen.",
                raster: korn(.jarvisJudiceNinke)),
        Eintrag(name: "Riemersma",
                was: "Folgt einer Hilbert-Kurve und merkt sich 16 Fehler.",
                charakter: "Ohne Richtung, organisch, leicht wolkig.",
                gutFuer: "Texturen, Natur, künstlerische Wirkung.",
                raster: korn(.riemersma)),
        Eintrag(name: "Sierra",
                was: "Verteilt auf zehn Nachbarn.",
                charakter: "Ruhiger als Floyd-Steinberg, schärfer als Jarvis-Judice-Ninke.",
                gutFuer: "Fotos, wenn Floyd-Steinberg zu unruhig ist.",
                raster: korn(.sierra)),
        Eintrag(name: "Sierra-2-4A",
                was: "Die kleine Sierra: drei Nachbarn.",
                charakter: "Fein und scharf, manchmal leichte Streifen.",
                gutFuer: "Text, Strich, Grafik.",
                raster: korn(.sierraLite)),
        Eintrag(name: "Stucki",
                was: "Zwölf Nachbarn, die nahen stärker.",
                charakter: "Sauber und klar, ruhig und scharf.",
                gutFuer: "Grobes Korn (2–4 px), Fotos mit Details.",
                raster: korn(.stucki)),
    ]

    private static let flaechig = Eintrag(name: "Flächig",
            was: "Kein Raster: was nicht weiß ist, wird voll gedruckt.",
            charakter: "Satte Flächen, scharfe Kanten, keine Zwischentöne.",
            gutFuer: "Text, Strich, Logos, Vektorgrafik.",
            raster: Vorlage.flaechig.raster)

    static var alle: [Rasterwahl] { (gerastert + gekoernt + [flaechig]).map(\.raster) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Die Proben: Kugel und Verlauf von Weiß nach Schwarz, gerechnet wie für den Master und 8-fach vergrößert. Gerastert mit 71 lpi und 45°, gekörnt mit 1 px.")
                .foregroundStyle(wp.leise)
            gruppe("Gerastert", "Punkte auf festem Gitter, der Tonwert steckt in ihrer Größe. Rasterweite und Winkel sind wählbar.", Self.gerastert)
            gruppe("Gekörnt", "Verstreute Körner ohne Gitter, ihre Dichte ist der Tonwert. 1 px ist ein Gerätepixel, 2–4 px sind gröbere Körner, die sicherer stehen.", Self.gekoernt)
            gruppe("Flächig", nil, [Self.flaechig])
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func gruppe(_ titel: LocalizedStringKey, _ einleitung: LocalizedStringKey?, _ eintraege: [Eintrag]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(titel).font(.title3.weight(.semibold))
            if let einleitung {
                Text(einleitung)
                    .foregroundStyle(wp.leise)
                    .padding(.top, 4)
            }
            ForEach(eintraege.indices, id: \.self) { i in
                eintragAnsicht(eintraege[i])
                    .id(eintraege[i].raster)
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { WPLinie(farbe: wp.linie) }
                    .padding(.top, i == 0 ? 10 : 0)
            }
        }
    }

    private func eintragAnsicht(_ e: Eintrag) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).fontWeight(.semibold)
                Text(e.was)
            }
            RasterProbeAnsicht(raster: e.raster, aufloesung: m.profil.rechenaufloesung)
                .padding(.vertical, 4)
            HStack(alignment: .top, spacing: 16) {
                spalte("Charakter", e.charakter)
                spalte("Gut für", e.gutFuer)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func spalte(_ titel: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(titel)
                .font(.system(size: 11))
                .foregroundStyle(wp.leise)
            Text(text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RasterProbeAnsicht: View {
    let raster: Rasterwahl
    let aufloesung: Aufloesung
    @Environment(\.wp) private var wp
    @State private var breite: Double = 0
    @State private var probe: RasterProbe.Bild?

    private static let rand: Double = 6

    private struct Schluessel: Equatable {
        let raster: Rasterwahl
        let spalten: Int
        let aufloesung: Aufloesung
    }

    private var spalten: Int { RasterProbe.spalten(breite: breite - 2 * Self.rand, aufloesung: aufloesung) }

    private static func jeSpalte(_ a: Aufloesung) -> Double { RasterProbe.zeile * Lupe.breitenfaktor(a) }

    var body: some View {
        let s = Schluessel(raster: raster, spalten: spalten, aufloesung: aufloesung)
        Color.clear
            .frame(height: Double(RasterProbe.zeilen) * RasterProbe.zeile + 2 * Self.rand)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { b in
                if b.isFinite { breite = b }
            }
            .overlay(alignment: .topLeading) { blatt(s) }
            .task(id: s) {
                guard s.spalten > 0 else { return }
                if probe != nil {
                    try? await Task.sleep(for: .milliseconds(150))
                    if Task.isCancelled { return }
                }
                let neu = await RasterProbe.rechnen(s.raster, spalten: s.spalten, aufloesung: s.aufloesung)
                if !Task.isCancelled, let neu { probe = neu }
            }
    }

    private func blatt(_ s: Schluessel) -> some View {
        ZStack(alignment: .topLeading) {
            if let probe {
                Image(decorative: probe.bild, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
                    .frame(width: Double(probe.bild.width) * Self.jeSpalte(probe.aufloesung),
                           height: Double(probe.bild.height) * RasterProbe.zeile)
            }
        }
        .frame(width: Double(s.spalten) * Self.jeSpalte(s.aufloesung),
               height: Double(RasterProbe.zeilen) * RasterProbe.zeile, alignment: .topLeading)
        .clipped()
        .padding(Self.rand)
        .background(.white)
        .overlay(Rectangle().strokeBorder(wp.linie, lineWidth: 1))
        .help(Probeblatt.name(raster))
    }
}
