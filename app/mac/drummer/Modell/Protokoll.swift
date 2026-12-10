import Darwin
import Foundation
import IOKit
import os

nonisolated enum ProtokollBereich: String, Sendable, CaseIterable {
    case app = "App", usb = "USB", geraet = "Gerät", auftrag = "Auftrag", strom = "Strom", kern = "Kern", senden = "Senden"
}

nonisolated enum ProtokollStufe: Int, Sendable {
    case detail, info, warnung, fehler
}

nonisolated final class Protokoll: @unchecked Sendable {
    static let shared = Protokoll()

    static let grenze = 5_000_000
    static let imSpeicherHoechstens = 50_000
    static let dateiname = "drummer.log"
    static let vorgaengername = "drummer.1.log"
    static let stromname = "LetzterAuftrag.rinc"

    enum Ziel: Sendable {
        case keins
        case ordner(URL)
        case datei(URL)
    }

    static var standardOrdner: URL {
        if let s = ProcessInfo.processInfo.environment["RISO_PROTOKOLL_ORDNER"], !s.isEmpty {
            return URL(fileURLWithPath: s, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/drummer", isDirectory: true)
    }

    private let sperre = NSLock()
    private var zeilen: [String] = []
    private var _entfernt = 0
    private var _generation = 0
    private var ziel: Ziel = .keins
    private var handle: FileHandle?
    private var groesse = 0
    private var mitOSLog = false
    private var mitAnzeige = false
    private var anzeigeGeplant = false
    private var _ausfuehrlich: Bool?
    private let zeitformat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()
    private let logger: [ProtokollBereich: Logger] = Dictionary(uniqueKeysWithValues:
        ProtokollBereich.allCases.map { ($0, Logger(subsystem: "de.windparksoft.drummer", category: $0.rawValue)) })

    nonisolated(unsafe) static var beiNeuem: (@MainActor () -> Void)?

    func einrichten(ziel: Ziel, osLog: Bool, anzeige: Bool) {
        sperre.withLock {
            try? handle?.close()
            handle = nil
            self.ziel = ziel
            mitOSLog = osLog
            mitAnzeige = anzeige
            dateiOeffnen(neu: { if case .datei = ziel { true } else { false } }())
        }
    }

    var ausfuehrlich: Bool {
        get { sperre.withLock { _ausfuehrlich } ?? UserDefaults.standard.bool(forKey: "protokollAusfuehrlich") }
        set { sperre.withLock { _ausfuehrlich = newValue } }
    }

    var datei: URL? {
        sperre.withLock {
            switch ziel {
            case .keins: nil
            case .ordner(let o): o.appendingPathComponent(Self.dateiname)
            case .datei(let d): d
            }
        }
    }

    var vorgaenger: URL? {
        sperre.withLock { () -> URL? in
            guard case .ordner(let o) = ziel else { return nil }
            let v = o.appendingPathComponent(Self.vorgaengername)
            return FileManager.default.fileExists(atPath: v.path) ? v : nil
        }
    }

    var stromDatei: URL? {
        sperre.withLock { () -> URL? in
            guard case .ordner(let o) = ziel else { return nil }
            return o.appendingPathComponent(Self.stromname)
        }
    }

    private func dateiOeffnen(neu: Bool) {
        let fm = FileManager.default
        let pfad: URL
        switch ziel {
        case .keins: return
        case .ordner(let o):
            try? fm.createDirectory(at: o, withIntermediateDirectories: true)
            pfad = o.appendingPathComponent(Self.dateiname)
        case .datei(let d):
            pfad = d
        }
        let fd = open(pfad.path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC | (neu ? O_TRUNC : 0), 0o644)
        guard fd >= 0 else { return }
        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        groesse = Int((try? handle?.seekToEnd()) ?? 0)
    }

    private func rollen() {
        guard case .ordner(let o) = ziel else { return }
        let fm = FileManager.default
        try? handle?.close()
        handle = nil
        let d = o.appendingPathComponent(Self.dateiname)
        let v = o.appendingPathComponent(Self.vorgaengername)
        try? fm.removeItem(at: v)
        try? fm.moveItem(at: d, to: v)
        dateiOeffnen(neu: true)
    }

    func schreib(_ bereich: ProtokollBereich, _ text: String, stufe: ProtokollStufe = .info) {
        let marke: String
        switch stufe {
        case .detail, .info: marke = ""
        case .warnung: marke = "Warnung: "
        case .fehler: marke = "FEHLER: "
        }
        let teile = text.split(separator: "\n", omittingEmptySubsequences: false)
        let b = bereich.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0)
        var planen = false
        let os = sperre.withLock { () -> Bool in
            let zeit = zeitformat.string(from: Date())
            var daten = Data()
            for (k, t) in teile.enumerated() {
                let zeile = "\(zeit)  \(b)  \(k == 0 ? marke : "")\(t)"
                zeilen.append(zeile)
                daten.append(contentsOf: zeile.utf8)
                daten.append(0x0a)
            }
            if zeilen.count > Self.imSpeicherHoechstens + 5_000 {
                let weg = zeilen.count - Self.imSpeicherHoechstens
                zeilen.removeFirst(weg)
                _entfernt += weg
            }
            if handle != nil {
                if case .ordner = ziel, groesse > 0, groesse + daten.count > Self.grenze { rollen() }
                try? handle?.write(contentsOf: daten)
                groesse += daten.count
            }
            if mitAnzeige && !anzeigeGeplant {
                anzeigeGeplant = true
                planen = true
            }
            return mitOSLog
        }
        if os, let l = logger[bereich] {
            let typ: OSLogType = switch stufe {
            case .detail: .debug
            case .info: .info
            case .warnung: .default
            case .fehler: .error
            }
            l.log(level: typ, "\(marke + text, privacy: .public)")
        }
        if planen {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
                sperre.withLock { anzeigeGeplant = false }
                MainActor.assumeIsolated { Self.beiNeuem?() }
            }
        }
    }

    var stand: (generation: Int, entfernt: Int, ende: Int) {
        sperre.withLock { (_generation, _entfernt, _entfernt + zeilen.count) }
    }

    func zeilen(ab nummer: Int) -> [String] {
        sperre.withLock {
            let i = max(0, nummer - _entfernt)
            return i < zeilen.count ? Array(zeilen[i...]) : []
        }
    }

    var text: String {
        sperre.withLock { zeilen.isEmpty ? "" : zeilen.joined(separator: "\n") + "\n" }
    }

    func leeren() {
        sperre.withLock {
            zeilen.removeAll()
            _entfernt = 0
            _generation += 1
            if case .ordner(let o) = ziel {
                try? handle?.close()
                handle = nil
                try? FileManager.default.removeItem(at: o.appendingPathComponent(Self.vorgaengername))
                dateiOeffnen(neu: true)
            }
        }
    }

    func umgebung(_ anlass: String) {
        let b = Bundle.main
        let version = b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let bau = b.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let pi = ProcessInfo.processInfo
        let speicher = Double(pi.physicalMemory) / 1_073_741_824
        let tz = TimeZone.current
        let versatz = tz.secondsFromGMT() / 60
        let zone = String(format: "%@%02d:%02d", versatz < 0 ? "-" : "+", abs(versatz) / 60, abs(versatz) % 60)
        var zeilen = [
            "──── \(anlass) ────",
            "drummer \(version) (\(bau)), \(b.bundleIdentifier ?? "?"), Prozess \(pi.processIdentifier)",
            "macOS \(pi.operatingSystemVersionString)",
            "Rechner: \(Self.sysctl("hw.model") ?? "?"), \(Self.sysctl("machdep.cpu.brand_string") ?? "?"), "
                + String(format: "%.0f GB, %d Kerne", speicher, pi.activeProcessorCount),
            "Sprache: App \(b.preferredLocalizations.first ?? "?"), bevorzugt \(Locale.preferredLanguages.prefix(4).joined(separator: ", ")), "
                + "Region \(Locale.current.identifier), Zeitzone \(tz.identifier) (\(zone)), Geräteanzeige \(geraeteSprache())",
        ]
        if let d = datei {
            zeilen.append("Protokoll: \(Self.kurz(d.path)), höchstens \(Self.grenze / 1_000_000) MB und eine Vorgängerdatei")
        }
        zeilen.append("Ausführlich \(ausfuehrlich ? "an" : "aus"), Strom aufheben \(UserDefaults.standard.bool(forKey: "stromAufheben") ? "an" : "aus")")
        schreib(.app, zeilen.joined(separator: "\n"))
    }

    static func sysctl(_ name: String) -> String? {
        var n = 0
        guard sysctlbyname(name, nil, &n, nil, 0) == 0, n > 0 else { return nil }
        var puffer = [CChar](repeating: 0, count: n)
        guard sysctlbyname(name, &puffer, &n, nil, 0) == 0 else { return nil }
        return String(cString: puffer)
    }

    static func kurz(_ pfad: String) -> String {
        let heim = FileManager.default.homeDirectoryForCurrentUser.path
        return pfad.hasPrefix(heim + "/") ? "~" + pfad.dropFirst(heim.count) : pfad
    }

    static func io(_ code: Int32) -> String {
        var s = String(format: "IOReturn 0x%08x", UInt32(bitPattern: code))
        if let n = ioNamen[code] { s += " \(n)" }
        if let t = mach_error_string(code) { s += " „\(String(cString: t))“" }
        return s
    }

    private static let ioNamen: [Int32: String] = [
        kIOReturnSuccess: "kIOReturnSuccess", kIOReturnError: "kIOReturnError",
        kIOReturnNoMemory: "kIOReturnNoMemory", kIOReturnNoResources: "kIOReturnNoResources",
        kIOReturnIPCError: "kIOReturnIPCError", kIOReturnNoDevice: "kIOReturnNoDevice",
        kIOReturnNotPrivileged: "kIOReturnNotPrivileged", kIOReturnBadArgument: "kIOReturnBadArgument",
        kIOReturnExclusiveAccess: "kIOReturnExclusiveAccess", kIOReturnUnsupported: "kIOReturnUnsupported",
        kIOReturnInternalError: "kIOReturnInternalError", kIOReturnIOError: "kIOReturnIOError",
        kIOReturnNotOpen: "kIOReturnNotOpen", kIOReturnNotReadable: "kIOReturnNotReadable",
        kIOReturnNotWritable: "kIOReturnNotWritable", kIOReturnStillOpen: "kIOReturnStillOpen",
        kIOReturnBusy: "kIOReturnBusy", kIOReturnTimeout: "kIOReturnTimeout",
        kIOReturnOffline: "kIOReturnOffline", kIOReturnNotReady: "kIOReturnNotReady",
        kIOReturnNotAttached: "kIOReturnNotAttached", kIOReturnNoBandwidth: "kIOReturnNoBandwidth",
        kIOReturnNotPermitted: "kIOReturnNotPermitted", kIOReturnNoPower: "kIOReturnNoPower",
        kIOReturnUnderrun: "kIOReturnUnderrun", kIOReturnOverrun: "kIOReturnOverrun",
        kIOReturnDeviceError: "kIOReturnDeviceError", kIOReturnNoCompletion: "kIOReturnNoCompletion",
        kIOReturnAborted: "kIOReturnAborted", kIOReturnNotResponding: "kIOReturnNotResponding",
        kIOReturnNotFound: "kIOReturnNotFound", kIOReturnInvalid: "kIOReturnInvalid",
        RisoUSB.pipeStalled: "kIOUSBPipeStalled",
    ]

    static func hex(_ d: Data) -> String {
        var zeilen: [String] = []
        let b = [UInt8](d)
        for start in stride(from: 0, to: b.count, by: 16) {
            let teil = b[start..<min(start + 16, b.count)]
            let h = teil.map { String(format: "%02x", $0) }.joined(separator: " ")
            let t = String(teil.map { (0x20...0x7e).contains($0) ? Character(UnicodeScalar($0)) : "." })
            zeilen.append(String(format: "  %04x  ", start) + h.padding(toLength: 48, withPad: " ", startingAt: 0) + "  " + t)
        }
        return zeilen.joined(separator: "\n")
    }

    static func wortlaut(_ d: Data) -> String {
        var s = ""
        for c in d {
            if c == 0x5c { s += "\\\\" }
            else if (0x20...0x7e).contains(c) { s.append(Character(UnicodeScalar(c))) }
            else { s += String(format: "\\x%02x", c) }
        }
        return s
    }

    static func mb(_ n: Int) -> String { String(format: "%.1f MB", Double(n) / 1e6) }
}
