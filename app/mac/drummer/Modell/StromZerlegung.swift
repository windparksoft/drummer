import Foundation

nonisolated enum StromZerlegung {
    static let RS: UInt8 = 0x1E, US: UInt8 = 0x1F, FF: UInt8 = 0x0C
    static let namen: [Character: String] = [
        "z": "Papiermass", "r": "Aufloesung", "C": "Kopien", "J": "Drehung", "G": "Prozess",
        "S": "Geschwindigkeit", "D": "Dichte", "Q": "Option Q", "O": "Option O", "o": "Option o",
        "s": "Bildverarbeitung", "n": "Datenblock", "V": "Zeile", "H": "Spalte", "i": "Bilddaten",
        "M": "Abschluss", "R": "Job",
    ]

    static let ohneDateinamen = "(Dateiname ausgelassen)"

    static func zeilen(_ daten: Data) -> [String] {
        daten.withUnsafeBytes { roh -> [String] in
            let d = roh.bindMemory(to: UInt8.self)
            let n = d.count
            var aus: [String] = []
            var i = 0
            var bild: (start: Int, zeilen: Int, ersteV: Int, letzteV: Int, bytes: Int)?

            func bildEnde() {
                guard let b = bild else { return }
                aus.append(String(format: "%08x  Bildzeilen: %d, Zeile %d bis %d, %d Byte PackBits",
                                  b.start, b.zeilen, b.ersteV, b.letzteV, b.bytes))
                bild = nil
            }

            while i < n {
                let b = d[i]
                if b == FF {
                    bildEnde()
                    aus.append(String(format: "%08x  FF                      ---- Seitenvorschub ----", i))
                    i += 1
                    continue
                }
                if b != RS {
                    bildEnde()
                    var j = i
                    while j < n && d[j] != RS && d[j] != FF { j += 1 }
                    aus.append(String(format: "%08x  <%d rohbytes>", i, j - i))
                    i = j
                    continue
                }
                let start = i
                i += 1
                if i < n && d[i] != UInt8(ascii: "&") {
                    bildEnde()
                    let c = Character(UnicodeScalar(d[i]))
                    i += 1
                    aus.append(String(format: "%08x  1E ", start) + pad(String(c), 3) + " " + pad(namen[c] ?? "?", 22))
                    continue
                }
                i += 1
                var params = ""
                while i < n && d[i] != UInt8(ascii: "&") { params.append(Character(UnicodeScalar(d[i]))); i += 1 }
                i += 1
                guard i < n else { break }
                let c = Character(UnicodeScalar(d[i]))
                i += 1
                let werte = params.split(separator: ";").map { Int($0) ?? 0 }
                let liste = "[" + werte.map(String.init).joined(separator: ", ") + "]"
                let zeile = String(format: "%08x  1E &", start) + params + "&" + pad(String(c), 2) + " "
                    + pad(namen[c] ?? "?", 18) + " " + liste

                switch c {
                case "V", "H", "i":
                    if bild == nil { bild = (start, 0, werte.first ?? 0, werte.first ?? 0, 0) }
                    if c == "V" { bild!.letzteV = werte.first ?? 0 }
                    if c == "i" {
                        let ln = werte.first ?? 0
                        bild!.zeilen += 1
                        bild!.bytes += ln
                        i += ln
                    }
                case "e":
                    bildEnde()
                    let ln = werte.first ?? 0
                    let blob = Array(d[min(i, n)..<min(i + min(ln, 24), n)])
                    i += ln
                    aus.append(zeile + "   -> \(ln) byte struct: " + blob.map { String(format: "%02x", $0) }.joined(separator: " ") + " ...")
                case "n":
                    bildEnde()
                    let ln = werte.first ?? 0
                    let blob = Array(d[min(i, n)..<min(i + min(ln, 70), n)]).map { $0 == US ? UInt8(ascii: "|") : $0 }
                    i += ln
                    if blob.count >= 10, blob[0...4] == ArraySlice(Array("|FILE".utf8)) {
                        aus.append(zeile + "   -> " + pyRepr(Array(blob[0..<10])) + " " + Self.ohneDateinamen)
                    } else {
                        aus.append(zeile + "   -> " + pyRepr(blob) + (ln > 70 ? " ..." : ""))
                    }
                default:
                    bildEnde()
                    aus.append(zeile)
                }
            }
            bildEnde()
            return aus
        }
    }

    private static func pad(_ s: String, _ n: Int) -> String {
        s.count >= n ? s : s + String(repeating: " ", count: n - s.count)
    }

    static func pyRepr(_ b: [UInt8]) -> String {
        let q: UInt8 = b.contains(0x27) && !b.contains(0x22) ? 0x22 : 0x27
        var s = "b" + String(UnicodeScalar(q))
        for c in b {
            switch c {
            case q, 0x5c: s += "\\" + String(UnicodeScalar(c))
            case 0x09: s += "\\t"
            case 0x0a: s += "\\n"
            case 0x0d: s += "\\r"
            case 0x20...0x7e: s.append(Character(UnicodeScalar(c)))
            default: s += String(format: "\\x%02x", c)
            }
        }
        return s + String(UnicodeScalar(q))
    }
}
