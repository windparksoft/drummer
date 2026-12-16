import AppKit
import SwiftUI

struct Blattbereich: View {
    @Environment(AppModell.self) private var m
    @Environment(\.wp) private var wp
    @AppStorage("lupeAn") private var lupeAn = true
    @AppStorage("lupenStufe") private var lupenStufe = 2
    @State private var lupenMitte: CGPoint?
    @State private var lupeFest = false
    @State private var ptJeMM: Double?
    @State private var ecke = Ecke.obenRechts
    @State private var bereichGroesse = CGSize.zero
    @State private var lupenGroesse = CGSize.zero
    @State private var lupenRahmen: CGRect?
    @State private var ueberstand: Ueberstand?
    @State private var zoom = 1.0
    @State private var versatz = CGSize.zero
    @State private var passendK: Double?

    static let raum = "blattbereich"
    static let rand = EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)

    var body: some View {
        VStack(spacing: 0) {
            bereich
            WPLinie(farbe: wp.linie)
            wpLeiste(wp)
        }
    }

    private var lupeZeigen: Bool { lupeAn && m.probeblatt == nil }

    private func probeRahmen(_ v: Vorschau) -> ProbeRahmen? {
        guard let p = m.probeblatt, let a = m.probeblattAnordnung, a.format == v.format,
              a.aufloesung == v.punkte.aufloesung else { return nil }
        let o = a.ausschnitt(mitte: p.mitte, punkte: v.punkte)
        return ProbeRahmen(rahmen: CGRect(x: o.x, y: o.y, width: a.breite, height: a.hoehe)) { neu in
            let x = Int(neu.x.rounded()) - a.breite / 2, y = Int(neu.y.rounded()) - a.hoehe / 2
            let g = a.ausschnitt(mitte: a.mitte(x: x, y: y, punkte: v.punkte), punkte: v.punkte)
            m.probeblatt?.mitte = a.mitte(x: g.x, y: g.y, punkte: v.punkte)
        }
    }

    private var bereich: some View {
        ZStack {
            if let v = m.vorschau {
                Blatt(vorschau: v, lupeAn: lupeZeigen, probe: probeRahmen(v),
                      zeile: Lupe.zeilenhoehe(lupenStufe, aufloesung: v.punkte.aufloesung, ptJeMM: ptJeMM),
                      lupenMitte: $lupenMitte, lupeFest: $lupeFest, ueberstand: ueberstand,
                      kopfUnten: m.rechenDruck.drehen180,
                      zoom: $zoom, versatz: $versatz, passendK: $passendK, ptJeMM: ptJeMM)
                    .padding(Self.rand)
                    .opacity(m.vorschauLaeuft ? 0.85 : 1)
            } else if let f = m.vorschauFehler {
                ContentUnavailableView("Keine Vorschau", systemImage: "exclamationmark.triangle",
                                       description: Text(f))
            } else {
                ProgressView("Rechne die Vorschau …")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .contentShape(Rectangle())
        .coordinateSpace(.named(Self.raum))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { bereichGroesse = $0 }
        .overlay(alignment: ecke.ausrichtung) {
            if lupeZeigen, let v = m.vorschau {
                let z = Lupe.zeilenhoehe(lupenStufe, aufloesung: v.punkte.aufloesung, ptJeMM: ptJeMM)
                Lupe(vorschau: v, stufe: lupenStufe, zeile: z, fest: lupeFest,
                     mitte: lupenMitte ?? CGPoint(x: v.punkte.breite / 2, y: v.punkte.zeilen / 2),
                     ansichtDrehung: Blatt.ansichtDrehung(v))
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { lupenGroesse = $0 }
                    .padding(Ecke.rand)
                    .allowsHitTesting(false)
            }
        }
        .onPreferenceChange(LupenRahmenSchluessel.self) { r in
            MainActor.assumeIsolated { lupenRahmen = r }
        }
        .onChange(of: lupenRahmen) { eckeWaehlen() }
        .onChange(of: bereichGroesse) { eckeWaehlen() }
        .onChange(of: lupenGroesse) { eckeWaehlen() }
        .background(wp.nebel)
        .background(BildschirmMesser { ptJeMM = $0 })
        .onChange(of: m.vorschau?.format, initial: true) {
            lupenMitte = nil
            lupeFest = false
            #if DEBUG
            lupeFuerFotoFeststellen()
            #endif
        }
        .onChange(of: m.url) {
            zoom = 1
            versatz = .zero
        }
        .task(id: ueberstandSchluessel) { await ueberstandRechnen() }
    }

    @ViewBuilder private var zoomRegler: some View {
        if m.vorschau != nil, let k = passendK {
            let pt = ptJeMM ?? Lupe.rueckfallPtJeMM
            let zoomMax = max(1, Blatt.hoechsteEchtgroesse * pt / max(k, 0.01))
            let jetzt = min(zoom, zoomMax)
            let prozent = k * jetzt / pt
            let text = Text(prozent, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit()
            let zahl = text
                .font(.system(size: 12))
                .foregroundStyle(wp.tinte)
                .frame(minWidth: 34)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                zoomSetzen(jetzt > 1.001 ? 1 : pt / k, hoechstens: zoomMax)
            }
            .help(ptJeMM != nil
                  ? String(localized: "Vergrößerung; 100 % ist Echtgröße. Doppelklick wechselt zwischen ganzem Blatt und 100 %.")
                  : String(localized: "Vergrößerung; 100 % ist ungefähr Echtgröße (Bildschirmgröße unbekannt). Doppelklick wechselt zwischen ganzem Blatt und 100 %."))
            .accessibilityLabel(Text("Vergrößerung"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text("Ganzes Blatt zeigen")) { zoomSetzen(1, hoechstens: zoomMax) }
            .accessibilityAction(named: Text("Echtgröße zeigen")) { zoomSetzen(pt / k, hoechstens: zoomMax) }
            let kleiner = zoomKnopf("minus", aus: jetzt <= 1.001) {
                let p = Self.zoomStufen.last { $0 < prozent * 0.999 } ?? 0
                zoomSetzen(p * pt / k, hoechstens: zoomMax)
            }
            .help("Verkleinern")
            .accessibilityLabel(Text("Verkleinern"))
            let groesser = zoomKnopf("plus", aus: jetzt >= zoomMax * 0.999) {
                let p = Self.zoomStufen.first { $0 > prozent * 1.001 } ?? .infinity
                zoomSetzen(p * pt / k, hoechstens: zoomMax)
            }
            .help("Vergrößern")
            .accessibilityLabel(Text("Vergrößern"))
            kleiner
            zahl
            groesser
        }
    }

    static let zoomStufen: [Double] = [0.1, 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8, 12, 16]

    private func zoomKnopf(_ symbol: String, aus: Bool, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(wp.leise)
        .opacity(aus ? 0.35 : 1)
        .disabled(aus)
    }

    private func zoomSetzen(_ ziel: Double, hoechstens: Double) {
        let alt = min(zoom, hoechstens)
        let neu = min(max(1, ziel), hoechstens)
        let f = neu / max(alt, 0.0001)
        withAnimation(.easeInOut(duration: 0.2)) {
            zoom = neu
            versatz = neu <= 1 ? .zero : CGSize(width: versatz.width * f, height: versatz.height * f)
        }
    }

    private var fussInhalt: some View {
        HStack(spacing: 12) {
            if m.vorschauLaeuft {
                ProgressView().controlSize(.small)
                Text("Rechne …")
            }
            if let v = m.vorschau {
                if let b = v.blatt {
                    Text(blattText(v, b))
                } else {
                    Text("Seite \(v.seite) · \(v.format.name) · Deckung \(v.punkte.deckung, format: .number.precision(.fractionLength(1))) %")
                }
            }
        }
    }

    private func wpLeiste(_ f: WPFarben) -> some View {
        HStack(spacing: 12) {
            fussInhalt
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(f.leise)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if m.vorschau != nil {
                if m.druckansichtAn {
                    ViewThatFits(in: .horizontal) {
                        BlattWerkzeuge().fixedSize()
                        BlattWerkzeuge(knapp: true).fixedSize()
                    }
                    .layoutPriority(1)
                } else {
                    BlattWerkzeuge()
                        .fixedSize()
                }
                HStack(spacing: 2) { zoomRegler }
                    .fixedSize()
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(f.papier)
    }

    private func blattText(_ v: Vorschau, _ b: Zweifarbblatt) -> String {
        func p(_ d: Double) -> String { d.formatted(.number.precision(.fractionLength(1))) }
        if b.farbig {
            let seiten = (m.farbBlatt ? Array(Set(b.seiten)).sorted() : b.seiten).map(String.init).joined(separator: " + ")
            var d1 = p(v.punkte.deckung)
            var d2 = b.punkte2.map { p($0.deckung) } ?? "–"
            if m.blattStellen(b.nummer)[0] == nil { (d1, d2) = ("–", d1) }
            return String(localized: "Blatt \(b.nummer) (Seite \(seiten)) · \(v.format.name) · Deckung \(d1) % und \(d2) %")
        }
        let t = v.punkte.trommel
        return String(localized: "Blatt \(b.nummer), Trommel \(t) (Seite \(v.seite)) · \(v.format.name) · Deckung \(p(v.punkte.deckung)) %")
    }

    private func eckeWaehlen() {
        guard let r = lupenRahmen, lupenGroesse != .zero, bereichGroesse != .zero else { return }
        let frei = r.insetBy(dx: -8, dy: -8)
        func verdeckt(_ e: Ecke) -> Double {
            let s = e.rechteck(bereich: bereichGroesse, lupe: lupenGroesse, rand: Ecke.rand).intersection(frei)
            return s.isNull ? 0 : s.width * s.height
        }
        guard verdeckt(ecke) > 0 else { return }
        let neu = Ecke.allCases.min { verdeckt($0) < verdeckt($1) } ?? ecke
        if neu != ecke {
            withAnimation(.easeInOut(duration: 0.2)) { ecke = neu }
        }
    }

    private var ueberstandSchluessel: UeberstandSchluessel? {
        guard let v = m.vorschau else { return nil }
        let bereich = Self.sichtbereich(v.format, v.anordnung)
        guard bereich != v.format.blattPt else { return nil }
        return UeberstandSchluessel(url: m.url, seiten: v.blatt.map { $0.farbig ? $0.seiten : [v.seite] } ?? [v.seite],
                                    drehung: v.drehung, anordnung: v.anordnung, bereich: bereich)
    }

    private func ueberstandRechnen() async {
        guard let s = ueberstandSchluessel, let doc = m.dokument else {
            ueberstand = nil
            return
        }
        let seiten = s.seiten.compactMap { doc.page(at: $0).map(SeitenRef.init) }
        let drehung = s.drehung, anordnung = s.anordnung, bereich = s.bereich
        let bild = await Task.detached(priority: .userInitiated) {
            Self.ueberstandBild(seiten: seiten, drehung: drehung, anordnung: anordnung, bereich: bereich)
        }.value
        guard !Task.isCancelled else { return }
        ueberstand = bild.map { Ueberstand(bild: $0, bereich: s.bereich) }
    }

    static func sichtbereich(_ f: Papierformat, _ a: Raster.Anordnung) -> CGRect {
        let blatt = f.blattPt
        let umriss = a.umriss
        guard !umriss.isNull, !blatt.insetBy(dx: -0.5, dy: -0.5).contains(umriss) else { return blatt }
        let grenze = blatt.insetBy(dx: -blatt.width / 2, dy: -blatt.height / 2)
        return blatt.union(umriss.intersection(grenze))
    }

    nonisolated static func ueberstandBild(seiten: [SeitenRef], drehung: Int, anordnung: Raster.Anordnung,
                                           bereich: CGRect) -> CGImage? {
        let s = 2400 / max(bereich.width, bereich.height)
        let w = max(1, Int((bereich.width * s).rounded(.up))), h = max(1, Int((bereich.height * s).rounded(.up)))
        guard let farbraum = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                 space: farbraum, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        cg.interpolationQuality = .high
        cg.scaleBy(x: s, y: s)
        cg.translateBy(x: -bereich.minX, y: -bereich.minY)
        for l in anordnung.lagen {
            cg.setFillColor(CGColor(gray: 1, alpha: 1))
            cg.fill(CGRect(origin: l.ursprung, size: l.groesse))
            for ref in seiten {
                let g0 = Raster.seitengroesse(ref.seite)
                cg.saveGState()
                cg.clip(to: CGRect(origin: l.ursprung, size: l.groesse))
                cg.translateBy(x: l.ursprung.x, y: l.ursprung.y)
                cg.scaleBy(x: l.massstab, y: l.massstab)
                switch drehung {
                case 90: cg.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: g0.width))
                case 180: cg.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: g0.width, ty: g0.height))
                case 270: cg.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: g0.height, ty: 0))
                default: break
                }
                cg.concatenate(ref.seite.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: g0),
                                                             rotate: 0, preserveAspectRatio: false))
                cg.drawPDFPage(ref.seite)
                cg.restoreGState()
            }
        }
        return cg.makeImage()
    }

    #if DEBUG
    private func lupeFuerFotoFeststellen() {
        guard let v = m.vorschau,
              let t = ProcessInfo.processInfo.environment["RISO_LUPE_FEST"] else { return }
        let z = t.split(separator: ",").compactMap { Double($0) }
        guard z.count == 2 else { return }
        let pb = v.punkte
        lupenMitte = CGPoint(x: z[0] / 25.4 * Double(pb.aufloesung.x) - Double(pb.xoff),
                             y: z[1] / 25.4 * Double(pb.aufloesung.y) - Double(pb.yoff))
        lupeFest = true
    }
    #endif
}

private extension Papierformat {
    var blattPt: CGRect { CGRect(x: 0, y: 0, width: breitePt, height: laengePt) }
}

private nonisolated struct Ueberstand: @unchecked Sendable {
    let bild: CGImage
    let bereich: CGRect
}

private struct UeberstandSchluessel: Equatable {
    let url: URL?
    let seiten: [Int]
    let drehung: Int
    let anordnung: Raster.Anordnung
    let bereich: CGRect

    static func == (a: Self, b: Self) -> Bool {
        a.url == b.url && a.seiten == b.seiten && a.drehung == b.drehung && a.bereich == b.bereich
            && a.anordnung.lagen.map { CGRect(origin: $0.ursprung, size: $0.groesse) }
                == b.anordnung.lagen.map { CGRect(origin: $0.ursprung, size: $0.groesse) }
    }
}

private struct LupenRahmenSchluessel: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

private enum Ecke: CaseIterable {
    case obenRechts, obenLinks, untenRechts, untenLinks

    static let rand = EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)

    var ausrichtung: Alignment {
        switch self {
        case .obenRechts: .topTrailing
        case .obenLinks: .topLeading
        case .untenRechts: .bottomTrailing
        case .untenLinks: .bottomLeading
        }
    }

    func rechteck(bereich b: CGSize, lupe l: CGSize, rand r: EdgeInsets) -> CGRect {
        let links = self == .obenLinks || self == .untenLinks
        let oben = self == .obenRechts || self == .obenLinks
        return CGRect(x: links ? r.leading : b.width - r.trailing - l.width,
                      y: oben ? r.top : b.height - r.bottom - l.height,
                      width: l.width, height: l.height)
    }
}

private struct BildschirmMesser: NSViewRepresentable {
    let gemessen: (Double?) -> Void

    func makeNSView(context: Context) -> MessAnsicht {
        let v = MessAnsicht()
        v.gemessen = gemessen
        return v
    }

    func updateNSView(_ v: MessAnsicht, context: Context) { v.gemessen = gemessen }

    final class MessAnsicht: NSView {
        var gemessen: ((Double?) -> Void)?
        private var beobachter: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            beobachter.forEach { NotificationCenter.default.removeObserver($0) }
            beobachter = []
            guard let w = window else { return }
            let nc = NotificationCenter.default
            for (name, objekt) in [(NSWindow.didChangeScreenNotification, w as AnyObject),
                                   (NSWindow.didChangeBackingPropertiesNotification, w as AnyObject),
                                   (NSApplication.didChangeScreenParametersNotification, NSApp as AnyObject)] {
                beobachter.append(nc.addObserver(forName: name, object: objekt, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.melden() }
                })
            }
            melden()
        }

        private func melden() {
            let wert = Self.ptJeMM(window?.screen)
            DispatchQueue.main.async { [weak self] in self?.gemessen?(wert) }
        }

        static func ptJeMM(_ s: NSScreen?) -> Double? {
            guard let s, let nr = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            let mm = CGDisplayScreenSize(CGDirectDisplayID(nr.uint32Value))
            guard mm.width > 50, mm.height > 50 else { return nil }
            let wert = ((s.frame.width * s.frame.height) / (mm.width * mm.height)).squareRoot()
            return (1.5...10).contains(wert) ? wert : nil
        }
    }
}

private struct Blatt: View {
    @Environment(\.wp) private var wp
    let vorschau: Vorschau
    let lupeAn: Bool
    let probe: ProbeRahmen?
    let zeile: Double
    @Binding var lupenMitte: CGPoint?
    @Binding var lupeFest: Bool
    let ueberstand: Ueberstand?
    let kopfUnten: Bool
    @Binding var zoom: Double
    @Binding var versatz: CGSize
    @Binding var passendK: Double?
    let ptJeMM: Double?

    @Environment(\.displayScale) private var displayScale
    @State private var detail: Detail?
    @State private var griff: CGSize?
    #if DEBUG
    @State private var fotoZoomGesetzt = false
    #endif

    static let hoechsteEchtgroesse = 16.0

    static let ueberstandDeckkraft = 0.25

    private func seitenrandFarbe(_ l: Raster.Lage, format f: Papierformat) -> Color {
        let ueberPt = max(0, -l.ursprung.x, -l.ursprung.y,
                          l.ursprung.x + l.groesse.width - f.breitePt,
                          l.ursprung.y + l.groesse.height - f.laengePt)
        return ueberPt * 25.4 / 72 > 0.5 ? wp.warnung : WPFarben.blattTinte.opacity(0.4)
    }

    static func ansichtDrehung(_ v: Vorschau) -> Int { (360 - v.drehung % 360) % 360 }

    static func gedreht(_ p: CGPoint, _ d: Int, w: Double, h: Double) -> CGPoint {
        switch d {
        case 90: CGPoint(x: h - p.y, y: p.x)
        case 180: CGPoint(x: w - p.x, y: h - p.y)
        case 270: CGPoint(x: p.y, y: w - p.x)
        default: p
        }
    }
    static func zurueck(_ p: CGPoint, _ d: Int, w: Double, h: Double) -> CGPoint {
        switch d {
        case 90: CGPoint(x: p.y, y: h - p.x)
        case 180: CGPoint(x: w - p.x, y: h - p.y)
        case 270: CGPoint(x: w - p.y, y: p.x)
        default: p
        }
    }
    static func gedreht(_ r: CGRect, _ d: Int, w: Double, h: Double) -> CGRect {
        let a = gedreht(CGPoint(x: r.minX, y: r.minY), d, w: w, h: h)
        let b = gedreht(CGPoint(x: r.maxX, y: r.maxY), d, w: w, h: h)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    var body: some View {
        GeometryReader { geo in
            let f = vorschau.format
            let pb = vorschau.punkte
            let sicht = Blattbereich.sichtbereich(f, vorschau.anordnung)
            let dreh = Self.ansichtDrehung(vorschau)
            let quer = dreh % 180 != 0
            let kPassend = min(geo.size.width / ((quer ? sicht.height : sicht.width) * 25.4 / 72),
                               geo.size.height / ((quer ? sicht.width : sicht.height) * 25.4 / 72))
            let zoomMax = max(1, Self.hoechsteEchtgroesse * (ptJeMM ?? Lupe.rueckfallPtJeMM) / max(kPassend, 0.01))
            let k = kPassend * min(zoom, zoomMax)
            let c = k * 25.4 / 72
            let ursprung = CGPoint(x: -sicht.minX * c, y: (sicht.maxY - f.laengePt) * c)
            let blatt = CGSize(width: f.breiteMM * k, height: f.laengeMM * k)
            let dx = Double(pb.aufloesung.x), dy = Double(pb.aufloesung.y)
            let bild = CGRect(x: ursprung.x + Double(pb.xoff) / dx * 25.4 * k,
                              y: ursprung.y + Double(pb.yoff) / dy * 25.4 * k,
                              width: Double(pb.breite) / dx * 25.4 * k,
                              height: Double(pb.zeilen) / dy * 25.4 * k)
            let rahmen = lupenRahmen(bild: bild)
            let w = sicht.width * c, h = sicht.height * c
            let kopf = Self.gedreht(CGPoint(x: ursprung.x + blatt.width / 2, y: kopfUnten ? h : 0), dreh, w: w, h: h)
            let laufrichtung = (dreh + (kopfUnten ? 180 : 0)) % 360
            ZStack(alignment: .topLeading) {
                if let u = ueberstand {
                    Image(decorative: u.bild, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: u.bereich.width * c, height: u.bereich.height * c)
                        .offset(x: (u.bereich.minX - sicht.minX) * c, y: (sicht.maxY - u.bereich.maxY) * c)
                        .opacity(Self.ueberstandDeckkraft)
                }
                Rectangle()
                    .fill(.white)
                    .frame(width: blatt.width, height: blatt.height)
                    .offset(x: ursprung.x, y: ursprung.y)
                Image(decorative: vorschau.uebersicht, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: bild.width, height: bild.height)
                    .offset(x: bild.minX, y: bild.minY)
                if zoom > 1, let d = detail, d.auftrag.uebersicht == ObjectIdentifier(vorschau.uebersicht) {
                    let r = d.rechteck(bild: bild, punkte: pb)
                    Image(decorative: d.bild, scale: 1)
                        .resizable()
                        .interpolation(d.scharf ? .none : .high)
                        .antialiased(!d.scharf)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .allowsHitTesting(false)
                }
                ForEach(vorschau.anordnung.lagen.indices, id: \.self) { i in
                    let l = vorschau.anordnung.lagen[i]
                    Rectangle()
                        .strokeBorder(seitenrandFarbe(l, format: f), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: l.groesse.width * c, height: l.groesse.height * c)
                        .offset(x: (l.ursprung.x - sicht.minX) * c,
                                y: (sicht.maxY - l.ursprung.y - l.groesse.height) * c)
                        .allowsHitTesting(false)
                }
                if lupeAn {
                    let farbe = WPFarben.blattTinte
                    Rectangle()
                        .fill(farbe.opacity(lupeFest ? 0.08 : 0))
                        .strokeBorder(farbe, lineWidth: lupeFest ? 2 : 1.5)
                        .frame(width: rahmen.width, height: rahmen.height)
                        .offset(x: rahmen.minX, y: rahmen.minY)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if let p = probe {
                    ProbeRahmenAnsicht(flaeche: CGRect(origin: ursprung, size: blatt), rahmen: ansicht(p.rahmen, bild: bild))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .clipShape(Rectangle().inset(by: -8))
            .rotationEffect(.degrees(Double(dreh)))
            .frame(width: quer ? h : w, height: quer ? w : h)
            .background {
                GeometryReader { g in
                    let o = g.frame(in: .named(Blattbereich.raum)).origin
                    Color.clear.preference(key: LupenRahmenSchluessel.self,
                                           value: lupeAn ? Self.gedreht(rahmen, dreh, w: w, h: h).offsetBy(dx: o.x, dy: o.y) : nil)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard lupeAn, !lupeFest, case .active(let q) = phase else { return }
                lupenMitte = punkt(Self.zurueck(q, dreh, w: w, h: h), bild: bild)
            }
            .onTapGesture { q in
                if let probe {
                    let p = punkt(Self.zurueck(q, dreh, w: w, h: h), bild: bild)
                    if !probe.rahmen.contains(p) { probe.setzen(p) }
                    return
                }
                guard lupeAn else { return }
                let p = Self.zurueck(q, dreh, w: w, h: h)
                if lupeFest && rahmen.insetBy(dx: -6, dy: -6).contains(p) {
                    lupeFest = false
                    lupenMitte = punkt(p, bild: bild)
                } else {
                    lupenMitte = punkt(p, bild: bild)
                    lupeFest = true
                }
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard let p = probe else { return }
                    let q = punkt(Self.zurueck(g.location, dreh, w: w, h: h), bild: bild)
                    let halten = griff ?? (p.rahmen.contains(q)
                        ? CGSize(width: p.rahmen.midX - q.x, height: p.rahmen.midY - q.y) : .zero)
                    griff = halten
                    p.setzen(CGPoint(x: q.x + halten.width, y: q.y + halten.height))
                }
                .onEnded { _ in griff = nil },
                including: probe == nil ? .subviews : .all)
            .overlay(alignment: .topLeading) {
                let r = Self.richtung(laufrichtung)
                Kopfpfeil(laufrichtung: laufrichtung)
                    .position(x: kopf.x + r.x * Kopfpfeil.abstand, y: kopf.y + r.y * Kopfpfeil.abstand)
            }
            .position(x: geo.size.width / 2 + versatz.width, y: geo.size.height / 2 + versatz.height)
            .background {
                let r = Blattbereich.rand
                let zEff = min(zoom, zoomMax)
                let passend = CGSize(width: (quer ? h : w) / zEff, height: (quer ? w : h) / zEff)
                ZoomFaenger(
                    zoomen: { faktor, p in
                        zoomen(um: faktor, bei: CGPoint(x: p.x - r.leading, y: p.y - r.top),
                               geo: geo.size, passend: passend, hoechstens: zoomMax)
                    },
                    schieben: { d in
                        guard zoom > 1 else { return false }
                        let z = min(zoom, zoomMax)
                        versatz = Self.begrenzt(CGSize(width: versatz.width + d.width, height: versatz.height + d.height),
                                                inhalt: CGSize(width: passend.width * z, height: passend.height * z),
                                                geo: geo.size, rand: Blattbereich.rand)
                        return true
                    },
                    umschalten: { p in
                        let ziel = zoom > 1.001 ? 1 : max(2, min(zoomMax, (ptJeMM ?? Lupe.rueckfallPtJeMM) / kPassend))
                        withAnimation(.easeInOut(duration: 0.2)) {
                            zoomen(um: ziel / min(zoom, zoomMax) - 1, bei: CGPoint(x: p.x - r.leading, y: p.y - r.top),
                                   geo: geo.size, passend: passend, hoechstens: zoomMax)
                        }
                    })
                .frame(width: geo.size.width + r.leading + r.trailing, height: geo.size.height + r.top + r.bottom)
                .offset(x: -r.leading, y: -r.top)
            }
            .onChange(of: kPassend, initial: true) { _, neu in
                passendK = neu
                versatz = Self.begrenzt(versatz, inhalt: CGSize(width: quer ? h : w, height: quer ? w : h), geo: geo.size, rand: Blattbereich.rand)
                #if DEBUG
                zoomFuerFoto(kPassend: neu, sicht: sicht, dreh: dreh)
                #endif
            }
            .onChange(of: zoom) {
                let v = Self.begrenzt(versatz, inhalt: CGSize(width: quer ? h : w, height: quer ? w : h), geo: geo.size, rand: Blattbereich.rand)
                if v != versatz { versatz = v }
            }
            .task(id: detailAuftrag(geo: geo.size, k: k, inhalt: CGSize(width: w, height: h), bild: bild,
                                    dreh: dreh)) {
                await detailRechnen(detailAuftrag(geo: geo.size, k: k, inhalt: CGSize(width: w, height: h),
                                                  bild: bild, dreh: dreh))
            }
        }
    }

    private func zoomen(um faktor: Double, bei p: CGPoint, geo: CGSize, passend: CGSize, hoechstens: Double) {
        let alt = min(zoom, hoechstens)
        let neu = min(max(1, alt * (1 + faktor)), hoechstens)
        guard neu != zoom else { return }
        let f = neu / alt
        let mitte = CGPoint(x: geo.width / 2 + versatz.width, y: geo.height / 2 + versatz.height)
        let neueMitte = CGPoint(x: p.x - (p.x - mitte.x) * f, y: p.y - (p.y - mitte.y) * f)
        zoom = neu
        versatz = Self.begrenzt(CGSize(width: neueMitte.x - geo.width / 2, height: neueMitte.y - geo.height / 2),
                                inhalt: CGSize(width: passend.width * neu, height: passend.height * neu), geo: geo, rand: Blattbereich.rand)
    }

    static func begrenzt(_ v: CGSize, inhalt: CGSize, geo: CGSize, rand r: EdgeInsets) -> CGSize {
        func achse(_ v: Double, _ inhalt: Double, _ platz: Double, _ vorn: Double, _ hinten: Double) -> Double {
            let unten = platz / 2 + hinten - inhalt / 2
            let oben = inhalt / 2 - platz / 2 - vorn
            return unten <= oben ? min(max(v, unten), oben) : 0
        }
        return CGSize(width: achse(v.width, inhalt.width, geo.width, r.leading, r.trailing),
                      height: achse(v.height, inhalt.height, geo.height, r.top, r.bottom))
    }

    private func detailAuftrag(geo: CGSize, k: Double, inhalt: CGSize, bild: CGRect, dreh: Int) -> DetailAuftrag? {
        guard zoom > 1 else { return nil }
        let pb = vorschau.punkte
        let mikrometerJePixel = 1000 / (k * displayScale)
        guard mikrometerJePixel < 254 * 0.9, pb.breite > 0, pb.zeilen > 0 else { return nil }
        let fein = Bildbau.Feinraster(pb.aufloesung, zulauf: vorschau.zulauf)
        let fx = Double(pb.breite * fein.sx), fy = Double(pb.zeilen * fein.sy)
        let kx = max(1, Int((mikrometerJePixel / (25_400 / Double(pb.aufloesung.x * fein.sx))).rounded()))
        let ky = max(1, Int((mikrometerJePixel / (25_400 / Double(pb.aufloesung.y * fein.sy))).rounded()))
        let quer = dreh % 180 != 0
        let r = Blattbereich.rand
        let ansicht = CGSize(width: quer ? inhalt.height : inhalt.width, height: quer ? inhalt.width : inhalt.height)
        let links = geo.width / 2 + versatz.width - ansicht.width / 2
        let oben = geo.height / 2 + versatz.height - ansicht.height / 2
        let fenster = CGRect(x: -r.leading - links, y: -r.top - oben,
                             width: geo.width + r.leading + r.trailing, height: geo.height + r.top + r.bottom)
        let sicht = Self.gedreht(fenster, (360 - dreh) % 360, w: ansicht.width, h: ansicht.height)
        let vorrat = 0.2
        var x0 = (sicht.minX - sicht.width * vorrat - bild.minX) / bild.width * fx
        var x1 = (sicht.maxX + sicht.width * vorrat - bild.minX) / bild.width * fx
        var y0 = (sicht.minY - sicht.height * vorrat - bild.minY) / bild.height * fy
        var y1 = (sicht.maxY + sicht.height * vorrat - bild.minY) / bild.height * fy
        x0 = max(0, x0); y0 = max(0, y0); x1 = min(fx, x1); y1 = min(fy, y1)
        guard x1 > x0, y1 > y0 else { return nil }
        let ix0 = Int(x0) / kx * kx, iy0 = Int(y0) / ky * ky
        let bw = Int(((x1 - Double(ix0)) / Double(kx)).rounded(.up))
        let bh = Int(((y1 - Double(iy0)) / Double(ky)).rounded(.up))
        guard bw > 0, bh > 0, bw * bh <= 16_000_000 else { return nil }
        return DetailAuftrag(uebersicht: ObjectIdentifier(vorschau.uebersicht), x0: ix0, y0: iy0,
                             breite: bw, hoehe: bh, kx: kx, ky: ky, fein: fein)
    }

    private func detailRechnen(_ a: DetailAuftrag?) async {
        guard let a else {
            if zoom <= 1 { detail = nil }
            return
        }
        if let d = detail, d.auftrag == a { return }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        let p1 = vorschau.punkte
        let farbig = vorschau.blatt.flatMap { $0.farbig ? $0 : nil }
        let bild = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            func daten(_ p: Punktbild) -> Bildbau.Uebersicht? {
                Bildbau.kastendaten(p, x0: a.x0, y0: a.y0, breite: a.breite, hoehe: a.hoehe,
                                    kx: a.kx, ky: a.ky, fein: a.fein)
            }
            guard let d1 = daten(p1) else { return nil }
            if let b = farbig {
                let d2 = b.punkte2.flatMap(daten)
                return Bildbau.farbig(d1, d2, ink1: b.ink1, ink2: b.ink2)
            }
            return Bildbau.bild(d1)
        }.value
        guard !Task.isCancelled, let bild else { return }
        detail = Detail(bild: bild, auftrag: a)
    }

    #if DEBUG
    private func zoomFuerFoto(kPassend: Double, sicht: CGRect, dreh: Int) {
        guard !fotoZoomGesetzt, let t = ProcessInfo.processInfo.environment["RISO_ZOOM"] else { return }
        fotoZoomGesetzt = true
        let z = t.split(separator: ",").compactMap { Double($0) }
        guard let f = z.first, f >= 1 else { return }
        zoom = f
        guard z.count == 3 else { return }
        let k = kPassend * f, c = k * 25.4 / 72
        let w = sicht.width * c, h = sicht.height * c
        let ursprung = CGPoint(x: -sicht.minX * c, y: (sicht.maxY - vorschau.format.laengePt) * c)
        let p = Self.gedreht(CGPoint(x: ursprung.x + z[1] * k, y: ursprung.y + z[2] * k), dreh, w: w, h: h)
        let quer = dreh % 180 != 0
        versatz = CGSize(width: (quer ? h : w) / 2 - p.x, height: (quer ? w : h) / 2 - p.y)
    }
    #endif

    static func richtung(_ grad: Int) -> CGPoint {
        switch grad {
        case 90: CGPoint(x: 1, y: 0)
        case 180: CGPoint(x: 0, y: 1)
        case 270: CGPoint(x: -1, y: 0)
        default: CGPoint(x: 0, y: -1)
        }
    }

    private func punkt(_ p: CGPoint, bild: CGRect) -> CGPoint {
        let pb = vorschau.punkte
        return CGPoint(x: (p.x - bild.minX) / bild.width * Double(pb.breite),
                       y: (p.y - bild.minY) / bild.height * Double(pb.zeilen))
    }

    private func lupenRahmen(bild: CGRect) -> CGRect {
        let pb = vorschau.punkte
        let a = Lupe.ausschnitt(zeile: zeile, mitte: lupenMitte ?? CGPoint(x: pb.breite / 2, y: pb.zeilen / 2),
                                breite: pb.breite, zeilen: pb.zeilen, aufloesung: pb.aufloesung)
        return ansicht(a, bild: bild)
    }

    private func ansicht(_ a: CGRect, bild: CGRect) -> CGRect {
        let pb = vorschau.punkte
        return CGRect(x: bild.minX + a.minX / Double(pb.breite) * bild.width,
                      y: bild.minY + a.minY / Double(pb.zeilen) * bild.height,
                      width: max(4, a.width / Double(pb.breite) * bild.width),
                      height: max(4, a.height / Double(pb.zeilen) * bild.height))
    }
}

private struct ProbeRahmenAnsicht: View {
    let flaeche: CGRect
    let rahmen: CGRect

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { p in
                p.addRect(flaeche)
                p.addRect(rahmen)
            }
            .fill(WPFarben.blattTinte.opacity(0.28), style: FillStyle(eoFill: true))
            Rectangle()
                .strokeBorder(WPFarben.blattTinte, lineWidth: 2)
                .frame(width: rahmen.width, height: rahmen.height)
                .offset(x: rahmen.minX, y: rahmen.minY)
        }
    }
}

private struct DetailAuftrag: Equatable {
    let uebersicht: ObjectIdentifier
    let x0, y0, breite, hoehe, kx, ky: Int
    let fein: Bildbau.Feinraster
}

private struct Detail {
    let bild: CGImage
    let auftrag: DetailAuftrag
    var scharf: Bool { auftrag.kx == 1 && auftrag.ky == 1 }

    func rechteck(bild: CGRect, punkte pb: Punktbild) -> CGRect {
        let a = auftrag
        let fx = Double(pb.breite * a.fein.sx), fy = Double(pb.zeilen * a.fein.sy)
        return CGRect(x: bild.minX + Double(a.x0) / fx * bild.width,
                      y: bild.minY + Double(a.y0) / fy * bild.height,
                      width: Double(a.breite * a.kx) / fx * bild.width,
                      height: Double(a.hoehe * a.ky) / fy * bild.height)
    }
}

private struct ZoomFaenger: NSViewRepresentable {
    let zoomen: (Double, CGPoint) -> Void
    let schieben: (CGSize) -> Bool
    let umschalten: (CGPoint) -> Void

    func makeNSView(context: Context) -> FaengerAnsicht {
        let v = FaengerAnsicht()
        v.faenger = self
        return v
    }

    func updateNSView(_ v: FaengerAnsicht, context: Context) { v.faenger = self }

    final class FaengerAnsicht: NSView {
        var faenger: ZoomFaenger?
        nonisolated(unsafe) private var waechter: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let w = waechter { NSEvent.removeMonitor(w) }
            waechter = nil
            guard window != nil else { return }
            waechter = NSEvent.addLocalMonitorForEvents(matching: [.magnify, .scrollWheel, .smartMagnify]) { [weak self] e in
                let verbraucht = MainActor.assumeIsolated { self?.verbraucht(e) ?? false }
                return verbraucht ? nil : e
            }
        }

        private func verbraucht(_ e: NSEvent) -> Bool {
            guard let f = faenger, let w = window, e.window === w, !isHiddenOrHasHiddenAncestor else { return false }
            let p = convert(e.locationInWindow, from: nil)
            guard bounds.contains(p) else { return false }
            switch e.type {
            case .magnify:
                f.zoomen(e.magnification, p)
                return true
            case .smartMagnify:
                f.umschalten(p)
                return true
            case .scrollWheel:
                let s = e.hasPreciseScrollingDeltas ? 1.0 : 10.0
                return f.schieben(CGSize(width: e.scrollingDeltaX * s, height: e.scrollingDeltaY * s))
            default:
                return false
            }
        }

        deinit {
            if let w = waechter { NSEvent.removeMonitor(w) }
        }
    }
}

private struct Kopfpfeil: View {
    @Environment(\.wp) private var wp
    let laufrichtung: Int

    static let abstand: Double = 13

    var body: some View {
        Image(systemName: "arrow.up")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(wp.leise)
            .rotationEffect(.degrees(Double(laufrichtung)))
            .padding(4)
            .contentShape(Rectangle())
            .help("Einzugsrichtung: diese Kante läuft zuerst ein")
            .accessibilityLabel(Text("Einzugsrichtung: diese Kante läuft zuerst ein"))
    }
}

struct Lupe: View {
    let vorschau: Vorschau
    let stufe: Int
    let zeile: Double
    let fest: Bool
    let mitte: CGPoint
    var ansichtDrehung = 0

    @Environment(\.displayScale) private var displayScale
    @Environment(\.wp) private var wp

    static let groesse = CGSize(width: 320, height: 320)
    static let stufen: [Double] = [0.5, 1, 1.5, 2, 3]
    static let echtgroesse = 100
    static let rueckfallPtJeMM = 72 / 25.4
    static var stufenwahl: [Int] { [echtgroesse] + Array(stufen.indices) }

    static func stufenName(_ i: Int) -> String {
        if i == echtgroesse { return String(localized: "100 % (Echtgröße)") }
        let faktor = stufen[min(max(i, 0), stufen.count - 1)] / (72.0 / 600.0)
        return String(localized: "\(Int(faktor.rounded()))-fach")
    }

    static func zeilenhoehe(_ stufe: Int, aufloesung a: Aufloesung, ptJeMM: Double?) -> Double {
        if stufe == echtgroesse { return 25.4 / Double(a.y) * (ptJeMM ?? rueckfallPtJeMM) }
        return stufen[min(max(stufe, 0), stufen.count - 1)]
    }

    static func breitenfaktor(_ a: Aufloesung) -> Double { Double(a.y) / Double(a.x) }

    static func ausschnitt(zeile z: Double, mitte: CGPoint, breite: Int, zeilen: Int, aufloesung: Aufloesung) -> CGRect {
        let spalten = min(Double(breite), (groesse.width / (breitenfaktor(aufloesung) * z)).rounded(.down))
        let reihen = min(Double(zeilen), (groesse.height / z).rounded(.down))
        let x = min(max(0, (mitte.x - spalten / 2).rounded()), Double(breite) - spalten)
        let y = min(max(0, (mitte.y - reihen / 2).rounded()), Double(zeilen) - reihen)
        return CGRect(x: x, y: y, width: spalten, height: reihen)
    }

    private func bild(_ a: CGRect) -> CGImage? {
        if let b = vorschau.blatt, b.farbig {
            return Bildbau.ausschnitt(vorschau.punkte, b.punkte2, ink1: b.ink1, ink2: b.ink2, ausschnitt: a)
        }
        return Bildbau.ausschnitt(vorschau.punkte, nil, ink1: .schwarz, ink2: .schwarz, ausschnitt: a)
    }

    var body: some View {
        let pb = vorschau.punkte
        let z = zeile
        let a = Self.ausschnitt(zeile: z, mitte: mitte, breite: pb.breite, zeilen: pb.zeilen,
                                aufloesung: pb.aufloesung)
        let scharf = z * displayScale >= 1
        let feld = Group {
                if let teil = bild(a) {
                    Image(decorative: teil, scale: 1)
                        .resizable()
                        .interpolation(scharf ? .none : .high)
                        .antialiased(!scharf)
                        .frame(width: a.width * Self.breitenfaktor(pb.aufloesung) * z, height: a.height * z)
                } else {
                    Color.white
                }
            }
            .frame(width: Self.groesse.width, height: Self.groesse.height)
            .background(.white)
            .rotationEffect(.degrees(Double(ansichtDrehung)))
        let mmB = a.width * 25.4 / Double(pb.aufloesung.x), mmH = a.height * 25.4 / Double(pb.aufloesung.y)
        let quer = ansichtDrehung % 180 != 0
        let groesse = Text("\(quer ? mmH : mmB, format: .number.precision(.fractionLength(1))) × \(quer ? mmB : mmH, format: .number.precision(.fractionLength(1))) mm")
        VStack(alignment: .leading, spacing: 0) {
            feld
            WPLinie(farbe: wp.tinte)
            HStack(spacing: 4) {
                Text("Lupe \(Self.stufenName(stufe))")
                if fest { Text(verbatim: "·"); Text("festgestellt") }
                Spacer()
                groesse
            }
            .font(.system(size: 11))
            .foregroundStyle(wp.leise)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(wp.papier)
        }
        .overlay(Rectangle().strokeBorder(wp.tinte, lineWidth: 1))
        .frame(width: Self.groesse.width)
    }
}

struct BlattWerkzeuge: View {
    var knapp = false
    @Environment(AppModell.self) private var m
    @AppStorage("lupeAn") private var lupeAn = true
    @AppStorage("lupenStufe") private var lupenStufe = 2
    @State private var ptJeMM: Double?

    var body: some View {
        @Bindable var m = m
        HStack(spacing: 12) {
            if m.druckansichtAn {
                WPSegment(auswahl: $m.vorschauansicht, optionen: [
                    WPOption(.master, text: Vorschauansicht.master.name,
                             hilfe: String(localized: "Die Punkte auf dem Master")),
                    WPOption(.druck, text: Vorschauansicht.druck.name,
                             hilfe: String(localized: "Ungefähr der Druck: jeder Punkt um \(m.rechenRaster.zulauf) µm Farbzulauf gewachsen")),
                ], breite: knapp ? 104 : 120)
            }
            if let b = m.vorschau?.blatt {
                let st = m.blattStellen(b.nummer)
                WPSegment(auswahl: Binding(get: { b.farbig ? 0 : m.farbBlatt ? m.farbTrommelGezeigt
                                                          : m.blattUndTrommel(m.aktuelleSeite)?.trommel ?? 1 },
                                           set: { t in
                                               if t == 0 {
                                                   m.vorschauEinMaster = false
                                               } else {
                                                   m.vorschauTrommel(t)
                                                   m.vorschauEinMaster = true
                                               }
                                           }),
                          optionen: [WPOption(0, "Beide", hilfe: m.zweifarbvorschau == .farbig
                                                  ? String(localized: "Beide Master übereinander in den Ink-Farben")
                                                  : String(localized: "Beide Master übereinander")),
                                     WPOption(1, "Trommel 1", hilfe: st[0] == nil
                                                  ? String(localized: "Auf diesem Blatt bekommt Trommel 1 einen leeren Master.")
                                                  : String(localized: "Nur der Master für Trommel 1, schwarz-weiß")),
                                     WPOption(2, "Trommel 2", hilfe: st[1] == nil
                                                  ? String(localized: "Auf diesem Blatt bleibt Trommel 2 leer.")
                                                  : String(localized: "Nur der Master für Trommel 2, schwarz-weiß"))],
                          breite: knapp ? 176 : 216,
                          gesperrt: Set([1, 2].filter { st[$0 - 1] == nil }))
            }
            HStack(spacing: -1) {
                Button("Lupe") { lupeAn.toggle() }
                    .buttonStyle(WPKnopfStil(an: lupeAn))
                    .help("Lupe ein- oder ausblenden. Klicken fixiert sie.")
                    .accessibilityAddTraits(lupeAn ? .isSelected : [])
                WPMenue(text: knapp && lupenStufe == Lupe.echtgroesse ? "100 %" : Lupe.stufenName(lupenStufe),
                        breite: nil, pfeil: true) {
                    Lupe.stufenwahl.map { i in
                        WPEintrag(titel: Lupe.stufenName(i), an: i == lupenStufe) {
                            lupenStufe = i
                            lupeAn = true
                        }
                    }
                }
                .help(ptJeMM != nil
                      ? String(localized: "Vergrößerung der Lupe; 100 % ist Echtgröße.")
                      : String(localized: "Vergrößerung der Lupe; 100 % ist ungefähr Echtgröße (Bildschirmgröße unbekannt)."))
            }
        }
        .background(BildschirmMesser { ptJeMM = $0 })
    }
}
