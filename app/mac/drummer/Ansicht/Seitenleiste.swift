import PDFKit
import SwiftUI

struct Seitenleiste: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View { WPSeitenleiste(f: wp) }
}

private struct WPSeitenleiste: View {
    @Environment(AppModell.self) private var m
    let f: WPFarben

    var body: some View {
        if m.seitenzahl == 0 {
            Text("Keine Seiten")
                .foregroundStyle(f.leise)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { leser in
                ScrollView {
                    VStack(spacing: 12) {
                        if m.farbenAngeboten { FarbKopf(f: f) }
                        kopf
                        LazyVStack(spacing: 8) {
                            ForEach(1...m.seitenzahl, id: \.self) { nr in
                                WPSeitenZeile(nr: nr, f: f) { klick(nr) }
                                    .id(nr)
                            }
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                }
                .focusable()
                .focusEffectDisabled()
                .onKeyPress(keys: [.upArrow, .downArrow]) { taste in
                    let schritt = taste.key == .upArrow ? -1 : 1
                    let nr = min(max(1, m.aktuelleSeite + schritt), m.seitenzahl)
                    var neu: Set<Int> = taste.modifiers.contains(.shift) ? m.auswahl : []
                    neu.insert(nr)
                    m.auswahlSetzen(neu)
                    m.seiteAngeklickt(nr)
                    leser.scrollTo(nr)
                    return .handled
                }
                .onCommand(#selector(NSResponder.selectAll(_:))) {
                    m.auswahlSetzen(Set(1...m.seitenzahl))
                }
            }
        }
    }

    private var kopf: some View {
        HStack(spacing: 6) {
            Group {
                if m.zweifarbig {
                    Text("\(m.gedruckteSeiten.count) von \(m.seitenzahl) auf \(m.blaetter.count) Blatt")
                } else {
                    Text("\(m.gedruckteSeiten.count) von \(m.seitenzahl) drucken")
                }
            }
            .font(.system(size: 12))
            .monospacedDigit()
            .lineLimit(1)
            .layoutPriority(1)
            Spacer(minLength: 4)
            Button { m.gesendeteAusgrauen.toggle() } label: {
                WPTrichter(farbe: m.gesendeteAusgrauen ? f.wahlText : f.tinte)
            }
            .buttonStyle(WPKnopfStil(an: m.gesendeteAusgrauen, klein: true))
            .help(m.gesendeteAusgrauen ? "Gedruckte Seiten wieder normal zeigen"
                                       : "Schon gedruckte Seiten ausgrauen")
            .accessibilityLabel(Text("Gesendete ausgrauen"))
            .accessibilityAddTraits(m.gesendeteAusgrauen ? .isSelected : [])
        }
        .padding(.horizontal, 12)
    }

    private func klick(_ nr: Int) {
        let tasten = NSEvent.modifierFlags
        var neu = m.auswahl
        if tasten.contains(.command) || (m.einfach && m.einfachHoechstens > 1 && !tasten.contains(.shift)) {
            if neu.contains(nr), neu.count > 1 { neu.remove(nr) } else { neu.insert(nr) }
        } else if tasten.contains(.shift) {
            let a = m.aktuelleSeite
            neu.formUnion(min(a, nr)...max(a, nr))
        } else {
            neu = [nr]
        }
        m.auswahlSetzen(neu)
        m.seiteAngeklickt(nr)
    }
}

private struct WPSeitenZeile: View {
    @Environment(AppModell.self) private var m
    let nr: Int
    let f: WPFarben
    let klick: () -> Void
    @State private var bild: NSImage?
    @State private var farbbild: NSImage?

    static let breite: CGFloat = 110

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if m.farbmodus, let farbbild {
                    Image(nsImage: farbbild)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else if !m.farbmodus, let bild {
                    Image(nsImage: bild)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    Rectangle().fill(.white)
                        .aspectRatio(0.7, contentMode: .fit)
                }
            }
            .frame(width: Self.breite)
            .background(.white)
            .overlay(Rectangle().strokeBorder(f.linie, lineWidth: 1))
            .opacity(ausgegraut ? 0.35 : 1)
            .frame(maxHeight: 160)
            HStack(spacing: 6) {
                if !m.einfach {
                    Button { m.haekchenSetzen(nr, !gedruckt) } label: {
                        WPKaestchen(an: gedruckt, rand: f.tinte, voll: f.tinte, haken: f.papier, grund: f.papier)
                    }
                    .buttonStyle(.plain)
                    .help(gedruckt ? "Seite wird gedruckt" : "Seite wird nicht gedruckt")
                    .accessibilityLabel(Text("Seite \(nr) drucken"))
                    .accessibilityAddTraits(gedruckt ? .isSelected : [])
                }
                Text("Seite \(nr)")
                    .foregroundStyle(ausgegraut ? f.leise : (ausgewaehlt ? f.wahlText : f.tinte))
                if m.gesendeteAusgrauen && schonGesendet {
                    Text("gesendet")
                        .foregroundStyle(ausgewaehlt ? f.wahlText : f.leise)
                        .help("Bereits gesendet")
                }
            }
            .font(.system(size: 12))
            if let ohne = m.ohneFarbeText(nr) {
                Text(verbatim: ohne)
                    .font(.system(size: 11))
                    .foregroundStyle(ausgewaehlt ? f.wahlText : f.leise)
                    .help(String(localized: "Seite \(nr) hat nichts in den Farben, die gedruckt werden: sie wird nicht gedruckt."))
            }
            if m.zweifarbig, !m.farbmodus, let bt = m.blattUndTrommel(nr) {
                let ink = m.farbauftrag.ink(trommel: bt.trommel)
                VStack(spacing: 2) {
                    HStack(spacing: 5) {
                        Image(nsImage: Inkmuster.bild(ink, groesse: 8, eckig: true))
                        Text("Blatt \(bt.blatt) · Trommel \(bt.trommel)")
                    }
                    if let leer = leereTrommel {
                        Text("Trommel \(leer) leer")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(ausgewaehlt ? f.wahlText : f.leise)
                .help(leereTrommel == 2
                      ? String(localized: "Seite \(nr) hat kein Gegenstück: auf dem letzten Blatt bleibt Trommel 2 leer.")
                      : leereTrommel == 1
                      ? String(localized: "Seite \(nr) liegt allein auf Trommel 2: Trommel 1 bekommt einen leeren Master.")
                      : String(localized: "Auf Blatt \(bt.blatt), Trommel \(bt.trommel) (\(ink.name))"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(ausgewaehlt ? f.wahl : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(perform: klick)
        .padding(.horizontal, 12)
        .overlay(alignment: .leading) {
            if m.zweifarbig, !m.farbmodus, m.blattUndTrommel(nr) != nil, ersteDesBlatts || zweiteDesBlatts {
                Rectangle()
                    .fill(f.tinte)
                    .frame(width: 1.5)
                    .padding(.top, zweiteDesBlatts ? -8 : 40)
                    .padding(.bottom, ersteDesBlatts ? -8 : 40)
                    .padding(.leading, 5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(ausgewaehlt ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { klick() }
        .task(id: m.url) {
            bild = m.pdf?.page(at: nr - 1)?.thumbnail(of: CGSize(width: 240, height: 240), for: .cropBox)
        }
        .task(id: m.farbbildSchluessel(nr)) {
            guard let k = m.farbbildSchluessel(nr) else { return }
            if let b = await m.farbbild(k) { farbbild = b }
        }
    }

    private var gedruckt: Bool {
        m.einfach ? m.gedruckteSeiten.contains(nr) : m.drucken.indices.contains(nr - 1) && m.drucken[nr - 1]
    }
    private var ausgewaehlt: Bool { m.auswahl.contains(nr) }
    private var schonGesendet: Bool { m.istGesendet(nr) }
    private var ausgegraut: Bool {
        (!m.einfach && !gedruckt) || (m.gesendeteAusgrauen && schonGesendet) || !m.hatFarbe(nr)
    }

    private var ersteDesBlatts: Bool {
        guard let bt = m.blattUndTrommel(nr), bt.trommel == 1 else { return false }
        let b = m.blaetter[bt.blatt - 1]
        return b.count == 2 && b[1] == nr + 1
    }

    private var zweiteDesBlatts: Bool {
        guard let bt = m.blattUndTrommel(nr), bt.trommel == 2 else { return false }
        return m.blaetter[bt.blatt - 1][0] == nr - 1
    }

    private var leereTrommel: Int? {
        guard let bt = m.blattUndTrommel(nr) else { return nil }
        let st = m.blattStellen(bt.blatt)
        return st[0] == nil ? 1 : st[1] == nil ? 2 : nil
    }
}

private struct WPTrichter: View {
    let farbe: Color

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 1, y: 1))
            p.addLine(to: CGPoint(x: 13, y: 1))
            p.addLine(to: CGPoint(x: 8.5, y: 6))
            p.addLine(to: CGPoint(x: 8.5, y: 11))
            p.addLine(to: CGPoint(x: 5.5, y: 9.5))
            p.addLine(to: CGPoint(x: 5.5, y: 6))
            p.closeSubpath()
        }
        .stroke(farbe, style: StrokeStyle(lineWidth: 1, lineJoin: .miter))
        .frame(width: 14, height: 12)
        .accessibilityHidden(true)
    }
}

private struct FarbKopf: View {
    @Environment(AppModell.self) private var m
    let f: WPFarben

    var body: some View {
        @Bindable var m = m
        VStack(alignment: .leading, spacing: 8) {
            WPSegment(auswahl: $m.seitenansicht, optionen: [
                WPOption(.seiten, "Seiten", hilfe: String(localized: "Die ganzen Seiten")),
                WPOption(.farben, "Farben", hilfe: String(localized: "Je Seite der Auszug der Schmuckfarben")),
            ], breite: nil)
            if m.farbmodus {
                if m.profil.trommeln < 2 { farbMenue } else { zuordnen }
            }
            Toggle("Alles überdrucken", isOn: $m.allesUeberdrucken)
                .font(.system(size: 12))
                .help("Überlappende Farben überdrucken sich, statt sich auszusparen.")
        }
        .padding(.horizontal, 12)
    }

    private var farbMenue: some View {
        let a = m.farbanalyse
        let jetzt = m.farbzuordnung.farbe.flatMap { a?.info($0) }
        return HStack(spacing: 6) {
            Text("Farbe")
                .font(.system(size: 12))
            WPMenue(text: jetzt?.name ?? "–", bild: jetzt.map { Inkmuster.bild($0.muster, groesse: 10, eckig: true) },
                    breite: 116) {
                (a?.farben ?? []).map { i in
                    WPEintrag(titel: i.name, bild: Inkmuster.bild(i.muster, eckig: true), an: i.farbe == jetzt?.farbe) {
                        m.farbzuordnung.farbe = i.farbe
                    }
                }
            }
            .help("Welche Farbe des PDF gedruckt wird")
        }
    }

    private var zuordnen: some View {
        let fa = m.farbauftrag
        let trommeln: [(Int, Ink)] = fa.zweifarbig ? [(1, fa.ink), (2, fa.ink2)] : [(fa.trommel, fa.ink)]
        return VStack(alignment: .leading, spacing: 4) {
            Button("Farben zuordnen …") { FarbenZuordnenFenster.zeigen(m) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .help("PDF-Farben auf die Inks verteilen")
            ForEach(trommeln, id: \.0) { t, ink in
                let farben = m.farbenFuer(trommel: t)
                let namen = (m.farbanalyse?.farben ?? []).filter { farben.contains($0.farbe) }.map(\.name)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(nsImage: Inkmuster.bild(ink, groesse: 8, eckig: true))
                    Text(verbatim: "\(t)")
                        .monospacedDigit()
                    Text(verbatim: namen.isEmpty ? "–" : namen.joined(separator: ", "))
                        .lineLimit(2)
                        .foregroundStyle(namen.isEmpty ? f.leise : f.tinte)
                }
                .font(.system(size: 11))
                .help(namen.isEmpty ? String(localized: "Trommel \(t) (\(ink.name)): keine Farbe zugeordnet")
                                    : String(localized: "Trommel \(t) (\(ink.name)): \(namen.joined(separator: ", "))"))
            }
        }
    }
}
