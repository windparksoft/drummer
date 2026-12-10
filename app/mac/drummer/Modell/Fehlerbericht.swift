import AppKit
import Foundation
import UniformTypeIdentifiers

enum Fehlerbericht {
    static func sichern() {
        let stromDatei = Protokoll.shared.stromDatei
        let stromGroesse = stromDatei.flatMap {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.size] as? Int
        }

        let p = NSSavePanel()
        p.allowedContentTypes = [.zip]
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm"
        p.nameFieldStringValue = String(localized: "drummer Fehlerbericht \(f.string(from: Date()))") + ".zip"
        p.message = String(localized: "Protokoll und Gerätebeschreibung als .zip, zum Schicken, wenn der Riso nicht druckt.")
        let haken = NSButton(checkboxWithTitle: "", target: nil, action: nil)
        if let stromGroesse {
            haken.title = String(localized: "Letzten Auftrag beilegen (\(Protokoll.mb(stromGroesse)))")
            haken.state = .on
        } else {
            haken.title = String(localized: "Letzten Auftrag beilegen (keiner aufgehoben, siehe Einstellungen)")
            haken.state = .off
            haken.isEnabled = false
        }
        let rahmen = NSView(frame: NSRect(x: 0, y: 0, width: haken.fittingSize.width + 40, height: haken.fittingSize.height + 16))
        haken.frame.origin = NSPoint(x: 20, y: 8)
        rahmen.addSubview(haken)
        p.accessoryView = rahmen
        guard p.runModal() == .OK, let ziel = p.url else { return }
        let mitStrom = haken.state == .on && stromGroesse != nil

        do {
            try schreiben(nach: ziel, strom: mitStrom ? stromDatei : nil)
            NSWorkspace.shared.activateFileViewerSelecting([ziel])
        } catch {
            Protokoll.shared.schreib(.app, "Fehlerbericht ging nicht: \(error.localizedDescription)", stufe: .fehler)
            let a = NSAlert(error: error)
            a.runModal()
        }
    }

    static func schreiben(nach ziel: URL, strom: URL?) throws {
        let fm = FileManager.default
        let oeffnen = !ProtokollFenster.druckLaeuft()
        Protokoll.shared.umgebung("Fehlerbericht")
        let geraete = RisoUSB.beschreibung(oeffnen: oeffnen).text
        Protokoll.shared.schreib(.usb, "Gerätebeschreibung für den Fehlerbericht\(oeffnen ? "" : " (Druck läuft, nicht geöffnet)"):\n" + geraete)
        Protokoll.shared.schreib(.app, "Fehlerbericht: \(ziel.lastPathComponent)\(strom != nil ? ", mit Strom" : "")")

        let temp = ProcessInfo.processInfo.environment["TMPDIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
            ?? fm.temporaryDirectory
        let tmp = temp.appendingPathComponent("drummer-Fehlerbericht-\(UUID().uuidString)", isDirectory: true)
        let ordner = tmp.appendingPathComponent(ziel.deletingPathExtension().lastPathComponent, isDirectory: true)
        try fm.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }

        if let v = Protokoll.shared.vorgaenger {
            try fm.copyItem(at: v, to: ordner.appendingPathComponent(Protokoll.vorgaengername))
        }
        if let d = Protokoll.shared.datei, fm.fileExists(atPath: d.path) {
            try fm.copyItem(at: d, to: ordner.appendingPathComponent(Protokoll.dateiname))
        } else {
            try Protokoll.shared.text.write(to: ordner.appendingPathComponent(Protokoll.dateiname), atomically: false, encoding: .utf8)
        }
        try (geraete + "\n").write(to: ordner.appendingPathComponent("geraete.txt"), atomically: false, encoding: .utf8)
        if let strom {
            try fm.copyItem(at: strom, to: ordner.appendingPathComponent(Protokoll.stromname))
        }

        if fm.fileExists(atPath: ziel.path) { try fm.removeItem(at: ziel) }
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--norsrc", "--noextattr", "--noacl", "--keepParent", ordner.path, ziel.path]
        let fehlerausgabe = Pipe()
        ditto.standardError = fehlerausgabe
        try ditto.run()
        ditto.waitUntilExit()
        if ditto.terminationStatus != 0 {
            let text = String(decoding: fehlerausgabe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                          userInfo: [NSLocalizedDescriptionKey: String(localized: "Die .zip ließ sich nicht anlegen: \(text)")])
        }
    }
}
