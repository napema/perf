import Charts
import SwiftUI

extension Carico.Stato {
    var colore: Color {
        switch self {
        case .taratura: .azzurro
        case .calo: .ambra
        case .mantieni, .produttivo, .picco: .verde
        case .affaticato: .arancio
        case .troppo: .corallo
        }
    }
}

/// La fatica sopra la banda che la forma di quel giorno regge.
struct GraficoCarico: View {
    let quadro: Carico.Quadro
    var giorni = 60
    var assi = false
    var altezza: CGFloat = 70

    private struct Giorno: Identifiable {
        var id: Date
        var fatica: Double
        var forma: Double
    }

    var body: some View {
        let c = Calendar.current
        let oggi = c.startOfDay(for: Date())
        let n = min(giorni, quadro.forma.count, quadro.fatica.count)
        let punti = zip(quadro.fatica.suffix(n), quadro.forma.suffix(n)).enumerated().compactMap { i, x in
            c.date(byAdding: .day, value: i - n + 1, to: oggi).map { Giorno(id: $0, fatica: x.0, forma: x.1) }
        }
        let massimo = max(5, punti.map { max($0.fatica, $0.forma * 1.3) }.max() ?? 5) * 1.08
        let colore = quadro.stato.colore
        Chart {
            ForEach(punti) { p in
                AreaMark(x: .value("Giorno", p.id), yStart: .value("Basso", p.forma * 0.8), yEnd: .value("Alto", p.forma * 1.3))
                    .foregroundStyle(Color.verde.opacity(0.20))
                    .interpolationMethod(.monotone)
            }
            ForEach(punti) { p in
                LineMark(x: .value("Giorno", p.id), y: .value("Fatica", p.fatica))
                    .foregroundStyle(colore)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let u = punti.last {
                PointMark(x: .value("Giorno", u.id), y: .value("Fatica", u.fatica)).foregroundStyle(colore).symbolSize(60)
            }
        }
        .chartYScale(domain: 0...massimo)
        .chartYAxis { if assi { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) } }
        .chartXAxis {
            if assi {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Formati.it))
                }
            }
        }
        .frame(height: altezza)
        .accessibilityLabel("Carico degli ultimi \(n) giorni, \(quadro.stato.rawValue)")
    }
}

/// La scheda corta del carico, in Oggi e in Fitness.
struct SchedaCarico: View {
    var body: some View {
        let q = Carico.quadro(Motore.s.storico.carico)
        NavigationLink { PaginaCarico() } label: {
            Vetro {
                Intestazione(oggetto: .attivita, titolo: "Carico cardio", freccia: true)
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Formati.numero(q.faticaOggi)).font(.largeTitle.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                        Text(q.stato.rawValue).font(.caption.weight(.medium)).foregroundStyle(q.stato.colore)
                        if let r = q.ottimale { Text("Ottimale \(Formati.numero(r.lowerBound)) a \(Formati.numero(r.upperBound))").font(.caption2).foregroundStyle(.secondary) }
                    }
                    .frame(width: 112, alignment: .leading)
                    GraficoCarico(quadro: q, giorni: 42)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PaginaCarico: View {
    private enum Vista { case cardio, muscoli }
    @State private var vista: Vista
    @State private var periodo = 30

    init(muscoli: Bool = false) { _vista = State(initialValue: muscoli ? .muscoli : .cardio) }

    var body: some View {
        let q = vista == .cardio ? Carico.quadro(Motore.s.storico.carico) : CaricoMuscoli.quadro
        Pagina(colori: [q.stato.colore, .arancio]) {
            Picker("Carico", selection: $vista) {
                Text("Cardiaco").tag(Vista.cardio)
                Text("Muscolare").tag(Vista.muscoli)
            }
            .pickerStyle(.segmented)
            SchedaClaude(pagina: .carico)
            if vista == .cardio { cardio(q) } else { muscolare(q) }
        }
        .navigationTitle("Carico")
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func muscolare(_ q: Carico.Quadro) -> some View {
        Vetro {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Formati.numero(q.faticaOggi)).font(.system(size: 48, weight: .bold, design: .rounded)).monospacedDigit()
                VStack(alignment: .leading, spacing: 1) {
                    Text(q.stato.rawValue).font(.headline).foregroundStyle(q.stato.colore)
                    if let r = q.ottimale { Text("Ottimale: \(Formati.numero(r.lowerBound)) a \(Formati.numero(r.upperBound))").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            Text("Sono le serie alla settimana, con le più recenti che pesano di più. Contano solo quelle fatte in palestra.").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            GraficoCarico(quadro: q, giorni: 60, assi: true, altezza: 180)
        }
        SchedaMuscoli()
    }

    @ViewBuilder private func cardio(_ q: Carico.Quadro) -> some View {
        Vetro {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Formati.numero(q.faticaOggi)).font(.system(size: 48, weight: .bold, design: .rounded)).monospacedDigit()
                VStack(alignment: .leading, spacing: 1) {
                    Text(q.stato.rawValue).font(.headline).foregroundStyle(q.stato.colore)
                    if let r = q.ottimale { Text("Ottimale: \(Formati.numero(r.lowerBound)) a \(Formati.numero(r.upperBound))").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            Text(q.stato.spiegazione).font(.subheadline)
        }
        Vetro {
            Picker("Periodo", selection: $periodo) {
                Text("7 giorni").tag(7)
                Text("30 giorni").tag(30)
                Text("90 giorni").tag(90)
            }
            .pickerStyle(.segmented)
            GraficoCarico(quadro: q, giorni: periodo, assi: true, altezza: 210)
            HStack(spacing: 14) {
                Label("Ultimi 7 giorni", systemImage: "circle.fill").foregroundStyle(q.stato.colore)
                Label("Quanto reggi", systemImage: "square.fill").foregroundStyle(Color.verde.opacity(0.6))
            }
            .font(.caption2)
        }
        Vetro {
            HStack {
                Dato(nome: "Forma, 6 settimane", valore: Formati.numero(q.formaOggi, decimali: 1))
                Dato(nome: "Fatica, 7 giorni", valore: Formati.numero(q.faticaOggi, decimali: 1))
                Dato(nome: "Rapporto", valore: q.rapporto.map { Formati.numero($0, decimali: 2) } ?? "-")
            }
        }
        let giorni = Array(q.stati.suffix(periodo))
        let conti = Dictionary(grouping: giorni, by: \.rawValue).values.sorted { $0.count > $1.count }
        Sezione(titolo: "Come hai passato i giorni", nota: "\(giorni.count) giorni") {
            Vetro(spazio: 14) {
                ForEach(conti.map { ($0[0], $0.count) }, id: \.0.rawValue) { stato, n in
                    RigaQuota(nome: stato.rawValue, quota: Double(n) / Double(max(1, giorni.count)), coda: n == 1 ? "1 giorno" : "\(n) giorni", colore: stato.colore)
                }
            }
        }
        Domanda(testo: "Come distribuisco il carico della prossima settimana?")
    }
}

/// Quanto è pronto ogni gruppo, dalle serie fatte in palestra e dalle corse di Life.
struct SchedaMuscoli: View {
    var body: some View {
        let muscoli = Moduli.s.muscoli.sorted { $0.pronto < $1.pronto }
        Sezione(titolo: "Muscoli pronti", nota: muscoli.isEmpty ? nil : "\(muscoli.filter { $0.pronto >= 80 }.count) su \(muscoli.count)") {
            Vetro(spazio: 14) {
                if muscoli.isEmpty {
                    Text(Rete.s.connesso ? "Arriva dopo la prima palestra registrata." : "Collega Life: serve la tua palestra per sapere quali muscoli sono stanchi.").font(.subheadline).foregroundStyle(.secondary)
                    if !Rete.s.connesso { NavigationLink("Collega Life") { Accesso() }.buttonStyle(.glass) }
                }
                ForEach(muscoli) { m in
                    let colore: Color = m.pronto >= 80 ? .verde : m.pronto >= 50 ? .ambra : .corallo
                    VStack(spacing: 6) {
                        HStack {
                            Text(m.nome).font(.subheadline.weight(.medium))
                            Spacer()
                            Text(m.pronto >= 80 ? "Pronto" : m.pronto >= 50 ? "Quasi" : "Stanco").font(.caption).foregroundStyle(colore)
                            Text("\(m.pronto)%").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 48, alignment: .trailing)
                        }
                        Barra(quota: Double(m.pronto) / 100, colore: colore, altezza: 7)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
