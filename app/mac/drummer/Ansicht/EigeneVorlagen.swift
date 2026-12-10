import SwiftUI

struct EigeneVorlagen: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @AppStorage("vorlagenGesperrt") private var gesperrt = false
    @State private var blatt: VorlagenBlatt.Art?
    @State private var loeschen: Einstellungssatz?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { wpZeile(wp) }
            .sheet(item: $blatt) { art in VorlagenBlatt(art: art) }
            .confirmationDialog(Text("„\(loeschen?.name ?? "")“ löschen?"),
                                isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }),
                                presenting: loeschen) { v in
                Button("Löschen", role: .destructive) { m.vorlageLoeschen(v) }
            } message: { _ in
                Text("Die Vorlage ist dann weg. Wer sie weitergeben will, exportiert sie vorher.")
            }
    }

    @ViewBuilder private func wpZeile(_ f: WPFarben) -> some View {
        LabeledContent("Vorlage") {
            HStack(spacing: 6) {
                WPMenue(text: feldText) { menue }
                    .help(feldHilfe)
                if !gesperrt {
                    Button("Sichern …") { blatt = .neu }
                        .help("Legt die jetzigen Einstellungen als eigene Vorlage ab (Raster, Blatt, Drucken, wahlweise); im Menü daneben wieder wählen.")
                }
            }
        }
        if let fehler = m.vorlagenFehler {
            HStack(alignment: .top) {
                Text(fehler).font(.system(size: 11)).foregroundStyle(f.warnung)
                Spacer()
                Button("Schließen") { m.vorlagenFehler = nil }
                    .buttonStyle(WPKnopfStil(klein: true))
            }
        }
    }

    private var gewaehlt: Einstellungssatz? {
        m.eigeneVorlagen.first { $0.id == m.zuletztGewaehlt }
    }

    private var aktiv: Einstellungssatz? {
        if let g = gewaehlt, m.istAktiv(g) { return g }
        return m.eigeneVorlagen.first { m.istAktiv($0) }
    }

    private var feldText: String {
        if let a = aktiv { return a.name }
        if let g = gewaehlt { return g.name + "*" }
        return String(localized: "Keine")
    }

    private var feldHilfe: String {
        let allgemein = gesperrt ? String(localized: "Eigene Vorlagen wählen")
                                 : String(localized: "Eigene Vorlagen wählen, importieren, exportieren, ändern")
        if aktiv == nil, let g = gewaehlt {
            return String(localized: "\(g.name), geändert") + "\n" + allgemein
        }
        return allgemein
    }

    private var menue: [WPEintrag] {
        var e = m.eigeneVorlagen.map { v in
            WPEintrag(titel: v.name, an: m.istAktiv(v), hilfe: v.beschreibung) { m.anwenden(v) }
        }
        if e.isEmpty {
            e.append(WPEintrag(titel: String(localized: "Noch keine eigenen Vorlagen"), aus: true))
        }
        var dateien: [WPEintrag] = []
        if !gesperrt {
            dateien.append(WPEintrag(titel: String(localized: "Importieren …")) { m.vorlagenImportierenWaehlen() })
        }
        if !m.eigeneVorlagen.isEmpty {
            dateien.append(WPEintrag(titel: String(localized: "Alle exportieren …")) {
                m.vorlagenExportieren(m.eigeneVorlagen)
            })
        }
        if !dateien.isEmpty {
            e.append(.linie)
            e += dateien
        }
        if let v = aktiv ?? gewaehlt {
            e.append(.linie)
            if !gesperrt {
                if !m.istAktiv(v) {
                    e.append(WPEintrag(titel: String(localized: "„\(v.name)“ mit den jetzigen Einstellungen überschreiben")) {
                        m.vorlageSichern(m.vorlageAusAktuellem(name: v.name, raster: v.raster != nil,
                                                               blatt: v.blatt != nil, druck: v.druck != nil, id: v.id))
                    })
                }
                e.append(WPEintrag(titel: String(localized: "„\(v.name)“ umbenennen …")) { blatt = .umbenennen(v) })
            }
            e.append(WPEintrag(titel: String(localized: "„\(v.name)“ exportieren …")) { m.vorlagenExportieren([v]) })
            if !gesperrt {
                e.append(WPEintrag(titel: String(localized: "„\(v.name)“ löschen …")) { loeschen = v })
            }
        }
        return e
    }

}

struct VorlagenBlatt: View {
    enum Art: Identifiable {
        case neu
        case umbenennen(Einstellungssatz)

        var id: String {
            switch self {
            case .neu: "neu"
            case .umbenennen(let v): v.id.uuidString
            }
        }
    }

    let art: Art
    @Environment(AppModell.self) private var m
    @Environment(\.dismiss) private var schliessen
    @Environment(\.wp) private var wp
    @State private var name = ""
    @State private var mitRaster = true
    @State private var mitBlatt = false
    @State private var mitDruck = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(titel).font(.headline)
            TextField("Name", text: $name, prompt: Text("z. B. Zine-Text oder Foto fein"))
                .textFieldStyle(.roundedBorder)
                .frame(width: 340)
            if case .neu = art {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Was soll die Vorlage setzen?").font(.callout)
                    teil("Raster", an: $mitRaster, text: entwurf(raster: true).beschreibung)
                    teil("Blatt", an: $mitBlatt, text: entwurf(blatt: true).beschreibung)
                    teil("Drucken (ohne Kopien)", an: $mitDruck, text: entwurf(druck: true).beschreibung)
                    Text("Was nicht angehakt ist, bleibt beim Wählen der Vorlage, wie es gerade ist.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button("Abbrechen", role: .cancel) { schliessen() }
                    .keyboardShortcut(.cancelAction)
                Button(knopf) { fertig() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!gueltig)
            }
        }
        .padding(20)
        .frame(minWidth: 380)
        .background(wp.papier)
        .onAppear {
            if case .umbenennen(let v) = art { name = v.name }
        }
    }

    private var titel: String {
        switch art {
        case .neu: String(localized: "Einstellungen als Vorlage sichern")
        case .umbenennen: String(localized: "Vorlage umbenennen")
        }
    }

    private var knopf: String {
        switch art {
        case .neu: String(localized: "Sichern")
        case .umbenennen: String(localized: "Umbenennen")
        }
    }

    private var gueltig: Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if case .neu = art, !(mitRaster || mitBlatt || mitDruck) { return false }
        return !n.isEmpty
    }

    private func entwurf(raster: Bool = false, blatt: Bool = false, druck: Bool = false) -> Einstellungssatz {
        m.vorlageAusAktuellem(name: name, raster: raster, blatt: blatt, druck: druck)
    }

    private func teil(_ titel: LocalizedStringKey, an: Binding<Bool>, text: String) -> some View {
        Toggle(isOn: an) {
            VStack(alignment: .leading, spacing: 1) {
                Text(titel)
                Text(text).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .hakenStil()
    }

    private func fertig() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        switch art {
        case .neu:
            m.vorlageSichern(m.vorlageAusAktuellem(name: n, raster: mitRaster, blatt: mitBlatt, druck: mitDruck).geprueft)
        case .umbenennen(var v):
            v.name = n
            m.vorlageSichern(v.geprueft)
        }
        schliessen()
    }
}
