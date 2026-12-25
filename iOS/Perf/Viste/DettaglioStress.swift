import Charts
import SwiftUI

/// Lo stress come lo mostra Bevel: da dove viene, quanto è durato, com'è di solito.
struct DettaglioStress: View {
    let g: Giornata
    private var s: Storico { Motore.s.storico }

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: Metrica.hrv) { media(.hrv, .mente) }
            NavigationLink(value: Metrica.battito) { media(.battito, .cuore) }
        }
        .buttonStyle(.plain)
        Vetro { Consiglio(pagina: .stress, giornata: g, riserva: frase) }
        if g.curvaStress.count > 1 {
            Sezione(titolo: "La giornata", nota: "da fermo") {
                Vetro { grafico }
            }
            ripartizione
        }
        Sezione(titolo: "Calmati adesso") { Vetro { Respiro() } }
        Sezione(titolo: "Di solito", nota: "ultimi 30 giorni") {
            SchedaMisura(nome: "Punteggio di stress", oggetto: .mente, serie: s.serie(.stress), su: false, margine: 5, freccia: false)
            SchedaMisura(nome: "Stress da fermo", oggetto: .cuore, serie: Motore.s.serie(\.stressVeglia), su: false, margine: 5, freccia: false)
            SchedaMisura(nome: "Stress nel sonno", oggetto: .sonno, serie: Motore.s.serie(\.stressSonno), su: false, margine: 5, freccia: false)
        }
    }

    private var frase: String {
        guard let v = g.stress ?? g.stressVeglia else { return "Per lo stress serve il battito della giornata: arriva quando l'orologio si sincronizza." }
        return v < 30 ? "Il cuore è tranquillo quando sei fermo." : v < 60 ? "Un po' di tensione, niente di strano. Una pausa breve basta." : "Il cuore lavora più del necessario anche da fermo. Due minuti di respiro lento aiutano subito."
    }

    private func media(_ m: Metrica, _ o: Oggetto) -> some View {
        let serie = s.serie(m)
        let i = s.indice(g.giorno) ?? serie.count
        let fascia = Parametro.fascia(Array(serie.prefix(i).suffix(30)), margine: m.margine)
        let v = g.valore(m)
        return Vetro(spazio: 8) {
            Intestazione(oggetto: o, titolo: m == .hrv ? "HRV" : "Battito medio")
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(m.testo(v)).font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                Text(m.unita).font(.caption).foregroundStyle(.secondary)
            }
            EtichettaNorma(norma: Norma(v, fascia), su: m == .hrv, assente: v == nil ? "Nessun dato" : "Norma in arrivo")
        }
        .contentShape(Rectangle())
    }

    private var grafico: some View {
        Chart {
            ForEach(g.allenamenti) { a in
                RectangleMark(xStart: .value("Da", a.inizio), xEnd: .value("A", a.fine), yStart: .value("Basso", 0), yEnd: .value("Alto", 100))
                    .foregroundStyle(Color.arancio.opacity(0.14))
                    .annotation(position: .overlay, alignment: .top) {
                        Image(systemName: a.simbolo).font(.caption).foregroundStyle(Color.arancio).padding(.top, 3)
                    }
            }
            ForEach(g.curvaStress) { p in
                BarMark(x: .value("Ora", p.ora), y: .value("Stress", p.valore), width: .fixed(5))
                    .foregroundStyle(Fascia(p.valore).colore)
                    .cornerRadius(2.5)
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis { AxisMarks(position: .trailing, values: [0, 30, 60, 100]) }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Formati.it))
            }
        }
        .frame(height: 170)
        .accessibilityLabel("Stress durante la giornata")
    }

    enum Fascia: CaseIterable {
        case elevato, moderato, ridotto

        init(_ v: Double) { self = v >= 60 ? .elevato : v >= 30 ? .moderato : .ridotto }

        var nome: String {
            switch self {
            case .elevato: "Elevato"
            case .moderato: "Moderato"
            case .ridotto: "Ridotto"
            }
        }

        var colore: Color {
            switch self {
            case .elevato: .corallo
            case .moderato: .ambra
            case .ridotto: .azzurro
            }
        }
    }

    /// Ogni punto della curva vale quanto la distanza tipica tra due punti.
    private var ripartizione: some View {
        let ore = g.curvaStress.map(\.ora)
        let distanze = zip(ore.dropFirst(), ore).map { $0.timeIntervalSince($1) }.sorted()
        let passo = (distanze.isEmpty ? 1800 : distanze[distanze.count / 2]) / 3600
        let n = g.curvaStress.count
        return Sezione(titolo: "Quanto è durato", nota: Formati.durata(Double(n) * passo)) {
            Vetro(spazio: 14) {
                ForEach(Fascia.allCases, id: \.self) { f in
                    let quanti = g.curvaStress.filter { Fascia($0.valore) == f }.count
                    RigaQuota(nome: f.nome, quota: Double(quanti) / Double(max(1, n)), coda: Formati.durata(Double(quanti) * passo), colore: f.colore)
                }
            }
        }
    }
}
