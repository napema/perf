import SwiftUI

/// Tutte le misure, divise per categoria e con la ricerca.
struct TutteLeMisure: View {
    @State private var cerca = ""

    private struct Voce: Identifiable {
        enum Meta { case punteggio(Punteggio), metrica(Metrica), nessuna }
        var id: String { nome }
        var nome: String
        var oggetto: Oggetto
        var serie: [Double?]
        var meta: Meta = .nessuna
        var decimali = 0
        var unita = ""
        var su: Bool?
        var margine = 3.0
        var giudica = true
        var ore = false
    }

    private func punteggio(_ p: Punteggio) -> Voce {
        let su: Bool? = p == .stress ? false : p == .sforzo ? nil : true
        return Voce(nome: "Punteggio di \(p.nome.lowercased())", oggetto: p.oggetto, serie: Motore.s.storico.serie(p), meta: .punteggio(p), su: su, margine: 5, giudica: p != .sforzo && p != .energia)
    }

    private func metrica(_ m: Metrica) -> Voce {
        Voce(nome: m.nome, oggetto: m.oggetto, serie: Motore.s.storico.serie(m), meta: .metrica(m), decimali: m.decimali, unita: m.unita, su: m.megliosu, margine: m.margine, giudica: !m.somma)
    }

    private var gruppi: [(String, [Voce])] {
        let m = Motore.s, s = m.storico
        func ore(_ nome: String, _ serie: [Double?], su: Bool?) -> Voce { Voce(nome: nome, oggetto: .sonno, serie: serie, meta: .punteggio(.sonno), su: su, margine: 0.4, ore: true) }
        return [
            ("Sforzo", [punteggio(.sforzo)] + [Metrica.passi, .energia, .esercizio, .distanza].map(metrica)),
            ("Recupero", [punteggio(.recupero)] + [Metrica.hrv, .riposo, .respiro, .ossigeno, .polso, .temperatura].map(metrica)),
            ("Sonno", [punteggio(.sonno), ore("Ore dormite", s.dormite, su: true), ore("Sonno profondo", s.profondo, su: true), ore("Sonno REM", s.rem, su: true), ore("Debito di sonno", s.debito, su: false)]),
            ("Stress ed energia", [
                punteggio(.stress),
                Voce(nome: "Stress da fermo", oggetto: .mente, serie: m.serie(\.stressVeglia), meta: .punteggio(.stress), su: false, margine: 5),
                Voce(nome: "Stress nel sonno", oggetto: .mente, serie: m.serie(\.stressSonno), meta: .punteggio(.stress), su: false, margine: 5),
                punteggio(.energia), metrica(.battito),
            ]),
            ("Corpo", [Metrica.vo2, .peso, .grasso, .sistolica, .diastolica].map(metrica)),
            ("Nutrizione", [Metrica.acqua, .caffeina].map(metrica)),
        ]
    }

    var body: some View {
        let q = cerca.trimmingCharacters(in: .whitespaces)
        let tutti = gruppi.map { ($0.0, $0.1.filter { v in v.serie.contains { $0 != nil } && (q.isEmpty || v.nome.localizedCaseInsensitiveContains(q)) }) }.filter { !$0.1.isEmpty }
        let mancano = gruppi.flatMap(\.1).filter { !$0.serie.contains { $0 != nil } }.map { $0.nome.lowercased() }
        Pagina(colori: [.azzurro, .lilla, .corallo]) {
            ForEach(tutti, id: \.0) { nome, voci in
                Sezione(titolo: nome) { ForEach(voci) { scheda($0) } }
            }
            if tutti.isEmpty { Text("Nessuna misura con questo nome.").font(.subheadline).foregroundStyle(.secondary) }
            if q.isEmpty, !mancano.isEmpty {
                Text("In Salute non trovo: \(mancano.joined(separator: ", ")).").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
        .searchable(text: $cerca, prompt: "Cerca una misura")
        .navigationTitle("Tutte le misure")
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func scheda(_ v: Voce) -> some View {
        let s = SchedaMisura(nome: v.nome, oggetto: v.oggetto, serie: v.serie, decimali: v.decimali, unita: v.unita, su: v.su, margine: v.margine, giudica: v.giudica,
                             formato: v.ore ? { Formati.durata($0) } : nil)
        switch v.meta {
        case .punteggio(let p): NavigationLink { VistaPunteggio(punteggio: p) } label: { s }.buttonStyle(.plain)
        case .metrica(let m): NavigationLink { VistaMetrica(metrica: m) } label: { s }.buttonStyle(.plain)
        case .nessuna: s
        }
    }
}
