import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let hier = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let quelle = hier.appendingPathComponent("drummer-logo.jpeg")
let ziel = hier.deletingLastPathComponent()
    .appendingPathComponent("drummer/Assets.xcassets/AppIcon.appiconset")

let ausschnitt = CGRect(x: 0, y: 0, width: 1400, height: 1400)

guard let q = CGImageSourceCreateWithURL(quelle as CFURL, nil),
      let foto = CGImageSourceCreateImageAtIndex(q, 0, nil),
      let teil = foto.cropping(to: ausschnitt) else {
    fatalError("Foto nicht lesbar: \(quelle.path)")
}

func symbol(_ n: Int) -> CGImage {
    let s = CGFloat(n) / 1024
    let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let kachel = CGRect(x: 100 * s, y: 100 * s + 2 * s, width: 824 * s, height: 824 * s)
    let form = CGPath(roundedRect: kachel, cornerWidth: 185.4 * s, cornerHeight: 185.4 * s, transform: nil)
    if n >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 20 * s,
                      color: CGColor(gray: 0, alpha: 0.3))
        ctx.addPath(form)
        ctx.setFillColor(CGColor(gray: 0.94, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(form)
    ctx.clip()
    ctx.draw(teil, in: kachel)
    ctx.restoreGState()
    ctx.addPath(form)
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.12))
    ctx.setLineWidth(max(1, 2 * s))
    ctx.strokePath()
    return ctx.makeImage()!
}

func schreiben(_ bild: CGImage, _ url: URL) {
    let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, bild, nil)
    guard CGImageDestinationFinalize(d) else { fatalError("nicht geschrieben: \(url.path)") }
}

try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
var eintraege: [String] = []
for groesse in [16, 32, 128, 256, 512] {
    for faktor in [1, 2] {
        let n = groesse * faktor
        let name = "icon_\(n).png"
        schreiben(symbol(n), ziel.appendingPathComponent(name))
        eintraege.append("""
            {
              "filename" : "\(name)",
              "idiom" : "mac",
              "scale" : "\(faktor)x",
              "size" : "\(groesse)x\(groesse)"
            }
        """)
    }
}
let inhalt = """
{
  "images" : [
\(eintraege.joined(separator: ",\n"))
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
try inhalt.write(to: ziel.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
let katalog = ziel.deletingLastPathComponent().appendingPathComponent("Contents.json")
try """
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

""".write(to: katalog, atomically: true, encoding: .utf8)
print("geschrieben: \(ziel.path)")
