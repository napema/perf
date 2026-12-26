import SwiftUI

// I pezzi che danno ordine alle pagine, uguali a quelli di Life: un elenco in una scheda sola,
// righe con icona, testi che stanno chiusi finché non si toccano.

/// Il segno di Claude: le scintille, scelte dall'utente. Valgono solo per quello che scrive Claude.
struct SegnoClaude: View {
    var misura: CGFloat = 28

    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: misura * 0.46, weight: .semibold)).foregroundStyle(.white)
            .frame(width: misura, height: misura)
            .background(LinearGradient(colors: [Color(esadecimale: 0xFF8A6B), .corallo], startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle)
            .accessibilityHidden(true)
    }
}

/// Più righe in una scheda sola, divise da una linea. Senza righe non c'è nemmeno la scheda.
struct Elenco<Contenuto: View>: View {
    /// Da dove parte la linea: dopo l'icona, se la riga ne ha una.
    var rientro: CGFloat = 16
    @ViewBuilder var contenuto: () -> Contenuto

    var body: some View {
        // Lo stile va dato qui: messo fuori non arriva alle righe, e i testi dei tasti escono del colore dell'app.
        Group(subviews: contenuto().buttonStyle(.plain)) { righe in
            if !righe.isEmpty {
                VStack(spacing: 0) {
                    ForEach(righe) { r in
                        if r.id != righe.first?.id { Divider().opacity(0.45).padding(.leading, rientro) }
                        r.padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 4)
                .scheda()
            }
        }
    }
}

/// Una riga che porta altrove: icona, nome, una parola sotto e un numero in fondo.
struct RigaPorta: View {
    var oggetto: Oggetto?
    var simbolo: String?
    var tinta: Color = .arancio
    let titolo: String
    var sotto: String?
    var coda: String?
    var freccia = true

    var body: some View {
        HStack(spacing: 12) {
            if let oggetto {
                Icona3D(oggetto: oggetto, misura: 34)
            } else if let simbolo {
                Image(systemName: simbolo).font(.subheadline.weight(.semibold)).foregroundStyle(tinta)
                    .frame(width: 34, height: 34).background(tinta.opacity(0.17), in: .circle)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                if let sotto { Text(sotto).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 6)
            if let coda { Text(coda).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1) }
            if freccia { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Due righe, poi sfuma. Si tocca per leggere tutto.
struct TestoCorto: View {
    let testo: String
    var righe = 2
    @State private var aperto = false

    var body: some View {
        Button {
            tocco()
            withAnimation(.snappy) { aperto.toggle() }
        } label: {
            Text(testo).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .lineLimit(aperto ? nil : righe)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(aperto ? "Tocca per chiudere" : "Tocca per leggere tutto")
    }
}

/// Una spiegazione che sta chiusa in fondo alla pagina.
struct Spiega: View {
    let titolo: String
    let testo: String
    @State private var aperta = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                tocco()
                withAnimation(.snappy) { aperta.toggle() }
            } label: {
                HStack {
                    Text(titolo).font(.subheadline.weight(.medium))
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).rotationEffect(.degrees(aperta ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(aperta ? "Aperto" : "Chiuso")
            if aperta { Text(testo).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(16)
        .scheda()
    }
}
