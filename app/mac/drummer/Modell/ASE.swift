import Foundation

nonisolated enum ASE {
    static func inks(_ liste: [Ink]) -> [Ink] {
        liste.filter { $0.id != Ink.eigenID }
    }

    static let prozessfarben: Set<String> = ["cyan", "magenta", "yellow", "black"]

    static func name(_ ink: Ink) -> String {
        prozessfarben.contains(ink.name.lowercased()) ? "Riso \(ink.name)" : ink.name
    }

    static func daten(_ liste: [Ink]) -> Data {
        let farben = inks(liste)
        var d = Data()
        d.append(contentsOf: Array("ASEF".utf8))
        d.append16(1)
        d.append16(0)
        d.append32(UInt32(farben.count))
        for ink in farben {
            var block = Data()
            let zeichen = Array(name(ink).utf16) + [0]
            block.append16(UInt16(zeichen.count))
            for e in zeichen { block.append16(e) }
            block.append(contentsOf: Array("RGB ".utf8))
            for anteil in [ink.r, ink.g, ink.b] {
                block.append32(Float(anteil).bitPattern)
            }
            block.append16(1)
            d.append16(0x0001)
            d.append32(UInt32(block.count))
            d.append(block)
        }
        return d
    }

    static let dateiname = "drummer Inks.ase"
}

nonisolated private extension Data {
    mutating func append16(_ v: UInt16) {
        append(contentsOf: [UInt8(v >> 8), UInt8(v & 0xff)])
    }

    mutating func append32(_ v: UInt32) {
        append(contentsOf: [UInt8(v >> 24), UInt8((v >> 16) & 0xff), UInt8((v >> 8) & 0xff), UInt8(v & 0xff)])
    }
}
