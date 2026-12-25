import SwiftUI
import WidgetKit

// I pezzi della riserva di energia, uguali nel widget e nell'app.

/// Una barra di tacche: piene fino alla quota, le altre spente.
struct Tacche: View {
    /// Da 0 a 1. Senza, tutte spente.
    var quota: Double?
    var da: Color
    var a: Color
    var numero = 21

    var body: some View {
        GeometryReader { g in
            let passo = g.size.width / CGFloat(numero)
            let piene = Int(((quota ?? 0) * Double(numero)).rounded())
            HStack(spacing: 0) {
                ForEach(0..<numero, id: \.self) { i in
                    Capsule()
                        .fill(i < piene ? da.mix(with: a, by: Double(i) / Double(max(1, numero - 1))) : Color.white.opacity(0.17))
                        .widgetAccentable(i < piene)
                        .frame(width: passo * 0.5)
                        .frame(width: passo)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Le tacche nel loro riquadro.
struct BarraRiserva: View {
    var quota: Double?
    var da: Color
    var a: Color
    var altezza: CGFloat = 30

    var body: some View {
        Tacche(quota: quota, da: da, a: a)
            .padding(.horizontal, 7).padding(.vertical, altezza * 0.2)
            .frame(height: altezza)
            .background(Color.white.opacity(0.08), in: .rect(cornerRadius: altezza * 0.34, style: .continuous))
    }
}

/// Quanto si è caricato e quanto si è speso.
struct PilloleRiserva: View {
    var ricaricato: Int?
    var consumato: Int?

    var body: some View {
        HStack(spacing: 6) {
            pillola(ricaricato.map { "+\($0)%" }, Color(red: 0.36, green: 0.86, blue: 0.52)).accessibilityLabel("Ricaricato \(ricaricato ?? 0) per cento")
            pillola(consumato.map { "\u{2212}\($0)%" }, Color(red: 1, green: 0.45, blue: 0.42)).accessibilityLabel("Consumato \(consumato ?? 0) per cento")
        }
    }

    private func pillola(_ testo: String?, _ colore: Color) -> some View {
        Text(testo ?? "-").font(.system(.caption, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(colore)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity)
            .background(colore.opacity(0.17), in: .capsule)
    }
}

enum TintaRiserva {
    static let lime = Color(red: 0.80, green: 0.95, blue: 0.30), verde = Color(red: 0.20, green: 0.78, blue: 0.48)
    static let ambra = Color(red: 1, green: 0.73, blue: 0.18), rosso = Color(red: 1, green: 0.35, blue: 0.32)

    /// Da dove a dove sfuma la barra: verde finché ce n'è, poi ambra, poi rosso.
    static func colori(_ energia: Int?) -> (Color, Color) {
        switch energia {
        case .some(..<25): (ambra, rosso)
        case .some(..<50): (lime, ambra)
        default: (lime, verde)
        }
    }
}
