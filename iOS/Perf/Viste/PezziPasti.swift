import LifeModuli
import SwiftUI

// I pezzi che le pagine dei pasti si dividono.

extension PonteLife.Macro {
    var kcalTesto: String { Formati.numero(kcal) }
    /// "32 P, 40 C, 12 G"
    var breve: String { "\(Formati.numero(p)) P, \(Formati.numero(c)) C, \(Formati.numero(g)) G" }
}

enum Nutriente: CaseIterable, Identifiable {
    case proteine, carboidrati, grassi
    var id: Self { self }
    var nome: String {
        switch self {
        case .proteine: "Proteine"
        case .carboidrati: "Carboidrati"
        case .grassi: "Grassi"
        }
    }
    var colore: Color {
        switch self {
        case .proteine: .corallo
        case .carboidrati: .ambra
        case .grassi: .azzurro
        }
    }
    func di(_ m: PonteLife.Macro) -> Double {
        switch self {
        case .proteine: m.p
        case .carboidrati: m.c
        case .grassi: m.g
        }
    }
}

func simboloFascia(_ id: String) -> String {
    switch id {
    case "colazione": "cup.and.saucer.fill"
    case "pranzo": "fork.knife"
    case "cena": "moon.stars.fill"
    case "spuntino1", "spuntino2": "carrot.fill"
    default: "fork.knife"
    }
}

/// Il nome di un giorno da "AAAA-MM-GG".
func nomeGiorno(_ iso: String) -> String {
    guard let d = Formati.daISO(iso) else { return iso }
    if Calendar.current.isDateInTomorrow(d) { return "Domani" }
    return Formati.giorno(d)
}

/// Quanto di quello che serve, in tre barre.
struct BarreMacro: View {
    let macro: PonteLife.Macro
    let bersaglio: PonteLife.Macro

    var body: some View {
        HStack(spacing: 14) {
            ForEach(Nutriente.allCases) { n in
                let v = n.di(macro), b = n.di(bersaglio)
                VStack(alignment: .leading, spacing: 5) {
                    Text(n.nome).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    Barra(quota: b > 0 ? v / b : 0, colore: n.colore, altezza: 6)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(Formati.numero(v)).font(.subheadline.weight(.semibold)).fontDesign(.rounded)
                        Text("di \(Formati.numero(b)) g").font(.caption2).foregroundStyle(.secondary)
                    }
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Un cibo in una riga, con le calorie e quello che si può fare in fondo.
struct RigaCibo: View {
    let cibo: PonteLife.Cibo
    var simbolo: String?
    var tinta: Color = .secondary

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cibo.nome).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                Text(sotto).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(cibo.macro.kcalTesto).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            if let simbolo { Image(systemName: simbolo).font(.body).foregroundStyle(tinta) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var sotto: String {
        [cibo.volte > 0 ? "\(cibo.volte) volte" : nil, cibo.porzione.isEmpty ? nil : cibo.porzione, cibo.macro.breve].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Pillole che vanno a capo.
struct Acapo: Layout {
    var spazio: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let larghezza = proposal.width ?? 320
        return CGSize(width: larghezza, height: disponi(larghezza, subviews).alto)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let punti = disponi(bounds.width, subviews).punti
        for (v, p) in zip(subviews, punti) {
            v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: min(bounds.width, v.sizeThatFits(.unspecified).width), height: nil))
        }
    }

    private func disponi(_ larghezza: CGFloat, _ viste: Subviews) -> (punti: [CGPoint], alto: CGFloat) {
        var punti: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, riga: CGFloat = 0
        for v in viste {
            let m = v.sizeThatFits(.unspecified), largo = min(m.width, larghezza)
            if x > 0, x + largo > larghezza {
                x = 0
                y += riga + spazio
                riga = 0
            }
            punti.append(CGPoint(x: x, y: y))
            x += largo + spazio
            riga = max(riga, m.height)
        }
        return (punti, y + riga)
    }
}

/// Si compone il piatto toccando i cibi, divisi per gruppo. Il conto si fa da sé.
struct SceltaCibi: View {
    @Binding var scelti: [String]
    let fascia: String
    @State private var tutti = false
    @State private var cerca = ""

    var body: some View {
        let _ = Moduli.s.versione
        let gruppi = PonteLife.cibi(fascia: fascia, tutti: tutti || !cerca.isEmpty)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Cerca fra i tuoi cibi", text: $cerca).autocorrectionDisabled()
            }
            .font(.subheadline)
            .padding(.horizontal, 14).frame(height: 42)
            .background(Color.primary.opacity(0.07), in: .capsule)
            ForEach(gruppi) { g in
                let suoi = g.cibi.filter { cerca.isEmpty || $0.nome.localizedStandardContains(cerca) }
                if !suoi.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(g.nome).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        Acapo { ForEach(suoi) { pillola($0) } }
                    }
                }
            }
            if cerca.isEmpty { Button(tutti ? "Solo quelli di questa fascia" : "Mostra tutti") { tocco(); withAnimation(.snappy) { tutti.toggle() } }.font(.footnote.weight(.semibold)) }
        }
    }

    private func pillola(_ c: PonteLife.Cibo) -> some View {
        let preso = scelti.contains(c.id)
        return Button {
            tocco()
            withAnimation(.snappy(duration: 0.2)) { if preso { scelti.removeAll { $0 == c.id } } else { scelti.append(c.id) } }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(c.nome).font(.footnote.weight(.medium)).lineLimit(1)
                Text([c.porzione, "\(c.macro.kcalTesto) kcal"].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption2).opacity(0.7).lineLimit(1)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(preso ? Color.white : .primary)
            .background(preso ? Color.corallo : Color.primary.opacity(0.07), in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(preso ? .isSelected : [])
    }
}

/// Claude sta lavorando a una richiesta: si può smettere di aspettare.
struct AttesaClaude: View {
    let testo: String
    let ferma: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(testo).font(.subheadline)
            Spacer(minLength: 6)
            Button("Ferma", action: ferma).font(.footnote.weight(.semibold)).buttonStyle(.glass)
        }
        .padding(16).scheda()
    }
}
