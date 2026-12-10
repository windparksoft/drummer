import Foundation
import IOKit
@preconcurrency import IOUSBHost

nonisolated enum USBFehler: LocalizedError, Equatable {
    case keinRiso
    case belegt
    case nichtOeffnen(String)
    case keinEndpunkt
    case leer
    case zeitlimit(gesendet: Int, gesamt: Int)
    case verschwunden(gesendet: Int, gesamt: Int)
    case gesperrt(gesendet: Int, gesamt: Int)
    case schreibfehler(String, gesendet: Int, gesamt: Int)
    case abgebrochen(gesendet: Int, gesamt: Int)
    case anderesGeraet(erkannt: String, gerechnet: String)
    case nichtErkannt(String)

    var errorDescription: String? { titel }

    var titel: String {
        switch self {
        case .keinRiso: String(localized: "Kein Riso am USB gefunden")
        case .belegt: String(localized: "Der Riso ist belegt")
        case .nichtOeffnen: String(localized: "Der Riso lässt sich nicht öffnen")
        case .keinEndpunkt: String(localized: "Der Riso bietet keinen Druckkanal an")
        case .leer: String(localized: "Nichts zu senden")
        case .zeitlimit: String(localized: "Der Riso hat nichts mehr angenommen")
        case .verschwunden: String(localized: "Der Riso ist vom USB verschwunden")
        case .gesperrt: String(localized: "Der Riso hat den Druckkanal gesperrt")
        case .schreibfehler: String(localized: "Fehler beim Senden")
        case .abgebrochen: String(localized: "Senden abgebrochen")
        case .anderesGeraet: String(localized: "Ein anderer Riso ist angeschlossen")
        case .nichtErkannt: String(localized: "Gerät nicht erkannt")
        }
    }

    func hinweis(_ profil: Geraeteprofil) -> String {
        switch self {
        case .keinRiso:
            String(localized: "Ist er eingeschaltet und das USB-Kabel gesteckt? Nach längerem Leerlauf schläft er ein und verschwindet vom USB: dann den Riso aus- und einschalten und noch einmal drucken.")
        case .belegt:
            String(localized: "Ein anderes Programm hält ihn fest, meist eine CUPS-Warteschlange für den Riso. Dort die Aufträge löschen und die Warteschlange anhalten (Terminal: lpstat -p zeigt ihren Namen, etwa \(profil.warteschlange); dann cancel -a \(profil.warteschlange) und cupsdisable \(profil.warteschlange)). Hält er danach noch fest: Riso aus- und einschalten.")
        case .nichtOeffnen(let s):
            String(localized: "macOS meldet: \(s). Riso aus- und einschalten und noch einmal versuchen.")
        case .keinEndpunkt:
            String(localized: "Ist das wirklich ein Riso der Reihe \(profil.name) (\(profil.geraete))?")
        case .leer:
            String(localized: "Der Datenstrom ist leer.")
        case .zeitlimit(let g, _) where g == 0:
            String(localized: "Er hat gar nichts angenommen, ein Auftrag ist also nicht angefangen. Druckt er gerade noch? Dann danach neu drucken. Sonst den Riso aus- und einschalten und neu drucken.")
        case .zeitlimit(let g, let n):
            String(localized: "Er hat \(Self.mb(g)) von \(Self.mb(n)) angenommen und hat jetzt einen angefangenen Auftrag. Am Riso abbrechen (Stopp, dann Zurücksetzen); hilft das nicht, aus- und einschalten.")
        case .verschwunden(let g, let n):
            String(localized: "Bei \(Self.mb(g)) von \(Self.mb(n)). Kabel prüfen, Riso aus- und einschalten.")
        case .gesperrt(let g, let n):
            String(localized: "Bei \(Self.mb(g)) von \(Self.mb(n)). Riso aus- und einschalten.")
        case .schreibfehler(let s, let g, let n):
            String(localized: "\(s), bei \(Self.mb(g)) von \(Self.mb(n)).")
        case .abgebrochen(let g, _) where g == 0:
            String(localized: "Es ist nichts beim Riso angekommen.")
        case .abgebrochen(let g, let n):
            String(localized: "Bei \(Self.mb(g)) von \(Self.mb(n)). Am Riso den angefangenen Auftrag abbrechen (Stopp, dann Zurücksetzen).")
        case .anderesGeraet(let erkannt, let gerechnet):
            String(localized: "Gerechnet war der Auftrag für den \(gerechnet), am USB meldet sich ein \(erkannt). Es wurde nichts gesendet. Die App stellt sich jetzt darauf ein; bitte die Vorschau ansehen und noch einmal drucken.")
        case .nichtErkannt(let mdl):
            String(localized: "Die Kennung „\(mdl)“ passt zu keinem Gerät, das drummer kennt. Es wurde nichts gesendet. Bitte oben unter „Gerät“ das Gerät wählen.")
        }
    }

    static func mb(_ n: Int) -> String {
        String(format: "%.1f MB", Double(n) / 1e6)
    }
}

nonisolated struct Geraeteinfo: Sendable, Equatable {
    var kennzahl: UInt64 = 0
    var hersteller, produkt, bcdDevice: Int?
    var herstellerName, produktName, seriennummer: String?
    var speed: Int?
    var speedAlt: Int?
    var ort, adresse: Int?
    var konfiguration, nummer, einstellung, klasse, unterklasse, protokoll, endpunkte: Int?

    init(dienst: io_service_t) {
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(dienst, &id)
        kennzahl = id
        func wert(_ k: String) -> CFTypeRef? {
            IORegistryEntrySearchCFProperty(dienst, kIOServicePlane, k as CFString, kCFAllocatorDefault,
                                            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
        }
        func zahl(_ k: String) -> Int? { (wert(k) as? NSNumber)?.intValue }
        func text(_ k: String...) -> String? {
            for n in k { if let s = wert(n) as? String, !s.isEmpty { return s } }
            return nil
        }
        hersteller = zahl("idVendor")
        produkt = zahl("idProduct")
        bcdDevice = zahl("bcdDevice")
        herstellerName = text("kUSBVendorString", "USB Vendor Name")
        produktName = text("kUSBProductString", "USB Product Name")
        seriennummer = text("kUSBSerialNumberString", "USB Serial Number")
        speed = zahl("USBSpeed")
        speedAlt = zahl("Device Speed")
        ort = zahl("locationID")
        adresse = zahl("USB Address")
        konfiguration = zahl("bConfigurationValue")
        nummer = zahl("bInterfaceNumber")
        einstellung = zahl("bAlternateSetting")
        klasse = zahl("bInterfaceClass")
        unterklasse = zahl("bInterfaceSubClass")
        protokoll = zahl("bInterfaceProtocol")
        endpunkte = zahl("bNumEndpoints")
    }

    static func hex4(_ v: Int?) -> String { v.map { String(format: "0x%04x", $0) } ?? "?" }
    static func z(_ v: Int?) -> String { v.map(String.init) ?? "?" }

    var geschwindigkeit: String {
        let namen = [1: "Full Speed, 12 Mbit/s", 2: "Low Speed, 1,5 Mbit/s", 3: "High Speed, 480 Mbit/s",
                     4: "SuperSpeed, 5 Gbit/s", 5: "SuperSpeed+, 10 Gbit/s", 6: "SuperSpeed+, 20 Gbit/s"]
        let alt = [0: "Low Speed, 1,5 Mbit/s", 1: "Full Speed, 12 Mbit/s", 2: "High Speed, 480 Mbit/s",
                   3: "SuperSpeed, 5 Gbit/s", 4: "SuperSpeed+, 10 Gbit/s", 5: "SuperSpeed+, 20 Gbit/s"]
        var s = speed.flatMap { namen[$0] } ?? speedAlt.flatMap { alt[$0] } ?? "unbekannt"
        s += " (USBSpeed \(Self.z(speed)), Device Speed \(Self.z(speedAlt)))"
        return s
    }

    static func protokollName(_ p: Int?) -> String {
        switch p {
        case 1: "einseitig"
        case 2: "bidirektional"
        case 3: "IEEE 1284.4"
        case 4: "IPP über USB"
        default: "?"
        }
    }

    var zeilen: [String] {
        [
            "Gerät: „\(herstellerName ?? "?")“ / „\(produktName ?? "?")“",
            "Hersteller \(Self.hex4(hersteller)), Produkt \(Self.hex4(produkt)), bcdDevice \(Self.hex4(bcdDevice))",
            "Seriennummer: \(seriennummer.map { "„\($0)“" } ?? "keine")",
            "Geschwindigkeit: \(geschwindigkeit)",
            "Ort \(ort.map { String(format: "0x%08x", $0) } ?? "?"), Adresse \(Self.z(adresse)), Registry-ID \(String(format: "0x%llx", kennzahl))",
            "Konfiguration \(Self.z(konfiguration)), Schnittstelle \(Self.z(nummer)), Einstellung \(Self.z(einstellung))",
            "Klasse \(Self.z(klasse)) / Unterklasse \(Self.z(unterklasse)) / Protokoll \(Self.z(protokoll)) (\(Self.protokollName(protokoll))), \(Self.z(endpunkte)) Endpunkte",
        ]
    }
}

nonisolated final class RisoUSB: @unchecked Sendable {
    static let vendor = 0x1294
    static let stueck = 4096

    private let schnittstelle: IOUSBHostInterface
    private let aus: IOUSBHostPipe
    private let ein: IOUSBHostPipe?
    let produkt: Int
    let nummer: Int
    let info: Geraeteinfo
    private(set) var deskriptoren: [String] = []
    private(set) var gelesenKennung: String?
    let ausAdresse: UInt8
    let einAdresse: UInt8
    private let warteschlange: DispatchQueue
    private let sperre = NSLock()
    private var _abgebrochen = false
    private var _weg = false
    private var leseStopp = false
    private var leseLaeuft = false
    private var lesePuffer: NSMutableData?
    private(set) var rueckkanal = Data()
    private var ausfuehrlich = false
    private var stueckSeit: Date?
    private var stueckNr = 0
    private var stueckBei = 0
    private var stueckGesamt = 0
    private var stockGemeldet = false

    private static func log(_ text: String, _ stufe: ProtokollStufe = .info) {
        Protokoll.shared.schreib(.usb, text, stufe: stufe)
    }
    private static func slog(_ text: String, _ stufe: ProtokollStufe = .info) {
        Protokoll.shared.schreib(.senden, text, stufe: stufe)
    }

    static func passendeDienste() -> [io_service_t] {
        if ProcessInfo.processInfo.environment["RISO_USB_AUS"] == "1" { return [] }
        guard let d = IOServiceMatching("IOUSBHostInterface") else { return [] }
        (d as NSMutableDictionary)[kIOPropertyMatchKey] = [
            "idVendor": vendor,
            "bInterfaceClass": 7,
        ]
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, d, &iter) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iter) }
        var liste: [io_service_t] = []
        while case let s = IOIteratorNext(iter), s != 0 { liste.append(s) }
        return liste
    }

    static func vorhanden() -> Bool { !geraete().isEmpty }

    static func geraete() -> [Geraeteinfo] {
        let d = passendeDienste()
        defer { d.forEach { IOObjectRelease($0) } }
        return d.map { Geraeteinfo(dienst: $0) }
    }

    static func oeffnen() throws -> RisoUSB {
        let dienste = passendeDienste()
        defer { dienste.forEach { IOObjectRelease($0) } }
        guard !dienste.isEmpty else {
            log("Kein Riso am USB (keine Druckerschnittstelle von Hersteller 0x1294)", .warnung)
            throw USBFehler.keinRiso
        }
        log("Öffne den Riso: \(dienste.count) Druckerschnittstelle\(dienste.count == 1 ? "" : "n") gefunden")
        var letzter: USBFehler = .keinRiso
        for dienst in dienste {
            do {
                let u = try RisoUSB(dienst: dienst)
                log("Geöffnet: Schnittstelle \(u.nummer), Produkt \(String(format: "0x%04x", u.produkt))")
                return u
            } catch let f as USBFehler {
                letzter = f
            }
        }
        throw letzter
    }

    static func beschreibung(oeffnen: Bool) -> (text: String, fehler: USBFehler?) {
        let dienste = passendeDienste()
        defer { dienste.forEach { IOObjectRelease($0) } }
        var z = ["Riso-Schnittstellen am USB (Hersteller 0x1294, Druckerklasse 7): "
                 + (dienste.isEmpty ? "keine" : "\(dienste.count)")]
        let profilZeile = Geraetestand.shared.bestimmung.map { $0.protokollText } ?? "Geräteprofil: noch nicht bestimmt"
        guard !dienste.isEmpty else { return ((z + [profilZeile]).joined(separator: "\n"), .keinRiso) }
        var fehler: USBFehler? = oeffnen ? .keinRiso : nil
        for (k, dienst) in dienste.enumerated() {
            z.append("Schnittstelle \(k + 1) von \(dienste.count):")
            z += Geraeteinfo(dienst: dienst).zeilen.map { "  " + $0 }
            guard oeffnen else {
                z.append("  (nicht geöffnet)")
                continue
            }
            do {
                let u = try RisoUSB(dienst: dienst)
                z.append("  Öffnen: frei")
                z += u.beschreibungGeoeffnet().map { "  " + $0 }
                u.schliessen()
                fehler = nil
            } catch let f as USBFehler {
                z.append("  Öffnen: \(f.titel) — \(f.hinweis(Geraetestand.shared.profil))")
                if fehler != nil { fehler = f }
            } catch {
                z.append("  Öffnen: \(error.localizedDescription)")
            }
        }
        z.append(profilZeile)
        return (z.joined(separator: "\n"), fehler)
    }

    init(dienst: io_service_t) throws {
        info = Geraeteinfo(dienst: dienst)
        produkt = info.produkt ?? 0
        let q = DispatchQueue(label: "riso.usb")
        warteschlange = q
        let s: IOUSBHostInterface
        do {
            s = try IOUSBHostInterface(__ioService: dienst, options: [], queue: q,
                                       interestHandler: nil)
        } catch let f as NSError {
            let code = Int32(truncatingIfNeeded: f.code)
            Self.log("Schnittstelle \(Geraeteinfo.z(info.nummer)) lässt sich nicht öffnen: \(Protokoll.io(code))", .warnung)
            if code == kIOReturnExclusiveAccess || code == kIOReturnBusy || code == kIOReturnNotPrivileged {
                throw USBFehler.belegt
            }
            throw USBFehler.nichtOeffnen(Self.ioText(code))
        }
        schnittstelle = s
        nummer = Int(s.interfaceDescriptor.pointee.bInterfaceNumber)

        func b(_ p: UnsafeRawPointer, _ o: Int) -> Int { Int(p.load(fromByteOffset: o, as: UInt8.self)) }
        func w(_ p: UnsafeRawPointer, _ o: Int) -> Int { b(p, o) | b(p, o + 1) << 8 }
        var zeilen: [String] = []
        if let dd = s.deviceDescriptor {
            let p = UnsafeRawPointer(dd)
            zeilen.append(String(format: "Gerätedeskriptor: USB %x.%02x, Klasse %d/%d/%d, EP0 %d Byte, Hersteller 0x%04x, Produkt 0x%04x, bcdDevice 0x%04x, %d Konfiguration%@",
                                 w(p, 2) >> 8, w(p, 2) & 0xff, b(p, 4), b(p, 5), b(p, 6), b(p, 7),
                                 w(p, 8), w(p, 10), w(p, 12), b(p, 17), b(p, 17) == 1 ? "" : "en"))
        }
        let cfg = s.configurationDescriptor
        let cp = UnsafeRawPointer(cfg)
        zeilen.append(String(format: "Konfiguration %d: %d Schnittstelle%@, Attribute 0x%02x (%@), höchstens %d mA",
                             b(cp, 5), b(cp, 4), b(cp, 4) == 1 ? "" : "n", b(cp, 7),
                             b(cp, 7) & 0x40 != 0 ? "eigene Stromversorgung" : "über USB versorgt", b(cp, 8) * 2))
        let ifd = s.interfaceDescriptor
        let ip = UnsafeRawPointer(ifd)
        zeilen.append(String(format: "Schnittstellendeskriptor: Nummer %d, Einstellung %d, Klasse %d/%d/%d, %d Endpunkte",
                             b(ip, 2), b(ip, 3), b(ip, 5), b(ip, 6), b(ip, 7), b(ip, 4)))

        var ausAdr: UInt8 = 0, einAdr: UInt8 = 0
        let typen = ["Control", "Isochron", "Bulk", "Interrupt"]
        var cur = UnsafeRawPointer(ifd).assumingMemoryBound(to: IOUSBDescriptorHeader.self)
        while let ep = IOUSBGetNextEndpointDescriptor(cfg, ifd, cur) {
            let p = UnsafeRawPointer(ep)
            let adr = UInt8(b(p, 2)), attr = b(p, 3)
            zeilen.append(String(format: "Endpunkt 0x%02x: %@ %@, %d Byte je Paket, Intervall %d",
                                 adr, typen[attr & 3], adr & 0x80 != 0 ? "ein" : "aus", w(p, 4) & 0x7ff, b(p, 6)))
            if attr & 3 == 2 {
                if adr & 0x80 != 0 { einAdr = adr } else { ausAdr = adr }
            }
            cur = UnsafeRawPointer(ep).assumingMemoryBound(to: IOUSBDescriptorHeader.self)
        }
        deskriptoren = zeilen
        guard ausAdr != 0, let a = try? s.copyPipe(withAddress: Int(ausAdr)) else {
            Self.log("Kein Bulk-Endpunkt zum Senden:\n" + zeilen.map { "  " + $0 }.joined(separator: "\n"), .fehler)
            s.destroy()
            throw USBFehler.keinEndpunkt
        }
        aus = a
        ausAdresse = ausAdr
        einAdresse = einAdr
        ein = einAdr != 0 ? try? s.copyPipe(withAddress: Int(einAdr)) : nil
    }

    deinit { schliessen() }

    func schliessen() {
        rueckkanalStoppen()
        schnittstelle.destroy()
    }

    static func ioText(_ code: Int32) -> String {
        if let s = mach_error_string(code) { return String(cString: s) + String(format: " (0x%08x)", UInt32(bitPattern: code)) }
        return String(format: "0x%08x", UInt32(bitPattern: code))
    }

    func kennungRoh() -> Data? {
        let puffer = NSMutableData(length: 1024)!
        var n = 0
        let anfrage = IOUSBDeviceRequest(bmRequestType: 0xa1, bRequest: 0, wValue: 0,
                                         wIndex: UInt16(nummer << 8), wLength: 1024)
        guard (try? schnittstelle.__send(anfrage, data: puffer, bytesTransferred: &n, completionTimeout: 2)) != nil,
              n > 2 else { return nil }
        let b = puffer.bytes.assumingMemoryBound(to: UInt8.self)
        let laenge = min(n, (Int(b[0]) << 8) | Int(b[1]))
        guard laenge > 2 else { return nil }
        let d = Data(bytes: b + 2, count: laenge - 2)
        gelesenKennung = String(decoding: d, as: UTF8.self)
        return d
    }

    func kennung() -> String? {
        kennungRoh().map { String(decoding: $0, as: UTF8.self) }
    }

    func portstatus() -> UInt8? {
        let puffer = NSMutableData(length: 1)!
        var n = 0
        let anfrage = IOUSBDeviceRequest(bmRequestType: 0xa1, bRequest: 1, wValue: 0,
                                         wIndex: UInt16(nummer << 8), wLength: 1)
        guard (try? schnittstelle.__send(anfrage, data: puffer, bytesTransferred: &n, completionTimeout: 2)) != nil,
              n == 1 else { return nil }
        return puffer.bytes.assumingMemoryBound(to: UInt8.self)[0]
    }

    func beschreibungGeoeffnet() -> [String] {
        var z = deskriptoren
        if let p = portstatus() {
            z.append(String(format: "Portstatus 0x%02x: %@, %@, %@ (beim Riso immer 0x00, sagt nichts)", p,
                            p & 0x08 != 0 ? "kein Fehler" : "Fehler", p & 0x10 != 0 ? "bereit" : "nicht bereit",
                            p & 0x20 != 0 ? "Papier leer" : "Papier da"))
        } else {
            z.append("Portstatus: nicht lesbar")
        }
        if let k = kennungRoh() {
            z.append("IEEE-1284-Kennung (\(k.count) Byte): \(Protokoll.wortlaut(k))")
        } else {
            z.append("IEEE-1284-Kennung: nicht lesbar")
        }
        z.append("Erkennung: \(erkennung.text)")
        return z
    }

    var erkennung: Geraeteprofil.Erkennung {
        gelesenKennung.map { Geraeteprofil.erkennen(kennung: $0) } ?? .nichtGelesen("Kennung nicht lesbar")
    }

    static func kennungLesen() -> Geraeteprofil.Erkennung {
        do {
            let u = try oeffnen()
            defer { u.schliessen() }
            let k = u.kennungRoh()
            let e = u.erkennung
            log("Kennung zur Erkennung gelesen: \(k.map { Protokoll.wortlaut($0) } ?? "nicht lesbar")\nErkennung: \(e.text)")
            return e
        } catch let f as USBFehler {
            log("Kennung zur Erkennung nicht gelesen: \(f.titel)", .warnung)
            return .nichtGelesen(f.titel)
        } catch {
            return .nichtGelesen(error.localizedDescription)
        }
    }

    private func rueckkanalStarten() {
        guard ein != nil else { return }
        lesePuffer = NSMutableData(length: 512)!
        sperre.withLock { leseStopp = false; leseLaeuft = true }
        lesen()
    }

    private func lesen() {
        guard let ein, let puffer = lesePuffer else { return }
        do {
            try ein.enqueueIORequest(with: puffer, completionTimeout: 0) { [weak self] status, n in
                guard let self, let puffer = self.lesePuffer else { return }
                let (gestoppt, ausf) = self.sperre.withLock { (self.leseStopp, self.ausfuehrlich) }
                if n > 0 {
                    let d = Data(bytes: puffer.bytes, count: n)
                    self.sperre.withLock { self.rueckkanal.append(d) }
                    Self.slog("Rückkanal: \(n) Byte\(status == kIOReturnSuccess ? "" : ", " + Protokoll.io(status))\n" + Protokoll.hex(d))
                } else if ausf || (status != kIOReturnSuccess && !(gestoppt && status == kIOReturnAborted)) {
                    Self.slog("Rückkanal: 0 Byte, \(Protokoll.io(status))\(gestoppt ? " (Lesen beendet)" : "")",
                              status == kIOReturnSuccess || gestoppt ? .detail : .warnung)
                }
                let weiter = !gestoppt && status == kIOReturnSuccess
                if weiter {
                    self.lesen()
                } else {
                    self.sperre.withLock { self.leseLaeuft = false }
                }
            }
        } catch let f as NSError {
            Self.slog("Rückkanal: Lesen ließ sich nicht anstellen: \(Protokoll.io(Int32(truncatingIfNeeded: f.code)))", .warnung)
            sperre.withLock { leseLaeuft = false }
        }
    }

    private func rueckkanalStoppen() {
        guard let ein else { return }
        let lief = sperre.withLock { () -> Bool in
            leseStopp = true
            return leseLaeuft
        }
        if lief { try? ein.__abort(with: .synchronous) }
    }

    func abbrechen() {
        sperre.withLock { _abgebrochen = true }
        try? aus.__abort(with: .asynchronous)
    }

    private var abgebrochen: Bool { sperre.withLock { _abgebrochen } }

    func senden(_ daten: Data, zeitlimit: TimeInterval, nachlauschen: TimeInterval = 3,
                fortschritt: (Int) -> Void) throws {
        guard !daten.isEmpty else {
            Self.slog("Nichts zu senden: der Strom ist leer", .fehler)
            throw USBFehler.leer
        }
        let gesamt = daten.count
        let stuecke = (gesamt + Self.stueck - 1) / Self.stueck
        let ausf = Protokoll.shared.ausfuehrlich
        sperre.withLock { _abgebrochen = false; ausfuehrlich = ausf; rueckkanal = Data() }
        Self.slog("Beginn: \(gesamt) Byte (\(Protokoll.mb(gesamt))) in \(stuecke) Stücken à \(Self.stueck) Byte an Endpunkt "
                  + String(format: "0x%02x", ausAdresse) + ", Zeitlimit je Stück \(Int(zeitlimit)) s, Rückkanal "
                  + (ein != nil ? String(format: "0x%02x", einAdresse) : "keiner")
                  + (ausf ? ", ausführlich" : ""))
        let t0 = Date()
        rueckkanalStarten()
        let waechter = waechterStarten(t0: t0)
        defer {
            waechter.cancel()
            let bis = Date().addingTimeInterval(abgebrochen ? 0.3 : nachlauschen)
            while Date() < bis && !abgebrochen { Thread.sleep(forTimeInterval: 0.1) }
            rueckkanalStoppen()
            let r = sperre.withLock { rueckkanal.count }
            Self.slog(ein == nil ? "Rückkanal: keiner" :
                      r == 0 ? "Rückkanal: nichts gekommen" : "Rückkanal: \(r) Byte insgesamt")
        }
        var gesendet = 0
        var nr = 0
        var naechstesMB = 1_000_000
        let puffer = NSMutableData(length: Self.stueck)!
        while gesendet < gesamt {
            if abgebrochen {
                Self.slog("Abgebrochen vor Stück \(nr + 1), bei \(gesendet) von \(gesamt) Byte", .warnung)
                throw USBFehler.abgebrochen(gesendet: gesendet, gesamt: gesamt)
            }
            let n = min(Self.stueck, gesamt - gesendet)
            guard n > 0 else { break }
            nr += 1
            puffer.length = n
            daten.withUnsafeBytes { q in
                puffer.mutableBytes.copyMemory(from: q.baseAddress! + gesendet, byteCount: n)
            }
            let ts = Date()
            sperre.withLock {
                stueckSeit = ts; stueckNr = nr; stueckBei = gesendet; stueckGesamt = gesamt; stockGemeldet = false
            }
            var uebertragen = 0
            do {
                try aus.__sendIORequest(with: puffer, bytesTransferred: &uebertragen,
                                        completionTimeout: zeitlimit)
            } catch let f as NSError {
                sperre.withLock { stueckSeit = nil }
                let bei = gesendet
                gesendet += max(0, uebertragen)
                let code = Int32(truncatingIfNeeded: f.code)
                let wo = "Stück \(nr) von \(stuecke) (\(n) Byte) bei \(bei) von \(gesamt) Byte, davon \(max(0, uebertragen)) übertragen, "
                    + String(format: "nach %.1f s", Date().timeIntervalSince(ts))
                if abgebrochen {
                    Self.slog("Abgebrochen in \(wo); \(Protokoll.io(code))", .warnung)
                    throw USBFehler.abgebrochen(gesendet: gesendet, gesamt: gesamt)
                }
                Self.slog("\(wo): \(Protokoll.io(code))", .fehler)
                switch code {
                case kIOReturnTimeout:
                    throw USBFehler.zeitlimit(gesendet: gesendet, gesamt: gesamt)
                case kIOReturnNoDevice, kIOReturnNotAttached, kIOReturnNotResponding,
                     kIOReturnOffline, kIOReturnAborted:
                    throw USBFehler.verschwunden(gesendet: gesendet, gesamt: gesamt)
                case Self.pipeStalled:
                    throw USBFehler.gesperrt(gesendet: gesendet, gesamt: gesamt)
                default:
                    throw USBFehler.schreibfehler(Self.ioText(code), gesendet: gesendet, gesamt: gesamt)
                }
            }
            let (stockte, dauer) = sperre.withLock { () -> (Bool, Double) in
                stueckSeit = nil
                return (stockGemeldet, Date().timeIntervalSince(ts))
            }
            if uebertragen <= 0 {
                Self.slog("Stück \(nr) bei \(gesendet) von \(gesamt) Byte mit 0 Byte quittiert", .fehler)
                throw USBFehler.schreibfehler(String(localized: "Stück mit 0 Byte quittiert"),
                                              gesendet: gesendet, gesamt: gesamt)
            }
            if uebertragen != n {
                Self.slog("Stück \(nr): nur \(uebertragen) von \(n) Byte angenommen", .warnung)
            }
            gesendet += uebertragen
            if stockte || dauer > 3 {
                Self.slog(String(format: "Weiter: Stück %d nach %.1f s angenommen, bei %d von %d Byte", nr, dauer, gesendet, gesamt))
            } else if ausf {
                Self.slog(String(format: "Stück %d: %d Byte, jetzt %d von %d, %.1f ms", nr, uebertragen, gesendet, gesamt, dauer * 1000),
                          .detail)
            }
            while gesendet >= naechstesMB && gesendet < gesamt {
                let s = Date().timeIntervalSince(t0)
                Self.slog(String(format: "%@ von %@ (%.0f %%), %.2f MB/s", Protokoll.mb(gesendet), Protokoll.mb(gesamt),
                                 100 * Double(gesendet) / Double(gesamt), s > 0 ? Double(gesendet) / 1e6 / s : 0))
                naechstesMB += 1_000_000
            }
            fortschritt(gesendet)
        }
        let s = Date().timeIntervalSince(t0)
        Self.slog(String(format: "Fertig: %d Byte in %d Stücken, %.1f s, %.2f MB/s", gesendet, nr, s,
                         s > 0 ? Double(gesendet) / 1e6 / s : 0))
    }

    private func waechterStarten(t0: Date) -> DispatchSourceTimer {
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        t.schedule(deadline: .now() + 0.5, repeating: 0.5)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let meldung = self.sperre.withLock { () -> String? in
                guard let seit = self.stueckSeit, !self.stockGemeldet, Date().timeIntervalSince(seit) > 3 else { return nil }
                self.stockGemeldet = true
                return "Stockt: seit 3 s nimmt der Riso nichts an (Stück \(self.stueckNr), bei \(self.stueckBei) von \(self.stueckGesamt) Byte, "
                    + String(format: "%.1f s nach Beginn)", Date().timeIntervalSince(t0))
            }
            if let meldung { Self.slog(meldung, .warnung) }
        }
        t.resume()
        return t
    }

    static let pipeStalled = Int32(bitPattern: 0xe000_404f)
}
