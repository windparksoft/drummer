import CoreGraphics
import Foundation

nonisolated struct Graubild: Sendable {
    let breite, hoehe: Int
    let aufloesung: Aufloesung
    let pixel: [UInt8]
}

nonisolated enum Raster {
    static let xdpi = Double(Aufloesung.ez.x), ydpi = Double(Aufloesung.ez.y)

    static func seitengroesse(_ seite: CGPDFPage) -> CGSize {
        let r = seite.getBoxRect(.cropBox)
        return seite.rotationAngle % 180 != 0 ? CGSize(width: r.height, height: r.width) : r.size
    }

    static func gedrehteGroesse(_ seite: CGPDFPage, drehung: Int) -> CGSize {
        let g = seitengroesse(seite)
        return drehung % 180 != 0 ? CGSize(width: g.height, height: g.width) : g
    }

    static func wirksam(_ seite: CGPDFPage, format f: Papierformat,
                        layout: Layout) -> (layout: Layout, groesse: CGSize) {
        let l = layout.wirksam(seite: seitengroesse(seite), format: f)
        return (l, gedrehteGroesse(seite, drehung: l.drehung))
    }

    struct Lage: Sendable {
        var massstab: Double
        var ursprung: CGPoint
        var groesse: CGSize
        var amUrsprung: Bool
    }

    static func lage(seite g: CGSize, format f: Papierformat, layout: Layout) -> Lage {
        let bpt = f.breitePt, hpt = f.laengePt
        let passt = f.passt(g)
        let einpassen = min(bpt / g.width, hpt / g.height)
        var s = 1.0
        var amUrsprung = false
        switch layout.skalierung {
        case .wieRisoDruck:
            s = passt ? 1 : einpassen
            amUrsprung = passt
        case .nurVerkleinern:
            s = passt ? 1 : min(1, einpassen)
            amUrsprung = passt
        case .einpassen:
            s = einpassen
        case .original:
            amUrsprung = passt
        case .prozent(let p):
            s = p / 100
            amUrsprung = passt && p == 100
        }
        var o = CGPoint.zero
        if !amUrsprung {
            o = CGPoint(x: (bpt - g.width * s) / 2, y: (hpt - g.height * s) / 2)
        }
        o.x += layout.versatzX * 72 / 25.4
        o.y -= layout.versatzY * 72 / 25.4
        return Lage(massstab: s, ursprung: o,
                    groesse: CGSize(width: g.width * s, height: g.height * s),
                    amUrsprung: amUrsprung)
    }

    struct Strich: Sendable {
        var von, bis: CGPoint
    }

    struct Anordnung: Sendable {
        var lagen: [Lage]
        var marken: [Strich]
        var massstab: Double { lagen.first?.massstab ?? 1 }
        var umriss: CGRect {
            lagen.reduce(CGRect.null) { $0.union(CGRect(origin: $1.ursprung, size: $1.groesse)) }
        }
    }

    static let mm = 72 / 25.4
    static let markeLuft = 1.5 * mm, markeLaenge = 4.5 * mm, markeBreite = 0.5
    static var markeRand: Double { markeLuft + markeLaenge }

    static func druckbereich(_ f: Papierformat) -> CGRect {
        CGRect(x: f.randLinksPt, y: f.randUntenPt,
               width: Double(f.rasterBreite) * 72 / xdpi, height: Double(f.rasterHoehe) * 72 / ydpi)
    }

    static func nutzflaeche(_ f: Papierformat, schnittmarken: Bool) -> CGRect {
        let b = f.breitePt, h = f.laengePt
        guard schnittmarken else { return CGRect(x: 0, y: 0, width: b, height: h) }
        let d = druckbereich(f)
        let hb = max(1, min(b / 2 - d.minX, d.maxX - b / 2) - markeRand)
        let hh = max(1, min(h / 2 - d.minY, d.maxY - h / 2) - markeRand)
        return CGRect(x: b / 2 - hb, y: h / 2 - hh, width: 2 * hb, height: 2 * hh)
    }

    static func gittergroesse(seite g: CGSize, nutzen n: Nutzen) -> CGSize {
        let c = Double(n.spalten), r = Double(n.reihen), a = n.abstand * mm
        return CGSize(width: c * g.width + (c - 1) * a, height: r * g.height + (r - 1) * a)
    }

    static func anordnung(seite g: CGSize, format f: Papierformat, layout: Layout) -> Anordnung {
        let n = layout.nutzen
        if n.einfach {
            return Anordnung(lagen: [lage(seite: g, format: f, layout: layout)], marken: [])
        }
        let c = Double(n.spalten), r = Double(n.reihen), abstand = n.abstand * mm
        let flaeche = nutzflaeche(f, schnittmarken: n.schnittmarken)
        let voll = gittergroesse(seite: g, nutzen: n)
        let einpassen = max(0.01, min((flaeche.width - (c - 1) * abstand) / (c * g.width),
                                      (flaeche.height - (r - 1) * abstand) / (r * g.height)))
        let passt = voll.width <= flaeche.width + 2 * mm && voll.height <= flaeche.height + 2 * mm
        var s: Double
        switch layout.skalierung {
        case .wieRisoDruck: s = passt ? 1 : einpassen
        case .nurVerkleinern: s = passt ? 1 : min(1, einpassen)
        case .einpassen: s = einpassen
        case .original: s = 1
        case .prozent(let p): s = p / 100
        }
        let zelle = CGSize(width: g.width * s, height: g.height * s)
        let gitter = CGSize(width: c * zelle.width + (c - 1) * abstand,
                            height: r * zelle.height + (r - 1) * abstand)
        let o = CGPoint(x: flaeche.midX - gitter.width / 2 + layout.versatzX * mm,
                        y: flaeche.midY - gitter.height / 2 - layout.versatzY * mm)
        var lagen: [Lage] = []
        for j in 0..<n.reihen {
            for i in 0..<n.spalten {
                let p = CGPoint(x: o.x + Double(i) * (zelle.width + abstand),
                                y: o.y + Double(n.reihen - 1 - j) * (zelle.height + abstand))
                lagen.append(Lage(massstab: s, ursprung: p, groesse: zelle, amUrsprung: false))
            }
        }
        var marken: [Strich] = []
        if n.schnittmarken {
            func schnitte(_ start: Double, _ schritt: Double, _ laenge: Double, _ anzahl: Int) -> [Double] {
                var w: [Double] = []
                for k in 0..<anzahl {
                    for x in [start + Double(k) * schritt, start + Double(k) * schritt + laenge]
                    where !w.contains(where: { abs($0 - x) < 0.01 }) {
                        w.append(x)
                    }
                }
                return w
            }
            let unten = o.y, oben = o.y + gitter.height, links = o.x, rechts = o.x + gitter.width
            for x in schnitte(o.x, zelle.width + abstand, zelle.width, n.spalten) {
                marken.append(Strich(von: CGPoint(x: x, y: oben + markeLuft), bis: CGPoint(x: x, y: oben + markeRand)))
                marken.append(Strich(von: CGPoint(x: x, y: unten - markeLuft), bis: CGPoint(x: x, y: unten - markeRand)))
            }
            for y in schnitte(o.y, zelle.height + abstand, zelle.height, n.reihen) {
                marken.append(Strich(von: CGPoint(x: links - markeLuft, y: y), bis: CGPoint(x: links - markeRand, y: y)))
                marken.append(Strich(von: CGPoint(x: rechts + markeLuft, y: y), bis: CGPoint(x: rechts + markeRand, y: y)))
            }
        }
        return Anordnung(lagen: lagen, marken: marken)
    }

    static func seite(_ seite: CGPDFPage, format f: Papierformat, layout: Layout,
                      aufloesung aufl: Aufloesung) -> Graubild? {
        let layout = layout.wirksam(seite: seitengroesse(seite), format: f)
        let (w, h) = f.rastermass(aufl)
        let n = w * h
        guard let rgb = CGColorSpace(name: "kCGColorSpaceGenericRGB" as CFString) else { return nil }
        let px = UnsafeMutablePointer<UInt8>.allocate(capacity: n * 4)
        defer { px.deallocate() }
        px.initialize(repeating: 0xff, count: n * 4)
        guard let cg = CGContext(data: px, width: w, height: h, bitsPerComponent: 8,
                                 bytesPerRow: w * 4, space: rgb,
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        cg.interpolationQuality = .high
        cg.setShouldAntialias(false)
        cg.setRenderingIntent(.defaultIntent)

        cg.scaleBy(x: Double(aufl.x) / 72, y: Double(aufl.y) / 72)
        cg.translateBy(x: -f.randLinksPt, y: -f.randUntenPt)

        let g0 = seitengroesse(seite)
        let g = gedrehteGroesse(seite, drehung: layout.drehung)
        let a = anordnung(seite: g, format: f, layout: layout)
        for l in a.lagen {
            cg.saveGState()
            if l.ursprung != .zero {
                cg.translateBy(x: l.ursprung.x, y: l.ursprung.y)
            }
            cg.scaleBy(x: l.massstab, y: l.massstab)
            switch layout.drehung {
            case 90: cg.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: g0.width))
            case 180: cg.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: g0.width, ty: g0.height))
            case 270: cg.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: g0.height, ty: 0))
            default: break
            }
            cg.concatenate(seite.getDrawingTransform(.cropBox,
                                                     rect: CGRect(origin: .zero, size: g0),
                                                     rotate: 0, preserveAspectRatio: false))
            cg.drawPDFPage(seite)
            cg.restoreGState()
        }
        if !a.marken.isEmpty {
            cg.setStrokeColor(red: 0, green: 0, blue: 0, alpha: 1)
            cg.setLineWidth(markeBreite)
            cg.setLineCap(.butt)
            for m in a.marken {
                cg.move(to: m.von)
                cg.addLine(to: m.bis)
            }
            cg.strokePath()
        }
        cg.flush()

        let grau = [UInt8](unsafeUninitializedCapacity: n) { ziel, anzahl in
            for i in 0..<n {
                let q = px + 4 * i
                let summe = 299 * Int(q[0]) + 587 * Int(q[1]) + 114 * Int(q[2]) + 500
                ziel[i] = UInt8(summe / 1000)
            }
            anzahl = n
        }
        return Graubild(breite: w, hoehe: h, aufloesung: aufl, pixel: grau)
    }

    static func lagen(_ seite: CGPDFPage, format f: Papierformat, layout: Layout,
                      aufloesung aufl: Aufloesung) -> (matrizen: [CGAffineTransform], marken: [Strich]) {
        let layout = layout.wirksam(seite: seitengroesse(seite), format: f)
        var blatt = CGAffineTransform(scaleX: Double(aufl.x) / 72, y: Double(aufl.y) / 72)
        blatt = CGAffineTransform(translationX: -f.randLinksPt, y: -f.randUntenPt).concatenating(blatt)
        let g0 = seitengroesse(seite)
        let g = gedrehteGroesse(seite, drehung: layout.drehung)
        let a = anordnung(seite: g, format: f, layout: layout)
        let drehen: CGAffineTransform = switch layout.drehung {
        case 90: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: g0.width)
        case 180: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: g0.width, ty: g0.height)
        case 270: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: g0.height, ty: 0)
        default: .identity
        }
        let matrizen = a.lagen.map { l -> CGAffineTransform in
            var t = blatt
            if l.ursprung != .zero { t = CGAffineTransform(translationX: l.ursprung.x, y: l.ursprung.y).concatenating(t) }
            t = CGAffineTransform(scaleX: l.massstab, y: l.massstab).concatenating(t)
            return drehen.concatenating(t)
        }
        return (matrizen, a.marken)
    }

    static func markenZeichnen(_ marken: [Strich], in px: inout [UInt8], breite w: Int, hoehe h: Int,
                               format f: Papierformat, aufloesung aufl: Aufloesung) {
        guard !marken.isEmpty else { return }
        px.withUnsafeMutableBytes { roh in
            guard let cg = CGContext(data: roh.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                     bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            cg.setShouldAntialias(false)
            cg.scaleBy(x: Double(aufl.x) / 72, y: Double(aufl.y) / 72)
            cg.translateBy(x: -f.randLinksPt, y: -f.randUntenPt)
            cg.setStrokeColor(gray: 0, alpha: 1)
            cg.setLineWidth(markeBreite)
            cg.setLineCap(.butt)
            for m in marken {
                cg.move(to: m.von)
                cg.addLine(to: m.bis)
            }
            cg.strokePath()
            cg.flush()
        }
    }
}
