import SwiftUI

/// Tutte le misure, divise per categoria e con la ricerca.
struct TutteLeMisure: View {
    @State private var cerca = ""

    var body: some View {
        let q = cerca.trimmingCharacters(in: .whitespaces)
        let tutti = Tendenza.gruppi.map { ($0.0, $0.1.filter { v in v.haDati && (q.isEmpty || v.nome.localizedCaseInsensitiveContains(q)) }) }.filter { !$0.1.isEmpty }
        let mancano = Tendenza.gruppi.flatMap(\.1).filter { !$0.haDati }.map { $0.nome.lowercased() }
        Pagina(colori: [.azzurro, .lilla, .corallo]) {
            if q.isEmpty { principali }
            ForEach(tutti, id: \.0) { nome, voci in
                Sezione(titolo: nome) { ForEach(voci) { SchedaTrend(voce: $0) } }
            }
            if tutti.isEmpty { Text("Nessuna misura con questo nome.").font(.subheadline).foregroundStyle(.secondary) }
            if q.isEmpty, !mancano.isEmpty {
                Text("In Salute non trovo: \(mancano.joined(separator: ", ")).").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
        .searchable(text: $cerca, prompt: "Cerca una misura")
        .navigationTitle("Tutte le categorie")
        .toolbarTitleDisplayMode(.inline)
    }

    private var principali: some View {
        Sezione(titolo: "Principali") {
            Vetro(spazio: 0) {
                ForEach(Punteggio.allCases) { p in
                    NavigationLink { VistaPunteggio(punteggio: p) } label: { riga(p.nome, p.oggetto, Formati.intero(Motore.s.oggi?.punteggio(p))) }
                    Divider().opacity(0.35)
                }
                NavigationLink { PaginaCarico() } label: { riga("Carico di allenamento", .corpo, Carico.quadro(Motore.s.storico.carico).stato.rawValue) }
            }
            .buttonStyle(.plain)
        }
    }

    private func riga(_ nome: String, _ oggetto: Oggetto, _ coda: String) -> some View {
        HStack(spacing: 12) {
            Icona3D(oggetto: oggetto, misura: 28)
            Text(nome).font(.subheadline.weight(.medium))
            Spacer(minLength: 6)
            Text(coda).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}
