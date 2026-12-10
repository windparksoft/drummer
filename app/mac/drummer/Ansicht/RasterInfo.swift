import SwiftUI

struct RasterInfo: View {
    @Environment(\.wp) private var wp

    private struct Eintrag {
        let name: LocalizedStringKey
        let was: LocalizedStringKey
        let charakter: LocalizedStringKey
        let gutFuer: LocalizedStringKey
    }

    private static let gerastert: [Eintrag] = [
        Eintrag(name: "Rasterpunkte",
                was: "Ein Punkt je Rasterzelle, wächst mit dem Tonwert.",
                charakter: "Ruhig, sichtbares Punktmuster; bei 106 lpi wenige Tonstufen.",
                gutFuer: "Fotos und Flächen klassisch, Zweifarbdruck."),
        Eintrag(name: "Superzelle",
                was: "Mehrere Punkte je Zelle wachsen versetzt nacheinander.",
                charakter: "Bis 255 Tonstufen, Verläufe ohne Treppen.",
                gutFuer: "Verläufe, Himmel, Haut, besonders bei 106 lpi."),
        Eintrag(name: "XM (hybrid)",
                was: "Rasterpunkte; in Lichtern und Tiefen fehlen Punkte, statt zu schrumpfen.",
                charakter: "Keine Kleinstpunkte, zarte Lichter, offene Tiefen.",
                gutFuer: "Fotos mit hellen Lichtern und dunklen Schatten."),
        Eintrag(name: "Spekta (hybrid)",
                was: "Wie XM, die Punkte in Lichtern und Tiefen zufällig versetzt.",
                charakter: "Lichter körnig, Mitten ruhig, kein Gitter im Hellen.",
                gutFuer: "Fotos mit viel Hellem: Haut, Himmel, Nebel."),
        Eintrag(name: "Smiley",
                was: "Die Punkte sind kleine, zufällig gedrehte Gesichter.",
                charakter: "Fun Fun Fun!",
                gutFuer: "For when you are having a good day."),
    ]

    private static let gekoernt: [Eintrag] = [
        Eintrag(name: "Floyd-Steinberg (Standard)",
                was: "Gibt den Fehler jedes Punkts an vier Nachbarn weiter.",
                charakter: "Fein und scharf; im Hellen leichte Würmer.",
                gutFuer: "Fast alles, Fotos wie Text."),
        Eintrag(name: "Adaptives FS 3×3",
                was: "Floyd-Steinberg, das an Kanten nachschärft.",
                charakter: "Flächen wie Floyd-Steinberg, Kanten klarer, leichter Saum.",
                gutFuer: "Fotos mit Schrift, Zeichnungen, Bildschirmfotos."),
        Eintrag(name: "Atkinson",
                was: "Gibt nur drei Viertel des Fehlers weiter.",
                charakter: "Hart und offen: Lichter weiß, Tiefen schwarz.",
                gutFuer: "Grafik, kontrastreiche Motive, früher Mac-Look."),
        Eintrag(name: "Blaues Rauschen",
                was: "Eine feste Maske verteilt die Körner möglichst gleichmäßig.",
                charakter: "Sehr ruhig, ohne Würmer und Richtung, etwas weich.",
                gutFuer: "Flächen, Verläufe, Zweifarbdruck."),
        Eintrag(name: "Jarvis-Judice-Ninke",
                was: "Verteilt den Fehler weit, auf zwölf Nachbarn.",
                charakter: "Weich und ruhig, etwas weniger scharf.",
                gutFuer: "Porträts, große ruhige Flächen."),
        Eintrag(name: "Riemersma",
                was: "Folgt einer Hilbert-Kurve und merkt sich 16 Fehler.",
                charakter: "Ohne Richtung, organisch, leicht wolkig.",
                gutFuer: "Texturen, Natur, künstlerische Wirkung."),
        Eintrag(name: "Sierra",
                was: "Verteilt auf zehn Nachbarn.",
                charakter: "Ruhiger als Floyd-Steinberg, schärfer als Jarvis-Judice-Ninke.",
                gutFuer: "Fotos, wenn Floyd-Steinberg zu unruhig ist."),
        Eintrag(name: "Sierra-2-4A",
                was: "Die kleine Sierra: drei Nachbarn.",
                charakter: "Fein und scharf, manchmal leichte Streifen.",
                gutFuer: "Text, Strich, Grafik."),
        Eintrag(name: "Stucki",
                was: "Zwölf Nachbarn, die nahen stärker.",
                charakter: "Sauber und klar, ruhig und scharf.",
                gutFuer: "Grobes Korn (2–4 px), Fotos mit Details."),
    ]

    private static let flaechig = Eintrag(name: "Flächig",
            was: "Kein Raster: was nicht weiß ist, wird voll gedruckt.",
            charakter: "Satte Flächen, scharfe Kanten, keine Zwischentöne.",
            gutFuer: "Text, Strich, Logos, Vektorgrafik.")

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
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
