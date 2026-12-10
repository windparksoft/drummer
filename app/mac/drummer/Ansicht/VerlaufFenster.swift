import AppKit
import SwiftUI

enum VerlaufFenster {
    private static var fenster: NSWindow?

    static func zeigen() {
        Verlauf.shared.laden()
        if fenster == nil {
            let inhalt = NSHostingController(rootView: VerlaufAnsicht().oberflaeche())
            let f = NSWindow(contentViewController: inhalt)
            f.title = String(localized: "Verlauf")
            f.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            f.setContentSize(NSSize(width: 520, height: 560))
            f.minSize = NSSize(width: 420, height: 300)
            f.isReleasedWhenClosed = false
            f.setFrameAutosaveName("Verlauf")
            if !f.setFrameUsingName("Verlauf") { f.center() }
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    static func setzeGroesse(_ g: NSSize) { fenster?.setContentSize(g) }
}

struct VerlaufAnsicht: View {
    private let verlauf = Verlauf.shared
    @Environment(\.wp) private var wp

    private var leise: Color { wp.leise }
    @State private var umgeschaltet: Set<Int> = []
    #if DEBUG
    static var alleOffen = false
    #endif

    private var jahre: [Verlauf.Jahr] { verlauf.jahre }

    private func offen(_ j: Verlauf.Jahr) -> Bool {
        #if DEBUG
        if Self.alleOffen { return true }
        #endif
        return (j.jahr == jahre.first?.jahr) != umgeschaltet.contains(j.jahr)
    }

    private static let uhrzeit: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private static let datumBreite: CGFloat = 110

    private struct MasterZeile: Identifiable {
        let id: String
        let datum: Date?
        let zeit: Date
        let testseite: Bool
    }

    private func zeilen(_ t: Verlauf.Tag) -> [MasterZeile] {
        var z: [MasterZeile] = []
        for e in t.eintraege {
            for i in 0..<max(e.master, 0) {
                z.append(MasterZeile(id: "\(e.id.uuidString)-\(i)", datum: z.isEmpty ? t.datum : nil,
                                     zeit: e.zeit, testseite: e.testseite))
            }
        }
        return z
    }

    var body: some View {
        VStack(spacing: 0) {
            zeile {
                Text("Master insgesamt").bold()
            } zahl: {
                Text(verlauf.summe, format: .number).bold()
            }
            .padding(.vertical, 10)
            Divider()
            if verlauf.eintraege.isEmpty {
                Text("Noch keine Aufträge gesendet.")
                    .foregroundStyle(leise)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(jahre) { jahr in
                            VStack(alignment: .leading, spacing: 0) {
                                jahresKopf(jahr)
                                if offen(jahr) {
                                    ForEach(jahr.wochen) { woche in
                                        VStack(alignment: .leading, spacing: 0) {
                                            wochenKopf(woche)
                                            ForEach(Array(woche.tage.enumerated()), id: \.element.id) { i, tag in
                                                VStack(alignment: .leading, spacing: 0) {
                                                    if i > 0 { Color.clear.frame(height: 8) }
                                                    ForEach(zeilen(tag)) { masterZeile($0) }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 300)
        .background(wp.papier)
    }

    private func zeile<L: View, Z: View>(einzug: CGFloat = 0, @ViewBuilder _ links: () -> L,
                                         @ViewBuilder zahl: () -> Z) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            links()
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            zahl()
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.leading, 16 + einzug)
        .padding(.trailing, 16)
    }

    private func jahresKopf(_ j: Verlauf.Jahr) -> some View {
        let auf = offen(j)
        return Button {
            if umgeschaltet.contains(j.jahr) { umgeschaltet.remove(j.jahr) } else { umgeschaltet.insert(j.jahr) }
        } label: {
            zeile {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(auf ? 90 : 0))
                    .frame(width: 12)
                Text(verbatim: String(j.jahr)).font(.title3).bold()
            } zahl: {
                Text(j.summe, format: .number).font(.title3).bold()
            }
            .padding(.top, 14)
            .padding(.bottom, auf ? 0 : 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: String(j.jahr)))
        .accessibilityValue(auf ? Text("aufgeklappt") : Text("zugeklappt"))
    }

    private func wochenKopf(_ w: Verlauf.Woche) -> some View {
        VStack(spacing: 0) {
            zeile(einzug: 20) {
                Text("Woche \(w.nummer)").bold()
                Text(verbatim: "· " + wochenSpanne(w))
                    .foregroundStyle(leise)
            } zahl: {
                Text(w.summe, format: .number).bold()
            }
            .padding(.top, 14)
            .padding(.bottom, 6)
            Rectangle().fill(wp.linie).frame(height: 1)
                .padding(.leading, 36)
                .padding(.trailing, 16)
                .padding(.bottom, 6)
        }
    }

    private func wochenSpanne(_ w: Verlauf.Woche) -> String {
        let k = Verlauf.kalender
        let ohneJahr = Date.FormatStyle.dateTime.day().month(.abbreviated)
        let anfang = k.component(.year, from: w.beginn) == k.component(.year, from: w.ende)
            ? w.beginn.formatted(ohneJahr) : w.beginn.formatted(ohneJahr.year())
        return anfang + " – " + w.ende.formatted(ohneJahr.year())
    }

    private func masterZeile(_ z: MasterZeile) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(z.datum.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) } ?? "")
                .lineLimit(1)
                .frame(width: Self.datumBreite, alignment: .leading)
            Text(verbatim: Self.uhrzeit.string(from: z.zeit))
            if z.testseite {
                Text("Testseite")
                    .font(.caption)
                    .foregroundStyle(leise)
                    .padding(.leading, 8)
            }
            Spacer(minLength: 0)
        }
        .monospacedDigit()
        .padding(.leading, 36)
        .padding(.trailing, 16)
        .padding(.vertical, 1)
    }
}

#if DEBUG
enum VerlaufKnopf {
    static var immer = false
}
#endif

struct NurMitAlt<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt
    @State private var alt = NSEvent.modifierFlags.contains(.option)
    @State private var beobachter: Any?

    private var sichtbar: Bool {
        #if DEBUG
        if VerlaufKnopf.immer { return true }
        #endif
        return alt
    }

    var body: some View {
        inhalt
            .opacity(sichtbar ? 1 : 0)
            .disabled(!sichtbar)
            .accessibilityHidden(!sichtbar)
            .onAppear {
                alt = NSEvent.modifierFlags.contains(.option)
                beobachter = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { ereignis in
                    alt = ereignis.modifierFlags.contains(.option)
                    return ereignis
                }
            }
            .onDisappear {
                if let beobachter { NSEvent.removeMonitor(beobachter) }
                beobachter = nil
            }
    }
}
