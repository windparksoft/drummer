import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

@Observable
final class ProtokollStand {
    static let shared = ProtokollStand()
    var zaehler = 0
}

enum ProtokollFenster {
    private static var fenster: NSWindow?
    static var druckLaeuft: () -> Bool = { false }

    static func zeigen() {
        if fenster == nil {
            let inhalt = NSHostingController(rootView: ProtokollAnsicht())
            let f = NSWindow(contentViewController: inhalt)
            f.title = String(localized: "Protokoll")
            f.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            f.setContentSize(NSSize(width: 860, height: 560))
            f.minSize = NSSize(width: 560, height: 320)
            f.isReleasedWhenClosed = false
            f.setFrameAutosaveName("Protokoll")
            if !f.setFrameUsingName("Protokoll") { f.center() }
            fenster = f
        }
        fenster?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    static func setzeGroesse(_ g: NSSize) { fenster?.setContentSize(g) }
}

struct ProtokollAnsicht: View {
    private let stand = ProtokollStand.shared
    @State private var meldung: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "person.badge.shield.checkmark")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Das Protokoll enthält den Benutzernamen dieses Macs, aber keine Dateinamen. Ein aufgehobener Auftrag enthält beides, denn beides geht an den Riso. Vor dem Weitergeben ansehen.")
                    Text("Datei: \(Protokoll.kurz(Protokoll.standardOrdner.appendingPathComponent(Protokoll.dateiname).path)) (höchstens 5 MB, dazu eine Vorgängerdatei)")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                Spacer(minLength: 0)
            }
            .padding(12)
            Divider()
            ProtokollText(zaehler: stand.zaehler)
            Divider()
            HStack {
                Button("Kopieren") { kopieren() }
                    .help("Ganzes Protokoll kopieren")
                Button("Sichern …") { sichern() }
                Button("Im Finder zeigen") { imFinder() }
                Button("Leeren") {
                    Protokoll.shared.leeren()
                    Protokoll.shared.umgebung("Protokoll geleert")
                }
                .help("Fenster und Protokolldateien leeren")
                if let meldung {
                    Text(meldung).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Fehlerbericht sichern …") { Fehlerbericht.sichern() }
                    .help("Protokoll und Gerätebeschreibung als .zip sichern")
            }
            .padding(12)
        }
        .frame(minWidth: 560, minHeight: 320)
    }

    private func kopieren() {
        let p = NSPasteboard.general
        p.clearContents()
        p.setString(Protokoll.shared.text, forType: .string)
        meldung = String(localized: "Kopiert.")
    }

    private func sichern() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.log, .plainText]
        p.nameFieldStringValue = "drummer.log"
        p.message = String(localized: "Protokoll sichern")
        guard p.runModal() == .OK, let url = p.url else { return }
        do {
            try Protokoll.shared.text.write(to: url, atomically: true, encoding: .utf8)
            meldung = nil
        } catch {
            meldung = error.localizedDescription
        }
    }

    private func imFinder() {
        if let d = Protokoll.shared.datei, FileManager.default.fileExists(atPath: d.path) {
            NSWorkspace.shared.activateFileViewerSelecting([d])
        } else {
            meldung = String(localized: "Noch keine Protokolldatei.")
        }
    }
}

struct ProtokollText: NSViewRepresentable {
    let zaehler: Int

    final class Koordinator {
        var generation = -1
        var entfernt = -1
        var gezeigt = 0
    }

    func makeCoordinator() -> Koordinator { Koordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let s = NSTextView.scrollableTextView()
        let t = s.documentView as! NSTextView
        t.isEditable = false
        t.isSelectable = true
        t.isRichText = false
        t.usesFindBar = true
        t.isIncrementalSearchingEnabled = true
        t.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        t.textContainerInset = NSSize(width: 6, height: 6)
        t.textColor = .textColor
        s.hasHorizontalScroller = false
        return s
    }

    func updateNSView(_ s: NSScrollView, context: Context) {
        _ = zaehler
        guard let t = s.documentView as? NSTextView, let speicher = t.textStorage else { return }
        let k = context.coordinator
        let stand = Protokoll.shared.stand
        let unten = s.contentView.bounds.maxY >= t.frame.height - 30
        let attribute: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.textColor,
        ]
        if stand.generation != k.generation || stand.entfernt != k.entfernt {
            speicher.setAttributedString(NSAttributedString(string: Protokoll.shared.text, attributes: attribute))
            k.generation = stand.generation
            k.entfernt = stand.entfernt
            k.gezeigt = stand.ende
            t.scrollToEndOfDocument(nil)
            return
        }
        guard stand.ende > k.gezeigt else { return }
        let neu = Protokoll.shared.zeilen(ab: k.gezeigt)
        k.gezeigt += neu.count
        speicher.append(NSAttributedString(string: neu.joined(separator: "\n") + "\n", attributes: attribute))
        if unten { t.scrollToEndOfDocument(nil) }
    }
}
