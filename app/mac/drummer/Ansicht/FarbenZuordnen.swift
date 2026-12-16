import AppKit
import SwiftUI

enum FarbenZuordnenFenster {
    private static var fenster: NSPanel?

    static func zeigen(_ m: AppModell) {
        if fenster == nil {
            let f = wpFensterAnlegen(String(localized: "Farben zuordnen"),
                                     stil: [.closable, .utilityWindow, .nonactivatingPanel], panel: true,
                                     sizing: [.preferredContentSize]) {
                FarbenZuordnenAnsicht().environment(m).oberflaeche()
            }
            guard let p = f as? NSPanel else { return }
            p.isFloatingPanel = true
            p.hidesOnDeactivate = true
            fenster = p
        }
        guard let p = fenster else { return }
        if !p.isVisible {
            let maus = NSEvent.mouseLocation
            var oben = NSPoint(x: maus.x + 12, y: maus.y - 12)
            if let schirm = NSScreen.screens.first(where: { NSMouseInRect(maus, $0.frame, false) })?.visibleFrame {
                let g = p.frame.size
                oben.x = min(max(schirm.minX, oben.x), schirm.maxX - g.width)
                oben.y = min(max(schirm.minY + g.height, oben.y), schirm.maxY)
            }
            p.setFrameTopLeftPoint(oben)
        }
        p.orderFront(nil)
    }
}

struct FarbenZuordnenAnsicht: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let a = m.farbanalyse, m.farbenAngeboten {
                HStack(spacing: 8) {
                    Text("Farbe im PDF")
                    Spacer(minLength: 0)
                    Text("Ink").frame(width: InkFeld.breite, alignment: .leading)
                }
                .font(.system(size: 11))
                .foregroundStyle(wp.leise)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
                WPLinie(farbe: wp.linie)
                ForEach(a.farben) { f in
                    FarbZeile(info: f, ink: ink(von: f.farbe), trommeln: ink(von: f.farbe).map(trommeln) ?? [],
                              eintraege: { eintraege(f.farbe) })
                }
                if a.farben.contains(where: { $0.farbe == .uebrige }) {
                    Text("Übrige Farben: alles in CMYK, RGB und Grau.")
                        .font(.system(size: 11))
                        .foregroundStyle(wp.leise)
                        .padding(.top, 10)
                }
            } else {
                Text("Dieses PDF hat keine Schmuckfarben.")
                    .font(.system(size: 12))
                    .foregroundStyle(wp.leise)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(width: 360, alignment: .leading)
        .background(wp.papier)
    }

    private func ink(von f: PDFFarbe) -> Ink? {
        guard let id = m.farbzuordnung.inks[f] else { return nil }
        return m.inks.zurWahl.first { $0.id == id }
    }

    private func trommeln(_ ink: Ink) -> [Int] {
        guard m.profil.trommeln >= 2 else { return [] }
        return [1, 2].filter { m.trommelwahl.ink($0, in: m.inks).id == ink.id }
    }

    private func eintraege(_ f: PDFFarbe) -> [WPEintrag] {
        let jetzt = ink(von: f)
        func eintrag(_ ink: Ink) -> WPEintrag {
            WPEintrag(titel: ink.name, bild: Inkmuster.bild(ink, eckig: true), an: ink.id == jetzt?.id) {
                m.farbzuordnung.inks[f] = ink.id
            }
        }
        var e = [WPEintrag(titel: String(localized: "Nicht drucken"), bild: InkFeld.leeresMuster(12), an: jetzt == nil) {
            m.farbzuordnung.inks[f] = nil
        }]
        guard m.profil.trommeln >= 2 else {
            return e + [.linie] + m.inks.zurWahl.map(eintrag)
        }
        let t1 = m.trommelwahl.ink(1, in: m.inks), t2 = m.trommelwahl.ink(2, in: m.inks)
        if t1.id == t2.id {
            e += [.kopf(String(localized: "Trommel 1 und 2")), eintrag(t1)]
        } else {
            e += [.kopf(String(localized: "Trommel \(1)")), eintrag(t1),
                  .kopf(String(localized: "Trommel \(2)")), eintrag(t2)]
        }
        let weitere = m.inks.zurWahl.filter { $0.id != t1.id && $0.id != t2.id }
        if !weitere.isEmpty { e += [.kopf(String(localized: "Weitere Inks"))] + weitere.map(eintrag) }
        return e
    }
}

private struct FarbZeile: View {
    @Environment(\.wp) private var wp
    let info: PDFFarbinfo
    let ink: Ink?
    let trommeln: [Int]
    let eintraege: () -> [WPEintrag]
    @State private var anker = WPMenueAnker()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: Inkmuster.bild(info.muster, groesse: 12, eckig: true))
                    .accessibilityHidden(true)
                Text(verbatim: info.name)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(info.name)
                Spacer(minLength: 0)
                Button { anker.zeigen(eintraege()) } label: {
                    HStack(spacing: 6) {
                        Image(nsImage: ink.map { Inkmuster.bild($0, groesse: 10, eckig: true) } ?? InkFeld.leeresMuster(10))
                        Text(verbatim: ink?.name ?? String(localized: "Nicht drucken"))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                        ForEach(trommeln, id: \.self) { n in
                            Text(verbatim: "\(n)")
                                .font(.system(size: 10))
                                .frame(width: 14, height: 14)
                                .overlay(Rectangle().strokeBorder(wp.tinte, lineWidth: 1))
                        }
                        Text(verbatim: "▾")
                            .font(.system(size: 10))
                            .foregroundStyle(wp.leise)
                    }
                }
                .buttonStyle(InkFeld(leer: ink == nil))
                .background(WPAnkerAnsicht(anker: anker))
                .accessibilityLabel(Text(verbatim: info.name))
                .accessibilityValue(Text(verbatim: wert))
            }
            .frame(height: 34)
            WPLinie(farbe: wp.linie.opacity(0.5))
        }
    }

    private var wert: String {
        guard let ink else { return String(localized: "Nicht drucken") }
        switch trommeln.count {
        case 2: return ink.name + ", " + String(localized: "Trommel 1 und 2")
        case 1: return ink.name + ", " + String(localized: "Trommel \(trommeln[0])")
        default: return ink.name
        }
    }
}

private struct InkFeld: ButtonStyle {
    static let breite: CGFloat = 164
    let leer: Bool

    func makeBody(configuration: Configuration) -> some View {
        InkFeldAnsicht(inhalt: configuration.label, gedrueckt: configuration.isPressed, leer: leer)
    }

    static func leeresMuster(_ groesse: CGFloat) -> NSImage {
        let bild = NSImage(size: NSSize(width: groesse, height: groesse), flipped: false) { r in
            let p = NSBezierPath(rect: r.insetBy(dx: 0.5, dy: 0.5))
            p.lineWidth = 1
            p.setLineDash([2, 2], count: 2, phase: 0)
            NSColor.gray.setStroke()
            p.stroke()
            return true
        }
        bild.accessibilityDescription = String(localized: "Nicht drucken")
        return bild
    }
}

private struct InkFeldAnsicht<L: View>: View {
    @Environment(\.wp) private var wp
    let inhalt: L
    let gedrueckt: Bool
    let leer: Bool

    var body: some View {
        inhalt
            .font(.system(size: 12))
            .lineLimit(1)
            .padding(.leading, 7)
            .padding(.trailing, 6)
            .frame(width: InkFeld.breite, height: 24, alignment: .leading)
            .foregroundStyle(leer ? wp.leise : wp.tinte)
            .background(wp.papier)
            .overlay { if gedrueckt { Rectangle().fill(wp.tinte.opacity(0.12)) } }
            .overlay(Rectangle().strokeBorder(leer ? wp.leise : wp.linie,
                                              style: StrokeStyle(lineWidth: 1, dash: leer ? [3, 3] : [])))
            .contentShape(Rectangle())
    }
}
