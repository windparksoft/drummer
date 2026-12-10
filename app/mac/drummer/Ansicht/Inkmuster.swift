import AppKit
import SwiftUI

enum Inkmuster {
    static func bild(_ ink: Ink, groesse: CGFloat = 12, eckig: Bool = false) -> NSImage {
        let farbe = NSColor(srgbRed: ink.r, green: ink.g, blue: ink.b, alpha: 1)
        let bild = NSImage(size: NSSize(width: groesse, height: groesse), flipped: false) { r in
            let rund: CGFloat = eckig ? 0 : 2.5
            let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: rund, yRadius: rund)
            farbe.setFill()
            p.fill()
            NSColor.black.withAlphaComponent(0.3).setStroke()
            p.lineWidth = 1
            p.stroke()
            return true
        }
        bild.isTemplate = false
        bild.accessibilityDescription = ink.name
        return bild
    }
}
