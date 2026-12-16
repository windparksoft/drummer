import SwiftUI

struct ProbeblattZeile: View {
    @Environment(AppModell.self) private var m
    @AppStorage(AppModell.probeblattOffenSchluessel) private var offen = false

    var body: some View {
        Button("Probeblatt …") { m.probeblattOeffnen() }
            .disabled(!m.kannProbeblattOeffnen)
            .help(m.dokument != nil && m.probeblattAnordnung == nil
                  ? String(localized: "Das Papier ist zu klein für sechs Felder.")
                  : String(localized: "Ein Ausschnitt der Seite sechsmal auf einem Blatt, jedes Feld mit einem anderen Raster. Ein Master."))
        if let p = m.letztesProbeblatt {
            DisclosureGroup(isExpanded: $offen) {
                LetztesProbeblattFelder(blatt: p)
            } label: {
                WPAufklappTitel(titel: "Letztes Probeblatt") {
                    Text(p.zeit, format: .dateTime.day().month().hour().minute())
                }
                .help(Text(verbatim: "\(p.zeit.formatted(date: .numeric, time: .shortened)) · \(p.geraet)"))
            }
        }
    }
}

private func umbrechbar(_ name: String) -> String {
    ["·", "%", "px", "lpi", "µm"].reduce(name) { $0.replacingOccurrences(of: " " + $1, with: "\u{a0}" + $1) }
}

private struct LetztesProbeblattFelder: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    let blatt: LetztesProbeblatt

    var body: some View {
        Text("Das beste Feld anklicken, seine Einstellung gilt dann.")
            .font(.system(size: 11))
            .foregroundStyle(wp.leise)
            .fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: blatt.spalten), spacing: 6) {
            ForEach(blatt.felder.indices, id: \.self) { i in
                feld(i)
            }
        }
    }

    private func feld(_ i: Int) -> some View {
        let r = blatt.felder[i]
        let an = r.punktgleich == m.raster.punktgleich
        let name = Probeblatt.name(r, trommel: blatt.trommel)
        return Button { m.rasterUebernehmen(r) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(i + 1)").font(.system(size: 13, weight: .semibold))
                Text(verbatim: umbrechbar(name))
                    .font(.system(size: 10.5))
                    .multilineTextAlignment(.leading)
                    .lineLimit(4)
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 74)
            .foregroundStyle(an ? wp.wahlText : wp.tinte)
            .background(an ? wp.wahl : wp.papier)
            .overlay(Rectangle().strokeBorder(wp.tinte, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(Text("Feld \(i + 1)"))
        .accessibilityValue(Text(verbatim: name))
        .accessibilityAddTraits(an ? .isSelected : [])
    }
}

struct ProbeblattWahl: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp

    var body: some View {
        Abschnitt("Probeblatt") {
            if let a = m.probeblattAnordnung {
                let b = Int(a.mm.width.rounded()), h = Int(a.mm.height.rounded())
                Text("Den Rahmen auf der Vorschau ziehen. Der Ausschnitt (\(b) × \(h) mm) kommt sechsmal aufs Blatt, so groß wie später im Druck.")
                    .font(.system(size: 11))
                    .foregroundStyle(wp.leise)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Das Papier ist zu klein für sechs Felder.")
                    .font(.system(size: 11))
                    .foregroundStyle(wp.warnung)
            }
            if let p = m.probeblatt {
                ForEach(p.felder.indices, id: \.self) { i in
                    if i == 0 {
                        ersteZeile(p.felder[0])
                    } else {
                        DisclosureGroup(isExpanded: Binding(get: { m.probeblatt?.offen == i },
                                                            set: { m.probeblatt?.offen = $0 ? i : nil })) {
                            RasterRegler(raster: feld(i), aufloesung: m.profil.rechenaufloesung,
                                         winkel: m.probeblattTrommel == 2 ? .trommel2 : .einer)
                        } label: {
                            zeile(i, p.felder[i])
                        }
                    }
                }
            }
        }
    }

    private func ersteZeile(_ r: Rasterwahl) -> some View {
        zeile(0, r)
            .padding(.leading, 24)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(wp.nebel)
            .padding(.horizontal, -8)
            .help("Die aktuelle Einstellung")
    }

    private func zeile(_ i: Int, _ r: Rasterwahl) -> some View {
        let name = Probeblatt.name(r, trommel: m.probeblattTrommel)
        return HStack(spacing: 8) {
            Text(verbatim: "\(i + 1)").fontWeight(.semibold).monospacedDigit()
            Text(verbatim: umbrechbar(name))
                .font(.system(size: 12))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 3)
            Spacer(minLength: 0)
        }
    }

    private func feld(_ i: Int) -> Binding<Rasterwahl> {
        Binding(get: { m.probeblatt?.felder[i] ?? Rasterwahl() },
                set: { m.probeblatt?.felder[i] = $0 })
    }
}

struct ProbeRahmen {
    let rahmen: CGRect
    let setzen: (CGPoint) -> Void
}
