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
        if tasten.contains(.command) {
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

    static let breite: CGFloat = 110

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if let bild {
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
            if m.zweifarbig, let bt = m.blattUndTrommel(nr) {
                let ink = m.farbauftrag.ink(trommel: bt.trommel)
                VStack(spacing: 2) {
                    HStack(spacing: 5) {
                        Image(nsImage: Inkmuster.bild(ink, groesse: 8, eckig: true))
                        Text("Blatt \(bt.blatt) · Trommel \(bt.trommel)")
                    }
                    if trommel2Leer {
                        Text("Trommel 2 leer")
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(ausgewaehlt ? f.wahlText : f.leise)
                .help(trommel2Leer
                      ? String(localized: "Seite \(nr) hat kein Gegenstück: auf dem letzten Blatt bleibt Trommel 2 leer.")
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
            if m.zweifarbig, m.blattUndTrommel(nr) != nil, ersteDesBlatts || zweiteDesBlatts {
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
    }

    private var gedruckt: Bool {
        m.einfach ? m.gedruckteSeiten.contains(nr) : m.drucken.indices.contains(nr - 1) && m.drucken[nr - 1]
    }
    private var ausgewaehlt: Bool { m.auswahl.contains(nr) }
    private var schonGesendet: Bool { m.istGesendet(nr) }
    private var ausgegraut: Bool { (!m.einfach && !gedruckt) || (m.gesendeteAusgrauen && schonGesendet) }

    private var ersteDesBlatts: Bool {
        guard let bt = m.blattUndTrommel(nr), bt.trommel == 1 else { return false }
        let b = m.blaetter[bt.blatt - 1]
        return b.count == 2 && b[1] == nr + 1
    }

    private var zweiteDesBlatts: Bool {
        guard let bt = m.blattUndTrommel(nr), bt.trommel == 2 else { return false }
        return m.blaetter[bt.blatt - 1][0] == nr - 1
    }

    private var trommel2Leer: Bool {
        guard let bt = m.blattUndTrommel(nr) else { return false }
        return m.blaetter[bt.blatt - 1].count == 1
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
