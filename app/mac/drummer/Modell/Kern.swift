import CoreGraphics
import Foundation

nonisolated struct Punktbild: Sendable {
    let seite: Int
    let breite, zeilen, bpl: Int
    let xoff, yoff: Int
    let aufloesung: Aufloesung
    let bits: Data
    let tinte: Int
    var trommel = 0

    var deckung: Double { breite * zeilen > 0 ? 100 * Double(tinte) / Double(breite * zeilen) : 0 }
}

nonisolated enum KernFehler: LocalizedError {
    case rasterFehlt(String)
    case kern(String)
    case rastern(Int)
    case abgebrochen

    var errorDescription: String? {
        switch self {
        case .rasterFehlt(let s): String(localized: "Rasterdatei fehlt: \(s)")
        case .kern(let s): s
        case .rastern(let p): String(localized: "Seite \(p) lässt sich nicht rastern (zu wenig Speicher?)")
        case .abgebrochen: String(localized: "Abgebrochen")
        }
    }
}

nonisolated final class KernLauf {
    private var k: OpaquePointer?
    private(set) var strom = Data()
    private(set) var meldungen: [(stufe: Int, text: String)] = []
    private let mitStrom: Bool
    private var punkte = Data()
    private var tinte = 0
    private var zeilen = 0
    private var zeilenbytes = 0
    private var rasterdatei: UnsafeMutablePointer<CChar>?
    private var rasterdatei2: UnsafeMutablePointer<CChar>?
    private let protokoll: Bool
    var abbrechen: () -> Bool = { false }

    init(optionen: riso_optionen, rasterdatei: String? = nil, rasterdatei2: String? = nil,
         jobname: String, host: String,
         zeit: String, screens: String, mitStrom: Bool, protokoll: Bool = false) throws {
        self.mitStrom = mitStrom
        self.protokoll = protokoll
        var o = optionen
        self.rasterdatei = rasterdatei.flatMap { $0.isEmpty ? nil : strdup($0) }
        o.raster = UnsafePointer(self.rasterdatei)
        self.rasterdatei2 = rasterdatei2.flatMap { $0.isEmpty ? nil : strdup($0) }
        o.raster2 = UnsafePointer(self.rasterdatei2)
        let ich = Unmanaged.passUnretained(self).toOpaque()
        let senke: riso_senke? = mitStrom ? { ziel, daten, n in
            let lauf = Unmanaged<KernLauf>.fromOpaque(ziel!).takeUnretainedValue()
            if let daten, n > 0 { lauf.strom.append(daten.assumingMemoryBound(to: UInt8.self), count: n) }
            return 0
        } : nil
        let log: riso_log = { ziel, stufe, text in
            let lauf = Unmanaged<KernLauf>.fromOpaque(ziel!).takeUnretainedValue()
            let t = text.map { String(cString: $0) } ?? ""
            if lauf.protokoll {
                Protokoll.shared.schreib(.kern, t, stufe: stufe >= 2 ? .fehler : stufe == 1 ? .warnung : .info)
            }
            if stufe == 1 && t.contains("_eigen.hft") { return }
            lauf.meldungen.append((Int(stufe), t))
        }
        k = jobname.withCString { j in
            host.withCString { h in
                zeit.withCString { z in
                    var kopf = riso_kopf(jobname: j, hostname: h, zeit: z)
                    return riso_kern_neu(&o, &kopf, screens, senke, ich, log, ich)
                }
            }
        }
        guard k != nil else {
            throw KernFehler.rasterFehlt(meldungen.last?.text ?? screens)
        }
        riso_kern_punkte(k, { ziel, _, bits, bpl in
            let lauf = Unmanaged<KernLauf>.fromOpaque(ziel!).takeUnretainedValue()
            guard let bits else { return -1 }
            if lauf.abbrechen() { return -1 }
            var t = 0
            for i in 0..<bpl { t += bits[i].nonzeroBitCount }
            lauf.tinte += t
            lauf.zeilen += 1
            lauf.punkte.append(bits, count: bpl)
            return 0
        }, ich)
    }

    deinit {
        riso_kern_frei(k)
        free(rasterdatei)
        free(rasterdatei2)
    }

    var rastername: String { String(cString: riso_kern_raster(k)) }
    var rastername2: String { String(cString: riso_kern_raster2(k)) }

    private func fehler() -> KernFehler {
        if abbrechen() { return .abgebrochen }
        let t = meldungen.last { $0.stufe == 2 }?.text ?? String(localized: "Der Kern hat abgebrochen.")
        return .kern(t)
    }

    private func mitMass(_ grau: Graubild, _ f: Papierformat,
                         _ arbeit: (inout riso_seitenmass) -> Int32) -> Int32 {
        f.ppd.withCString { ppd in
            var m = riso_seitenmass()
            m.px_breite = UInt32(grau.breite)
            m.px_hoehe = UInt32(grau.hoehe)
            m.xdpi = UInt32(grau.aufloesung.x)
            m.ydpi = UInt32(grau.aufloesung.y)
            m.format = ppd
            m.blatt_breite_mm = Int32(f.mmBreite)
            m.blatt_hoehe_mm = Int32(f.mmLaenge)
            m.rand_links_pt = f.randLinksPt
            m.rand_oben_pt = f.randObenPt
            m.rand_unten_pt = f.randUntenPt
            m.blatt_breite_pt = Int32(f.ptBreite)
            m.blatt_hoehe_pt = Int32(f.ptLaenge)
            m.ganzes_blatt = 0
            return arbeit(&m)
        }
    }

    func leererAuszug(_ grau: Graubild, format f: Papierformat) throws {
        let rc = mitMass(grau, f) { m in riso_kern_leerer_auszug(k, &m) }
        if rc != 0 { throw fehler() }
        if protokoll { Protokoll.shared.schreib(.auftrag, "  leerer Auszug (leerer Master)") }
    }

    func seite(_ grau: Graubild, format f: Papierformat, vorschauNummer: Int? = nil) throws -> Punktbild {
        if let nummer = vorschauNummer { riso_kern_seitennummer(k, Int32(nummer)) }
        let rc: Int32 = mitMass(grau, f) { m in
            if protokoll {
                Protokoll.shared.schreib(.auftrag, String(
                    format: "  an den Kern: Graubild %u × %u px, %u × %u dpi, Format %@, Blatt %d × %d mm, Ränder links %.2f / oben %.2f / unten %.2f pt",
                    m.px_breite, m.px_hoehe, m.xdpi, m.ydpi, f.ppd, m.blatt_breite_mm, m.blatt_hoehe_mm,
                    m.rand_links_pt, m.rand_oben_pt, m.rand_unten_pt))
            }
            return riso_kern_seite(k, &m)
        }
        if rc != 0 { throw fehler() }
        var b = riso_bildmass()
        riso_kern_bildmass(k, &b)
        if protokoll {
            Protokoll.shared.schreib(.auftrag, String(
                format: "  vom Kern: Seite %d, Punktbild %d × %d Punkte, %d Byte je Zeile, erster Punkt Spalte %d / Zeile %d, %u × %u dpi, Trommel %d",
                b.seite, b.breite, b.zeilen, b.bpl, b.xoff, b.yoff, b.xdpi, b.ydpi, b.trommel))
        }
        punkte = Data(capacity: b.bpl * Int(b.zeilen))
        tinte = 0
        zeilen = 0
        let ok = grau.pixel.withUnsafeBufferPointer { p -> Bool in
            for y in 0..<grau.hoehe {
                if riso_kern_zeile_grau(k, UInt32(y), p.baseAddress! + y * grau.breite) != 0 {
                    return false
                }
            }
            return true
        }
        if !ok || riso_kern_seite_ende(k) != 0 { throw fehler() }
        guard zeilen == Int(b.zeilen) else {
            throw KernFehler.kern("Punktbild hat \(zeilen) statt \(b.zeilen) Zeilen")
        }
        return Punktbild(seite: Int(b.seite), breite: Int(b.breite), zeilen: Int(b.zeilen),
                         bpl: b.bpl, xoff: Int(b.xoff), yoff: Int(b.yoff),
                         aufloesung: Aufloesung(x: Int(b.xdpi), y: Int(b.ydpi)),
                         bits: punkte, tinte: tinte, trommel: Int(b.trommel))
    }

    func ende() throws {
        if riso_kern_ende(k) != 0 { throw fehler() }
    }
}

nonisolated func rasterVerzeichnis() -> String {
    if let s = ProcessInfo.processInfo.environment["RISO_SCREENS"], !s.isEmpty { return s }
    return Bundle.main.resourceURL!.appendingPathComponent("screens").path
}

nonisolated func zeitstempel() -> String {
    if let s = ProcessInfo.processInfo.environment["RISO_TIME"], !s.isEmpty { return s }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy/MM/dd HH:mm"
    return f.string(from: Date())
}
