import SwiftUI
import UniformTypeIdentifiers

struct Hauptfenster: View {
    static let seitenleisteBreite: CGFloat = 180

    var body: some View {
        HauptInhalt().oberflaeche()
    }
}

private struct HauptInhalt: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @State private var einstellungenZeigen = true
    @State private var zielt = false

    var body: some View {
        wpFenster(wp)
        .navigationTitle(m.url?.lastPathComponent ?? String(localized: "drummer"))
        .dropDestination(for: URL.self) { urls, _ in
            let vorlagen = urls.filter { $0.pathExtension.lowercased() == "drummer" }
            vorlagen.forEach { m.vorlagenImportieren($0) }
            if let url = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) {
                m.oeffnen(url)
                return true
            }
            return !vorlagen.isEmpty
        } isTargeted: { zielt = $0 }
        .overlay {
            if zielt {
                Rectangle()
                    .strokeBorder(wp.tinte, lineWidth: 2)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .background(FensterStil(wp: wp, ganzOben: true))
    }

    private func wpFenster(_ f: WPFarben) -> some View {
        VStack(spacing: 0) {
            WPKopfleiste(einstellungenZeigen: $einstellungenZeigen)
                .zIndex(1)
            WPLinie(farbe: f.linie)
            if let v = Versionspruefung.shared.banner {
                VersionsBanner(version: v)
                    .zIndex(1)
                WPLinie(farbe: f.linie)
            }
            HStack(spacing: 0) {
                Seitenleiste()
                    .frame(width: Hauptfenster.seitenleisteBreite)
                WPLinie(farbe: f.linie, senkrecht: true)
                Group {
                    if m.dokument == nil {
                        leer
                    } else {
                        Blattbereich()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if einstellungenZeigen {
                    WPLinie(farbe: f.linie, senkrecht: true)
                    Einstellungsleiste()
                        .frame(width: Einstellungsleiste.wpBreite)
                }
            }
        }
        .background(f.papier)
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder private var leer: some View {
        VStack(spacing: 10) {
            Text("PDF hierher ziehen")
                .font(.system(size: 15))
            if let f = m.ladefehler {
                Text(f).foregroundStyle(wp.warnung)
            } else {
                Text("Oder auf das Dock-Symbol ziehen, oder mit ⌘O öffnen. Gedruckt wird direkt per USB an den Riso.")
                    .foregroundStyle(wp.leise)
            }
            Button("PDF öffnen …") { m.pdfWaehlen() }
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(wp.nebel)
    }
}

private struct VersionsBanner: View {
    let version: String

    var body: some View {
        HStack(spacing: 8) {
            Text("drummer \(version) ist da.")
                .fontWeight(.semibold)
            Link(destination: Versionspruefung.download) {
                Text("Neue Version laden").underline()
            }
            .buttonStyle(.plain)
            .zeigerHand()
            .help(Versionspruefung.download.absoluteString)
            Spacer(minLength: 0)
            Button { Versionspruefung.shared.wegklicken() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ausblenden. Die neue Version bleibt im Menü „drummer“.")
            .accessibilityLabel(Text("Ausblenden"))
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .foregroundStyle(WPFarben.blattTinte)
        .padding(.leading, 16)
        .padding(.trailing, fensterEcke - 12)
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(WPFarben.bannerGelb)
    }
}

private struct WPKopfleiste: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @Binding var einstellungenZeigen: Bool

    var body: some View {
        let f = wp
        HStack(spacing: 0) {
            WPAmpel()
                .padding(.leading, fensterEcke - WPAmpel.durchmesser / 2)
                .frame(width: Hauptfenster.seitenleisteBreite + 1, alignment: .leading)
            HStack(spacing: 12) {
                Button("Öffnen …") { m.pdfWaehlen() }
                    .help("PDF öffnen (⌘O)")
                Text(verbatim: m.url?.lastPathComponent ?? String(localized: "drummer"))
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                GeraeteFeld()
                    .frame(width: einstellungenZeigen ? nil : 200)
                WPSpaltenKnopf(an: $einstellungenZeigen)
            }
            .padding(.leading, 16)
            .padding(.trailing, fensterEcke - 12)
            .frame(width: einstellungenZeigen ? Einstellungsleiste.wpBreite + 1 : nil)
        }
        .frame(height: 2 * fensterEcke)
        .background { f.papier.modifier(FensterZiehen()) }
    }
}

private struct GeraeteFeld: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @State private var anker = WPMenueAnker()

    var body: some View {
        let f = wp
        let da = RisoAnzeige.da(m)
        Button { anker.zeigen(GeraeteWahl.eintraege(m)) } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(da ? WPFarben.ampelGruen : Color.clear)
                    .overlay(Circle().strokeBorder(f.leise, lineWidth: 1).opacity(da ? 0 : 1))
                    .frame(width: 9, height: 9)
                Text(verbatim: text(da))
                    .foregroundStyle(m.geraet.nichtErkannt ? f.warnung : f.tinte)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Text(verbatim: "▾")
                    .font(.system(size: 10))
                    .foregroundStyle(f.leise)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(WPKnopfStil(breit: true))
        .background(WPAnkerAnsicht(anker: anker))
        .help(RisoAnzeige.hilfe(m, da: da) + "\n\n" + GeraeteWahl.hilfe(m))
        .accessibilityLabel(Text("Gerät"))
        .accessibilityValue(Text(verbatim: text(da)))
    }

    private func text(_ da: Bool) -> String {
        if m.geraet.nichtErkannt { return String(localized: "\(m.profil.name) · nicht erkannt") }
        return da ? String(localized: "\(m.profil.name) · am USB") : String(localized: "\(m.profil.name) · kein Riso")
    }
}

enum RisoAnzeige {
    static func da(_ m: AppModell) -> Bool {
        #if DEBUG
        m.risoDa || ProcessInfo.processInfo.environment["RISO_ANZEIGE_DA"] == "1"
        #else
        m.risoDa
        #endif
    }

    static func hilfe(_ m: AppModell, da: Bool) -> String {
        da ? String(localized: "Riso per USB verbunden: \(m.geraet.kurzText)")
           : String(localized: "Kein Riso gefunden. Gerät einschalten und USB-Kabel prüfen; nach langem Leerlauf aus- und wieder einschalten.")
    }

}

struct GeraeteWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var f

    var body: some View {
        LabeledContent("Gerät") {
            WPMenue(text: feldText, breite: EinstellungenFenster.feldbreite) { Self.eintraege(m) }
                .help(Self.hilfe(m))
        }
        if m.geraet.nichtErkannt {
            Text("Gerät nicht erkannt, bitte wählen")
                .font(.system(size: 12))
                .foregroundStyle(f.warnung)
                .anDerKante()
                .help(Self.hilfe(m))
        }
    }

    static func eintraege(_ m: AppModell) -> [WPEintrag] {
        var e = [WPEintrag(titel: String(localized: "Automatisch"), an: m.geraetewahl == .automatisch) {
            m.geraetewahl = .automatisch
        }]
        e.append(.linie)
        for p in Geraeteprofil.alle {
            e.append(WPEintrag(titel: p.langerName, an: m.geraetewahl == .fest(p)) { m.geraetewahl = .fest(p) })
        }
        return e
    }

    private var feldText: String {
        switch m.geraetewahl {
        case .automatisch: String(localized: "Automatisch")
        case .fest(let p): p.langerName
        }
    }

    static func hilfe(_ m: AppModell) -> String {
        var t = String(localized: "Gerät für Vorschau, Papierformate und Druck. Automatisch folgt dem Riso am USB.")
        t += "\n" + String(localized: "Jetzt: \(m.geraet.kurzText).")
        if let a = m.geraet.abweichung {
            t += "\n" + String(localized: "Am USB: \(a.name)")
        }
        return t
    }
}
