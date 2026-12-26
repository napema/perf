import Charts
import SwiftUI

/// Una misura nel tempo: dov'è oggi, com'è di solito, dove sta andando.
struct VistaTendenza: View {
    private enum Periodo: Int, CaseIterable, Identifiable {
        case settimana = 7, mese = 30, trimestre = 90, semestre = 182
        var id: Int { rawValue }
        var nome: String {
            switch self {
            case .settimana: "7 G"
            case .mese: "30 G"
            case .trimestre: "3 M"
            case .semestre: "6 M"
            }
        }
    }

    @State private var voce: Tendenza
    @State private var periodo = Periodo.mese
    /// Quanti periodi indietro.
    @State private var indietro = 0
    @State private var dito: Date?

    init(_ voce: Tendenza) { _voce = State(initialValue: voce) }

    private var dati: Serie { voce.serie(lunga: periodo == .semestre) }

    private func finestra(_ s: Serie) -> [Serie.Giorno] {
        let fine = s.giorni.count - indietro * periodo.rawValue
        guard fine > 0 else { return [] }
        return Array(s.giorni[max(0, fine - periodo.rawValue)..<fine])
    }

    var body: some View {
        let s = dati, f = finestra(s)
        let scelto = dito.flatMap { d in f.filter { $0.valore != nil }.min { abs($0.id.timeIntervalSince(d)) < abs($1.id.timeIntervalSince(d)) } }
        let mostrato = scelto ?? (indietro == 0 ? s.ultimo : f.last { $0.valore != nil })
        Pagina(colori: [voce.colore]) {
            testa(mostrato)
            pillole
            Vetro(spazio: 14) {
                if f.contains(where: { $0.valore != nil }) {
                    GraficoTendenza(voce: voce, giorni: f, dito: $dito)
                } else {
                    Text("In questo periodo non c'è nessun dato.").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 230)
                }
                barra(s)
            }
            if case .metrica(let m) = voce, let t = Letture.s.misura(m, Date()) { FraseClaude(testo: t) }
            riassunto(f)
            if !voce.fette.isEmpty { ripartizione(f) }
            if voce.perSettimana, f.count(where: { $0.valore != nil }) > 10 { settimana(f) }
            if !s.vuota { analisi(s) }
            Vetro(spazio: 8) {
                Label("Che cos'è", systemImage: "info.circle").font(.subheadline.weight(.semibold))
                Text(voce.spiegazione).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if voce == .metrica(.vo2), Motore.s.storico.vo2Stimato == true {
                    Text("Garmin non lo passa a Salute: qui è una stima, dal passo e dal battito delle tue corse.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Domanda(testo: "Come sta andando la mia misura \(voce.nome.lowercased())?")
        }
        .navigationTitle(voce.nome)
        .toolbarTitleDisplayMode(.inline)
        .onChange(of: periodo) { _, _ in (indietro, dito) = (0, nil) }
        .onChange(of: voce) { _, v in
            dito = nil
            if periodo == .semestre, !v.haLunga { periodo = .trimestre }
        }
    }

    // MARK: I pezzi

    private func testa(_ g: Serie.Giorno?) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(g?.valore.map(voce.testo) ?? "-").font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                    if g?.valore != nil { Text(voce.unita).font(.title3).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                Text(g.map { Formati.giorno($0.id) } ?? "Nessun dato").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                if let x = voce.stato(g) {
                    Label(x.testo, systemImage: x.simbolo).font(.subheadline.weight(.semibold)).foregroundStyle(x.colore)
                }
                if voce.norma(g) != nil, let b = g?.basso, let a = g?.alto {
                    Text("\(voce.testo(max(0, b))) a \(voce.testo(a))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 4)
        .animation(.snappy, value: g)
        .accessibilityElement(children: .combine)
    }

    private var pillole: some View {
        let altre = voce.sorelle.filter { $0 == voce || $0.haDati }
        return ScrollViewReader { lettore in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(altre) { x in
                        Button {
                            tocco()
                            withAnimation(.snappy) { voce = x }
                        } label: {
                            Text(x.corto).font(.footnote.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(x == voce ? Color.white : .secondary)
                                .background(x == voce ? voce.colore.opacity(0.55) : Color.primary.opacity(0.07), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .id(x)
                        .accessibilityAddTraits(x == voce ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            .onAppear { lettore.scrollTo(voce, anchor: .center) }
            .onChange(of: voce) { _, v in withAnimation(.snappy) { lettore.scrollTo(v, anchor: .center) } }
        }
    }

    private func barra(_ s: Serie) -> some View {
        let possibili = Periodo.allCases.filter { $0 != .semestre || voce.haLunga }
        let finiti = s.giorni.count - (indietro + 1) * periodo.rawValue <= 0
        return HStack(spacing: 6) {
            Button("Prima", systemImage: "chevron.left") { tocco(); (indietro, dito) = (indietro + 1, nil) }.disabled(finiti)
            Picker("Periodo", selection: $periodo) { ForEach(possibili) { Text($0.nome).tag($0) } }.pickerStyle(.segmented)
            Button("Dopo", systemImage: "chevron.right") { tocco(); (indietro, dito) = (indietro - 1, nil) }.disabled(indietro == 0)
        }
        .labelStyle(.iconOnly)
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
    }

    @ViewBuilder private func riassunto(_ f: [Serie.Giorno]) -> some View {
        let v = f.compactMap(\.valore)
        if let basso = v.min(), let alto = v.max(), let media = Storico.media(v) {
            Vetro {
                HStack {
                    Dato(nome: "Media", valore: voce.testo(media))
                    Dato(nome: voce == .letto || voce == .sveglia ? "Più presto" : "Minimo", valore: voce.testo(basso))
                    Dato(nome: voce == .letto || voce == .sveglia ? "Più tardi" : "Massimo", valore: voce.testo(alto))
                }
            }
        }
    }

    private func ripartizione(_ f: [Serie.Giorno]) -> some View {
        let v = f.compactMap(\.valore)
        let conti = voce.fette.map { x in (x, v.count(where: { $0 >= x.da && $0 < x.a })) }
        return Sezione(titolo: "Ripartizione", nota: "\(v.count) giorni") {
            Vetro(spazio: 14) {
                GeometryReader { g in
                    let pieni = conti.filter { $0.1 > 0 }
                    HStack(spacing: 3) {
                        ForEach(pieni, id: \.0.id) { x, n in
                            Capsule().fill(x.colore).frame(width: max(6, (g.size.width - CGFloat(max(0, pieni.count - 1)) * 3) * CGFloat(n) / CGFloat(max(1, v.count))))
                        }
                    }
                }
                .frame(height: 12)
                ForEach(conti, id: \.0.id) { x, n in
                    HStack(spacing: 9) {
                        Circle().fill(x.colore).frame(width: 9, height: 9)
                        Text(x.nome).font(.subheadline)
                        if !x.limiti.isEmpty { Text(x.limiti).font(.caption).foregroundStyle(.secondary) }
                        Spacer(minLength: 4)
                        Text(n == 1 ? "1 giorno" : "\(n) giorni").font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .opacity(n == 0 ? 0.45 : 1)
                }
            }
        }
    }

    private func settimana(_ f: [Serie.Giorno]) -> some View {
        let c = Calendar.current
        // Dal lunedì alla domenica.
        let medie: [(String, Double?)] = [2, 3, 4, 5, 6, 7, 1].map { n in
            let v = f.filter { c.component(.weekday, from: $0.id) == n }.compactMap(\.valore)
            return (["", "dom", "lun", "mar", "mer", "gio", "ven", "sab"][n], v.isEmpty ? nil : v.reduce(0, +) / Double(v.count))
        }
        let veri = medie.compactMap(\.1), alto = veri.max() ?? 1, basso = veri.min() ?? 0
        // Le ore dell'orologio non partono da zero: conta la differenza.
        let base = voce == .letto || voce == .sveglia ? basso - 1 : 0
        return Sezione(titolo: "Giorni della settimana", nota: "in media") {
            Vetro {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(medie, id: \.0) { nome, v in
                        VStack(spacing: 5) {
                            Text(v.map(voce.testo) ?? "-").font(.caption2.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(voce.colore.opacity(v == nil ? 0.1 : v == alto ? 1 : 0.45))
                                .frame(height: v.map { max(8, 92 * ($0 - base) / max(0.01, alto - base)) } ?? 8)
                            Text(nome).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 132, alignment: .bottom)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func analisi(_ s: Serie) -> some View {
        Sezione(titolo: "Dove sta andando") {
            Vetro(spazio: 0) {
                ForEach([3, 7, 14, 30, 90].filter { $0 < s.giorni.count - 3 }, id: \.self) { n in
                    let d = s.cambio(n), punti = s.medie(ultimi: n)
                    let fermo = d.map { abs($0) < voce.margine * 0.25 } ?? true
                    let colore: Color = fermo || voce.su == nil ? .azzurro : ((d ?? 0) > 0) == voce.su ? .verde : .arancio
                    HStack(spacing: 10) {
                        Text("\(n) giorni").font(.subheadline).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
                        if let d {
                            Image(systemName: fermo ? "equal.circle.fill" : d > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill").font(.footnote).foregroundStyle(colore)
                            Text(fermo ? "Stabile" : voce.scarto(d)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        } else {
                            Text("Pochi dati").font(.subheadline).foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 6)
                        if d != nil, punti.count > 2 { LineaFascia(punti: punti, colore: colore, fascia: nil, altezza: 26).frame(width: 84) }
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                    if n != 90, n < s.giorni.count - 3 { Divider().opacity(0.35) }
                }
                Text("Media degli ultimi 7 giorni, confrontata con quella di allora.").font(.caption).foregroundStyle(.secondary).padding(.top, 10)
            }
        }
    }
}

/// La linea con i suoi giorni, i buchi dove manca il dato e la norma che si sposta.
struct GraficoTendenza: View {
    let voce: Tendenza
    let giorni: [Serie.Giorno]
    @Binding var dito: Date?

    struct Segno: Identifiable {
        var id: Date
        var valore: Double
        /// I giorni di fila stanno nello stesso tratto: dove manca un giorno la linea si interrompe.
        var tratto: Int
    }

    static func tratti(_ g: [Serie.Giorno]) -> [Segno] {
        var n = 0
        return g.compactMap { x in
            guard let v = x.valore else { n += 1; return nil }
            return Segno(id: x.id, valore: v, tratto: n)
        }
    }

    private struct Dominio {
        var basso: Double
        var alto: Double
    }

    private func dominio(_ segni: [Segno], _ norma: [Serie.Giorno]) -> Dominio {
        if case .punteggio = voce { return Dominio(basso: 0, alto: 100) }
        var v = segni.map(\.valore) + norma.compactMap(\.basso) + norma.compactMap(\.alto)
        if voce == .banca || voce == .obiettivo { v.append(0) }
        let a = v.min() ?? 0, b = v.max() ?? 1, m = max((b - a) * 0.12, voce.margine * 0.5)
        let sottoZero = voce == .banca || voce == .obiettivo
        return Dominio(basso: sottoZero ? a - m : max(0, a - m), alto: b + m)
    }

    var body: some View {
        let segni = Self.tratti(giorni)
        let norma = voce == .banca || voce == .obiettivo ? [] : giorni.filter { $0.basso != nil }
        let d = dominio(segni, norma)
        let media = Storico.media(segni.map(\.valore)) ?? 0
        let vicino = dito.flatMap { q in segni.min { abs($0.id.timeIntervalSince(q)) < abs($1.id.timeIntervalSince(q)) } }
        Chart {
            ForEach(norma) { x in
                AreaMark(x: .value("Giorno", x.id), yStart: .value("Basso", max(d.basso, x.basso ?? 0)), yEnd: .value("Alto", min(d.alto, x.alto ?? 0)), series: .value("Serie", "norma"))
                    .foregroundStyle(voce.colore.opacity(0.17))
                    .interpolationMethod(.monotone)
            }
            if voce == .banca || voce == .obiettivo {
                RuleMark(y: .value("Zero", 0)).foregroundStyle(Color.primary.opacity(0.35)).lineStyle(StrokeStyle(lineWidth: 1))
            } else if segni.count > 2 {
                RuleMark(y: .value("Media", media))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading, spacing: 3) {
                        Text("Media \(voce.testo(media))").font(.caption2.weight(.semibold)).monospacedDigit().padding(.horizontal, 7).padding(.vertical, 3).background(Color("Scheda").opacity(0.9), in: .capsule)
                    }
            }
            ForEach(segni) { x in
                LineMark(x: .value("Giorno", x.id), y: .value("Valore", x.valore), series: .value("Serie", "tratto \(x.tratto)"))
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            .foregroundStyle(tinta(d))
            .alignsMarkStylesWithPlotArea()
            // Con tanti giorni i pallini diventano una macchia.
            if giorni.count <= 31 {
                ForEach(segni) { x in
                    PointMark(x: .value("Giorno", x.id), y: .value("Valore", x.valore))
                        .symbol { Circle().fill(Color("Scheda")).frame(width: 7, height: 7).overlay { Circle().strokeBorder(colore(x.valore), lineWidth: 1.6) } }
                }
            }
            if let u = vicino ?? segni.last {
                if vicino != nil { RuleMark(x: .value("Giorno", u.id)).foregroundStyle(Color.primary.opacity(0.3)) }
                PointMark(x: .value("Giorno", u.id), y: .value("Valore", u.valore))
                    .symbol { Circle().fill(colore(u.valore)).frame(width: 11, height: 11).shadow(color: colore(u.valore).opacity(0.9), radius: 6) }
            }
        }
        .chartYScale(domain: d.basso...d.alto)
        .chartXScale(domain: (giorni.first?.id ?? Date())...(giorni.last?.id ?? Date()).addingTimeInterval(giorni.count > 31 ? 86_400 : 21_600))
        .chartXSelection(value: $dito)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                AxisValueLabel { if let n = v.as(Double.self) { Text(voce.testo(n)).font(.caption2) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Formati.it))
            }
        }
        .frame(height: 230)
        .accessibilityLabel("\(voce.nome) negli ultimi \(giorni.count) giorni")
    }

    private func colore(_ v: Double) -> Color { voce == .banca ? (v >= 0 ? .verde : .arancio) : voce.colore }

    /// La banca del sonno è verde sopra lo zero e arancione sotto.
    private func tinta(_ d: Dominio) -> LinearGradient {
        guard voce == .banca, d.basso < 0, d.alto > 0 else { return LinearGradient(colors: [voce.colore, voce.colore], startPoint: .bottom, endPoint: .top) }
        let zero = -d.basso / (d.alto - d.basso)
        return LinearGradient(stops: [.init(color: .arancio, location: 0), .init(color: .arancio, location: zero), .init(color: .verde, location: zero), .init(color: .verde, location: 1)], startPoint: .bottom, endPoint: .top)
    }
}

/// La scheda di una tendenza: valore e giudizio, a destra il mese con la sua norma. Si tocca per aprirla.
struct SchedaTrend: View {
    let voce: Tendenza

    var body: some View {
        let s = voce.serie(), ultimo = s.ultimo
        NavigationLink { VistaTendenza(voce) } label: {
            Vetro(spazio: 10) {
                Intestazione(oggetto: voce.oggetto, titolo: voce.nome, freccia: true)
                HStack(alignment: .bottom, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(ultimo?.valore.map(voce.testo) ?? "-").font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                            if ultimo != nil { Text(voce.unita).font(.caption).foregroundStyle(.secondary) }
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                        sotto(ultimo)
                    }
                    .frame(width: 128, alignment: .leading)
                    LineaTrend(voce: voce, giorni: Array(s.giorni.suffix(30)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func sotto(_ g: Serie.Giorno?) -> some View {
        if let g, !Calendar.current.isDateInToday(g.id) {
            Text(Formati.giorno(g.id)).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        } else if let x = voce.stato(g) {
            Label(x.testo, systemImage: x.simbolo).labelStyle(EtichettaStretta()).font(.caption.weight(.medium)).foregroundStyle(x.colore).lineLimit(1).minimumScaleFactor(0.75)
        } else {
            Text(g == nil ? "Nessun dato" : voce.giudica ? "Norma in arrivo" : "Finora oggi").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct EtichettaStretta: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.icon; configuration.title } }
}

/// La linea piccola: un mese, i buchi e la norma dietro.
struct LineaTrend: View {
    let voce: Tendenza
    let giorni: [Serie.Giorno]
    var altezza: CGFloat = 54

    var body: some View {
        let segni = GraficoTendenza.tratti(giorni)
        let saldo = voce == .banca || voce == .obiettivo
        let norma = saldo ? [] : giorni.filter { $0.basso != nil }
        let v = segni.map(\.valore) + norma.compactMap(\.basso) + norma.compactMap(\.alto) + (saldo ? [0] : [])
        let a = v.min() ?? 0, b = v.max() ?? 1, m = max((b - a) * 0.12, 0.1)
        if segni.count > 2 {
            Chart {
                ForEach(norma) { x in
                    AreaMark(x: .value("Giorno", x.id), yStart: .value("Basso", x.basso ?? 0), yEnd: .value("Alto", x.alto ?? 0), series: .value("Serie", "norma"))
                        .foregroundStyle(voce.colore.opacity(0.22)).interpolationMethod(.monotone)
                }
                if saldo { RuleMark(y: .value("Zero", 0)).foregroundStyle(Color.primary.opacity(0.25)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3])) }
                ForEach(segni) { x in
                    LineMark(x: .value("Giorno", x.id), y: .value("Valore", x.valore), series: .value("Serie", "tratto \(x.tratto)"))
                        .foregroundStyle(voce.colore).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                if let u = segni.last {
                    PointMark(x: .value("Giorno", u.id), y: .value("Valore", u.valore))
                        .symbol { Circle().fill(voce.stato(giorni.last { $0.valore != nil })?.colore ?? voce.colore).frame(width: 9, height: 9).overlay { Circle().strokeBorder(Color("Scheda"), lineWidth: 2) } }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartYScale(domain: (a - m)...(b + m))
            .frame(height: altezza)
            .accessibilityHidden(true)
        } else {
            Spacer(minLength: 0)
        }
    }
}

/// L'elenco delle schede. Quelle senza dati stanno in una riga sola.
struct ElencoTrend: View {
    var titolo = "Nel tempo"
    let voci: [Tendenza]

    var body: some View {
        let piene = voci.filter(\.haDati), vuote = voci.filter { !$0.haDati }
        Sezione(titolo: titolo, nota: piene.isEmpty ? nil : "ultimi 30 giorni") {
            ForEach(piene) { SchedaTrend(voce: $0) }
            if !vuote.isEmpty {
                Text("In Salute non trovo: \(vuote.map { $0 == .metrica(.hrv) || $0 == .metrica(.vo2) ? $0.nome : $0.nome.lowercased() }.joined(separator: ", ")).")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
    }
}
