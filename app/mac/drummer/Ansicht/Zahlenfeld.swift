import SwiftUI

struct Zahlenfeld: View {
    @Environment(\.wp) private var wp
    @Environment(\.wpKante) private var kante
    @Binding var wert: Double
    let bereich: ClosedRange<Double>
    var schritt: Double = 1
    var einheit: String?
    var nachkomma: ClosedRange<Int> = 0...1
    var breite: CGFloat = 56

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                feld
                    .textFieldStyle(.plain)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                if let einheit {
                    Text(verbatim: einheit)
                        .foregroundStyle(wp.leise)
                        .fixedSize()
                }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 8)
            .frame(width: kante == nil ? breite + (einheit == nil ? 0 : 24) : nil, height: 24)
            .frame(maxWidth: kante == nil ? nil : .infinity)
            .background(wp.papier)
            .overlay(Rectangle().strokeBorder(wp.linie, lineWidth: 1))
            WPPlusMinus(wert: $wert, bereich: bereich, schritt: schritt)
        }
    }

    private var feld: some View {
        TextField("", value: Binding(get: { wert },
                                     set: { wert = min(bereich.upperBound, max(bereich.lowerBound, $0)) }),
                  format: .number.precision(.fractionLength(nachkomma)))
    }
}

extension Zahlenfeld {
    init(ganz wert: Binding<Int>, bereich: ClosedRange<Int>, einheit: String? = nil, breite: CGFloat = 56) {
        self.init(wert: Binding(get: { Double(wert.wrappedValue) },
                                set: { wert.wrappedValue = Int($0.rounded()) }),
                  bereich: Double(bereich.lowerBound)...Double(bereich.upperBound),
                  einheit: einheit, nachkomma: 0...0, breite: breite)
    }
}
