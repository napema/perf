import Charts
import LifeModuli
import SwiftUI

// I pezzi della pagina Fitness: giorni in alto, quadranti del carico, riquadri di cardio e forza.

extension Allenamento {
    /// Ogni sport ha il suo colore, lo stesso in tutta l'app.
    var tinta: Color {
        if corsa { return Color(esadecimale: 0x2FD39A) }
        if simbolo.contains("hiking") || simbolo.contains("walk") { return Color(esadecimale: 0xFF5C93) }
        if simbolo.contains("strength") || nome == "Forza" { return .arancio }
        if simbolo.contains("cycle") { return .azzurro }
        if cardio { return .ambra }
        return .lilla
    }

    /// Quanto ha pesato sulla giornata, da 0 a 100.
    @MainActor var sforzo: Int { Carico.sforzo(carico, forma: Carico.quadro(Motore.s.storico.carico).formaOggi) }
}

/// Un'attività con i suoi numeri: sforzo, chilometri, calorie.
struct RigaAttivita: View {
    let a: Allenamento
    var coda: String?
    var tintaCoda: Color = .secondary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: a.simbolo).font(.body.weight(.semibold)).foregroundStyle(a.tinta)
                .frame(width: 42, height: 42).background(a.tinta.opacity(0.17), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Formati.ora(a.inizio)) a \(Formati.ora(a.fine))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Text(a.nome).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 10) {
                    Label("\(a.sforzo)%", systemImage: "flame")
                    if let km = a.km { Label("\(Formati.numero(km, decimali: 2)) km", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                    if let k = a.kcal { Label("\(Formati.numero(k)) kcal", systemImage: "bolt") } else { Label(Formati.durata(a.minuti / 60), systemImage: "clock") }
                }
                .labelStyle(NumeroPiccolo()).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if let coda { Text(coda).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(tintaCoda) }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct NumeroPiccolo: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 3) { configuration.icon.imageScale(.small); configuration.title } }
}

// MARK: I giorni

/// I giorni a capsule: si scorre, e quello sotto la freccia è quello che si guarda.
struct StrisciaGiorni: View {
    @Binding var giorno: Date
    @State private var centro: Date?

    var body: some View {
        let c = Calendar.current, oggi = c.startOfDay(for: Date())
        let giorni = (-35...10).compactMap { c.date(byAdding: .day, value: $0, to: oggi) }
        let fatti = Dictionary(grouping: Motore.s.storico.allenamenti.prefix(120)) { c.startOfDay(for: $0.inizio) }
        VStack(spacing: 5) {
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 9)).foregroundStyle(Color.arancio).accessibilityHidden(true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(giorni, id: \.self) { d in
                        Button { tocco(); withAnimation(.snappy) { centro = d } } label: { capsula(d, oggi: oggi, fatti: fatti[d] ?? []) }
                            .buttonStyle(.plain)
                            .containerRelativeFrame(.horizontal, count: 7, spacing: 0)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $centro, anchor: .center)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
            }
        }
        .padding(.horizontal, -16)
        .onAppear { if centro == nil { centro = giorno } }
        .onChange(of: centro) { _, d in if let d, d != giorno { withAnimation(.snappy) { giorno = d } } }
        .onChange(of: giorno) { _, d in if centro != d { withAnimation(.snappy) { centro = d } } }
        .sensoryFeedback(.selection, trigger: centro)
    }

    private func capsula(_ d: Date, oggi: Date, fatti: [Allenamento]) -> some View {
        let eOggi = d == oggi, scelto = d == giorno
        let previste = d >= oggi && fatti.isEmpty ? Moduli.s.piano[Formati.iso(d)] ?? [] : []
        return VStack(spacing: 7) {
            Text(d.formatted(.dateTime.weekday(.narrow).locale(Formati.it))).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            Text(d.formatted(.dateTime.day())).font(.callout.weight(eOggi || scelto ? .bold : .medium)).monospacedDigit().foregroundStyle(eOggi ? Color.azzurro : .primary)
            ZStack {
                if let primo = fatti.last {
                    Circle().fill(primo.tinta.opacity(0.22))
                    Image(systemName: primo.simbolo).font(.footnote.weight(.semibold)).foregroundStyle(primo.tinta)
                } else if let s = previste.first {
                    Circle().strokeBorder(Color.esa(s.colore).opacity(0.8), style: StrokeStyle(lineWidth: 1.4, dash: [3, 2.5]))
                    Image(systemName: s.haCorsa ? "figure.run" : "dumbbell.fill").font(.caption2.weight(.semibold)).foregroundStyle(Color.esa(s.colore))
                } else {
                    Image(systemName: "zzz").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .frame(width: 30, height: 30)
            .overlay(alignment: .topTrailing) {
                if fatti.count > 1 {
                    Text("\(fatti.count)").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 15, height: 15).background(fatti[0].tinta, in: .circle).offset(x: 5, y: -4)
                }
            }
        }
        .padding(.top, 9).padding(.bottom, 7)
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(scelto ? 0.15 : 0.065), in: .capsule)
        .overlay { if scelto { Capsule().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1) } }
        .padding(.horizontal, 3.5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Formati.giorno(d)): \(fatti.isEmpty ? previste.first.map { "in programma \($0.titolo)" } ?? "riposo" : fatti.map(\.nome).joined(separator: ", "))")
        .accessibilityAddTraits(scelto ? [.isButton, .isSelected] : .isButton)
    }
}

/// Un giorno diverso da oggi: che cosa hai fatto o che cosa ti aspetta.
struct GiornoFitness: View {
    let giorno: Date

    var body: some View {
        let c = Calendar.current
        let fatti = Motore.s.storico.allenamenti.filter { c.isDate($0.inizio, inSameDayAs: giorno) }.reversed()
        let futuro = giorno > Date()
        let sedute = (Moduli.s.piano[Formati.iso(giorno)] ?? []).filter { futuro || $0.stato == .saltata }
        Sezione(titolo: Formati.giorno(giorno), nota: fatti.isEmpty ? nil : Formati.durata(fatti.reduce(0) { $0 + $1.minuti } / 60)) {
            ForEach(Array(fatti)) { a in NavigationLink(value: a) { Vetro { RigaAttivita(a: a) } }.buttonStyle(.plain) }
            ForEach(sedute) { s in
                Vetro {
                    Button { tocco(); Regia.s.dettaglio(s.id) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: s.haCorsa ? "figure.run" : "dumbbell.fill").font(.body.weight(.semibold)).foregroundStyle(Color.esa(s.colore))
                                .frame(width: 42, height: 42).background(Color.esa(s.colore).opacity(0.17), in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text([s.categoria, s.ora].compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                                Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                                if s.stato == .saltata { Text("Saltata").font(.caption.weight(.medium)).foregroundStyle(Color.ambra) }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if futuro { ConsiglioSeduta(id: s.id) }
                }
            }
            if fatti.isEmpty, sedute.isEmpty {
                Vetro { Label(futuro ? "Niente in programma." : "Giorno di riposo.", systemImage: "zzz").font(.subheadline).foregroundStyle(.secondary) }
            }
        }
    }
}

// MARK: I quadranti

/// Un tachimetro: tacche accese fin dove sei, l'arco verde fuori è la zona giusta.
struct Tachimetro: View {
    var valore: Double
    var ottimale: ClosedRange<Double>?
    var massimo: Double
    var colore: Color

    var body: some View {
        let quota = min(1, max(0, valore / max(0.01, massimo)))
        GeometryReader { g in
            let lato = min(g.size.width, g.size.height)
            ZStack {
                Canvas { contesto, spazio in
                    let centro = CGPoint(x: spazio.width / 2, y: spazio.height / 2), fuori = min(spazio.width, spazio.height) / 2 - 2, raggio = fuori - 8
                    func punto(_ q: Double, _ r: CGFloat) -> CGPoint {
                        let angolo = (135 + 270 * q) * .pi / 180
                        return CGPoint(x: centro.x + cos(angolo) * r, y: centro.y + sin(angolo) * r)
                    }
                    let tacche = 46
                    for i in 0..<tacche {
                        let q = Double(i) / Double(tacche - 1)
                        var t = Path()
                        t.move(to: punto(q, raggio - 10))
                        t.addLine(to: punto(q, raggio))
                        contesto.stroke(t, with: .color(q <= quota ? colore : Color.primary.opacity(0.17)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    }
                    if let o = ottimale {
                        let da = min(1, o.lowerBound / massimo), a = min(1, o.upperBound / massimo)
                        var arco = Path()
                        arco.addArc(center: centro, radius: fuori, startAngle: .degrees(135 + 270 * da), endAngle: .degrees(135 + 270 * a), clockwise: false)
                        contesto.stroke(arco, with: .color(.verde), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    }
                    let p = punto(quota, raggio - 5)
                    contesto.fill(Path(ellipseIn: CGRect(x: p.x - 9, y: p.y - 9, width: 18, height: 18)), with: .color(Color("Scheda")))
                    contesto.stroke(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(colore), lineWidth: 2.5)
                    contesto.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(colore))
                }
                Text(Formati.numero(valore)).font(.system(size: lato * 0.26, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                HStack {
                    Text("0")
                    Spacer()
                    Text(Formati.numero(massimo))
                }
                .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                .frame(width: lato * 0.6)
                .offset(y: lato * 0.45)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Le serie fatte in palestra, pesate come il carico cardio: solite sei settimane contro gli ultimi sette giorni.
enum CaricoMuscoli {
    @MainActor
    static var quadro: Carico.Quadro {
        let c = Calendar.current, oggi = c.startOfDay(for: Date())
        var perGiorno: [String: Double] = [:]
        for s in Moduli.s.foto.palestra.fatte { perGiorno[s.data, default: 0] += Double(serie(s)) }
        let giorni = (0..<120).reversed().compactMap { c.date(byAdding: .day, value: -$0, to: oggi) }
        // Per sette: così il numero si legge come serie alla settimana.
        return Carico.quadro(giorni.map { (perGiorno[Formati.iso($0)] ?? 0) * 7 })
    }

    static func serie(_ s: PonteLife.Seriata) -> Int { s.righe.reduce(0) { $0 + $1.serie.count } }
}

struct QuadrantiCarico: View {
    var body: some View {
        let cardio = Carico.quadro(Motore.s.storico.carico), muscoli = CaricoMuscoli.quadro
        Sezione(titolo: "Carico di allenamento", nota: "ultimi 7 giorni") {
            HStack(spacing: 12) {
                NavigationLink { PaginaCarico() } label: { quadrante("Cardio", cardio) }
                NavigationLink { PaginaCarico(muscoli: true) } label: { quadrante("Muscolare", muscoli) }
            }
            .buttonStyle(.plain)
        }
    }

    private func quadrante(_ nome: String, _ q: Carico.Quadro) -> some View {
        let massimo = max(10, (q.ottimale?.upperBound ?? 0) * 1.6, q.faticaOggi).rounded(.up)
        return Vetro(spazio: 6) {
            HStack {
                Text(nome).font(.subheadline.weight(.semibold))
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            Text(q.stato.rawValue).font(.subheadline.weight(.medium)).foregroundStyle(q.stato.colore).lineLimit(1)
            Tachimetro(valore: q.faticaOggi, ottimale: q.ottimale, massimo: massimo, colore: q.stato.colore).padding(.top, 2)
            Text(q.ottimale.map { "Ottimale: \(Formati.numero($0.lowerBound)) a \(Formati.numero($0.upperBound))" } ?? "Ancora pochi dati")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(maxWidth: .infinity).lineLimit(1).minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nome), \(q.stato.rawValue), \(Formati.numero(q.faticaOggi))")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: I riquadri

/// Un riquadro con titolo, numero, una parola e un disegno sotto.
struct Riquadretto<Disegno: View>: View {
    let titolo: String
    let valore: String
    let sotto: String
    var tinta: Color = .secondary
    @ViewBuilder var disegno: () -> Disegno

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(titolo).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
            }
            Text(valore).font(.title3.weight(.bold)).fontDesign(.rounded).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).padding(.top, 3)
            Text(sotto).font(.caption.weight(.medium)).foregroundStyle(tinta).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 8)
            disegno().frame(height: 48)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
        .scheda(24, viva: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Quanto si è accumulato in 28 giorni, contro i 28 prima.
struct Cumulo {
    var adesso: [Double] = []
    var prima: [Double] = []
    var totale: Double { adesso.last ?? 0 }
    var scorso: Double { prima.last ?? 0 }

    init(_ valori: [(Date, Double)]) {
        let c = Calendar.current, oggi = c.startOfDay(for: Date())
        var g = [Double](repeating: 0, count: 56)
        for (d, v) in valori {
            let n = c.dateComponents([.day], from: c.startOfDay(for: d), to: oggi).day ?? 99
            if (0..<56).contains(n) { g[55 - n] += v }
        }
        func somma(_ x: ArraySlice<Double>) -> [Double] { x.reduce(into: []) { $0.append(($0.last ?? 0) + $1) } }
        (prima, adesso) = (somma(g[0..<28]), somma(g[28..<56]))
    }

    var confronto: String {
        guard scorso > 0 else { return "in 28 giorni" }
        let d = (totale / scorso - 1) * 100
        return abs(d) < 3 ? "come il mese prima" : "\(d > 0 ? "+" : "\u{2212}")\(Formati.numero(abs(d)))% sul mese prima"
    }
}

private struct DisegnoCumulo: View {
    let c: Cumulo
    var colore: Color

    private struct Segno: Identifiable {
        var id: String { "\(serie)\(giorno)" }
        var serie: String
        var giorno: Int
        var valore: Double
    }

    var body: some View {
        let segni = c.prima.enumerated().map { Segno(serie: "prima", giorno: $0.offset, valore: $0.element) } + c.adesso.enumerated().map { Segno(serie: "adesso", giorno: $0.offset, valore: $0.element) }
        Chart {
            ForEach(segni) { s in
                LineMark(x: .value("Giorno", s.giorno), y: .value("Totale", s.valore), series: .value("Serie", s.serie))
                    .foregroundStyle(s.serie == "adesso" ? colore : Color.primary.opacity(0.2))
                    .lineStyle(StrokeStyle(lineWidth: s.serie == "adesso" ? 2.4 : 1.6, lineCap: .round, lineJoin: .round))
            }
            if let u = c.adesso.last { PointMark(x: .value("Giorno", 27), y: .value("Totale", u)).foregroundStyle(colore).symbolSize(45) }
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartXScale(domain: 0...28)
        .chartYScale(domain: 0...max(1, c.totale, c.scorso) * 1.12)
        .accessibilityHidden(true)
    }
}

private let dueColonne = [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]

struct RiquadriCardio: View {
    @State private var recuperi: [(quando: Date, valore: Traccia.RecuperoFC)] = []

    var body: some View {
        let s = Motore.s.storico, cardio = s.allenamenti.filter(\.cardio)
        let durata = Cumulo(cardio.map { ($0.inizio, $0.minuti) }), calorie = Cumulo(cardio.map { ($0.inizio, $0.kcal ?? 0) })
        let zone = Self.zone(7)
        Sezione(titolo: "Cardio", nota: "ultimi 28 giorni") {
            LazyVGrid(columns: dueColonne, spacing: 12) {
                NavigationLink { TuttiAllenamenti() } label: {
                    Riquadretto(titolo: "Durata", valore: Formati.durata(durata.totale / 60), sotto: durata.confronto) { DisegnoCumulo(c: durata, colore: .azzurro) }
                }
                NavigationLink { VistaTendenza(.metrica(.energia)) } label: {
                    Riquadretto(titolo: "Energia attiva", valore: "\(Formati.numero(calorie.totale)) kcal", sotto: calorie.confronto) { DisegnoCumulo(c: calorie, colore: .azzurro) }
                }
                NavigationLink { VistaTendenza(.metrica(.vo2)) } label: { vo2(s) }
                NavigationLink { ElencoRecuperi(v: recuperi) } label: { recuperoFC }
                NavigationLink { PaginaZone() } label: { focus(zone) }
                NavigationLink { PaginaZone() } label: { zoneFC(zone) }
            }
            .buttonStyle(.plain)
        }
        .task(id: s.allenamenti.first?.id) { recuperi = await Traccia.recuperi(s.allenamenti) }
    }

    /// I secondi in ogni zona degli ultimi giorni, a tutte le ore.
    @MainActor static func zone(_ giorni: Int) -> [Double] {
        let m = Motore.s
        return m.storico.giorni.suffix(giorni).reduce(into: [Double](repeating: 0, count: 6)) { z, d in
            guard let v = m.extra[Formati.iso(d)]?.zone, v.count == 6 else { return }
            for i in 0..<6 { z[i] += v[i] }
        }
    }

    private func vo2(_ s: Storico) -> some View {
        let v = s.ultimo(.vo2)?.valore
        return Riquadretto(titolo: s.vo2Stimato == true ? "VO2 max, stima" : "VO2 max", valore: Metrica.vo2.testo(v), sotto: v == nil ? "Servono tre corse" : Tendenza.metrica(.vo2).stato(Tendenza.metrica(.vo2).serie().ultimo)?.testo ?? "ml/kg/min", tinta: v == nil ? .secondary : .verde) {
            LineaTrend(voce: .metrica(.vo2), giorni: Array(Tendenza.metrica(.vo2).serie().giorni.suffix(90)), altezza: 48)
        }
    }

    private var recuperoFC: some View {
        let u = recuperi.last?.valore
        return Riquadretto(titolo: "Recupero del battito", valore: u.map { "\(Formati.numero($0.calo)) bpm" } ?? "-", sotto: u.map { Traccia.RecuperoFC.gradi[$0.grado] } ?? "Manca il battito dopo", tinta: u == nil ? .secondary : .lilla) {
            if recuperi.count > 1 { LineaFascia(punti: recuperi.map { Punto(ora: $0.quando, valore: $0.valore.calo) }, colore: .lilla, fascia: nil, altezza: 48) } else { Color.clear }
        }
    }

    private func focus(_ zone: [Double]) -> some View {
        let q = FocusCardio.quote(zone), i = q.flatMap { q in q.indices.max { q[$0] < q[$1] } } ?? 0
        return Riquadretto(titolo: "Tipo di lavoro", valore: q.map { "\(Formati.numero($0[i] * 100))%" } ?? "-", sotto: q == nil ? "Nessun dato" : FocusCardio.nomi[i], tinta: q == nil ? .secondary : FocusCardio.colori[i]) {
            GeometryReader { g in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<3, id: \.self) { n in Capsule().fill(FocusCardio.colori[n]).frame(width: max(10, g.size.width * (q?[n] ?? 0)), height: 11) }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    private func zoneFC(_ zone: [Double]) -> some View {
        let veri = Array(zone.dropFirst()), massimo = veri.max() ?? 0, i = veri.firstIndex(of: massimo) ?? 0
        return Riquadretto(titolo: "Zone di battito", valore: massimo > 0 ? "Zona \(i + 1)" : "-", sotto: massimo > 0 ? "\(Formati.durata(massimo / 3600)) in 7 giorni" : "Nessun dato", tinta: massimo > 0 ? ColoriZona.tutti[i + 1] : .secondary) {
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(veri.indices, id: \.self) { n in
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(ColoriZona.tutti[n + 1]).frame(height: max(4, g.size.height * veri[n] / max(1, massimo)))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

/// Le zone della settimana e del mese, in grande.
struct PaginaZone: View {
    @State private var giorni = 7

    var body: some View {
        let z = RiquadriCardio.zone(giorni)
        Pagina(colori: [.arancio]) {
            SceltaPeriodo(giorni: $giorni)
            Vetro(spazio: 14) {
                Text("Tempo in ogni zona").font(.subheadline.weight(.semibold))
                ZoneBattito(zone: z)
                Text("Conta tutta la giornata, non solo gli allenamenti.").font(.caption).foregroundStyle(.secondary)
            }
            FocusCardio(zone: z)
            Vetro(spazio: 8) {
                Label("Come si legge", systemImage: "info.circle").font(.subheadline.weight(.semibold))
                Text("Il lavoro facile costruisce la base e si recupera in fretta. Quello intenso alza il ritmo che riesci a tenere. L'anaerobico serve a poco a poco: stanca molto.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Domanda(testo: "Mi alleno nelle zone giuste per il mio obiettivo?")
        }
        .navigationTitle("Zone di battito")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct ElencoRecuperi: View {
    let v: [(quando: Date, valore: Traccia.RecuperoFC)]

    var body: some View {
        Pagina(colori: [.lilla]) {
            Vetro {
                if v.count > 1 { GraficoLinea(punti: v.map { Punto(ora: $0.quando, valore: $0.valore.calo) }, colore: .lilla, unita: "bpm") }
                Text("Di quanto scende il battito nel primo minuto dopo lo sforzo. Più scende in fretta, più il cuore è allenato. Vale solo se ti fermi davvero alla fine.").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !v.isEmpty {
                Vetro(spazio: 14) {
                    ForEach(v.reversed(), id: \.quando) { x in
                        HStack {
                            Text(Formati.giorno(x.quando)).font(.subheadline)
                            Spacer()
                            Text(Traccia.RecuperoFC.gradi[x.valore.grado]).font(.caption).foregroundStyle(.secondary)
                            Text("\(Formati.numero(x.valore.calo)) bpm").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 72, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .navigationTitle("Recupero del battito")
        .toolbarTitleDisplayMode(.inline)
    }
}

struct RiquadriForza: View {
    var body: some View {
        let fatte = Moduli.s.foto.palestra.fatte.compactMap { s in Formati.daISO(s.data).map { ($0, s) } }
        let serie = Cumulo(fatte.map { ($0.0, Double(CaricoMuscoli.serie($0.1))) }), chili = Cumulo(fatte.map { ($0.0, $0.1.chili) })
        Sezione(titolo: "Forza", nota: "ultimi 28 giorni") {
            LazyVGrid(columns: dueColonne, spacing: 12) {
                NavigationLink(value: PaginaFitness.palestra) {
                    Riquadretto(titolo: "Serie totali", valore: Formati.numero(serie.totale), sotto: serie.confronto) { DisegnoCumulo(c: serie, colore: .corallo) }
                }
                NavigationLink(value: PaginaFitness.palestra) {
                    Riquadretto(titolo: "Volume", valore: "\(Formati.numero(chili.totale)) kg", sotto: chili.confronto) { DisegnoCumulo(c: chili, colore: .corallo) }
                }
            }
            .buttonStyle(.plain)
            RecuperoMuscoli()
        }
    }
}

/// Quanto è pronto ogni gruppo, due per riga.
private struct RecuperoMuscoli: View {
    var body: some View {
        let muscoli = Moduli.s.muscoli.sorted { $0.pronto < $1.pronto }
        if !muscoli.isEmpty {
            NavigationLink { PaginaCarico(muscoli: true) } label: {
                Vetro(spazio: 14) {
                    HStack {
                        Text("Recupero muscolare").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(muscoli.count(where: { $0.pronto >= 80 })) su \(muscoli.count) pronti").font(.footnote).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible())], spacing: 14) {
                        ForEach(muscoli) { m in
                            let colore: Color = m.pronto >= 80 ? .verde : m.pronto >= 50 ? .ambra : .corallo
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 4) {
                                    Text(m.nome).font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                    Spacer(minLength: 2)
                                    Text("\(m.pronto)%").font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(colore)
                                }
                                Tacche(quota: Double(m.pronto) / 100, da: colore.opacity(0.7), a: colore, numero: 14).frame(height: 9)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Le routine di Life, pronte da avviare.
struct RoutineVicine: View {
    var body: some View {
        let v = Moduli.s.foto.palestra.routine
        Sezione(titolo: "Routine", nota: v.isEmpty ? nil : "\(v.count) da Life") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(v) { r in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(r.nome).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(r.esercizi.prefix(4).map(\.nome).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                            Spacer(minLength: 4)
                            HStack {
                                Text("\(r.esercizi.count) esercizi, \(r.serie) serie").font(.caption2).foregroundStyle(.secondary)
                                Spacer(minLength: 4)
                                Button("Inizia \(r.nome)", systemImage: "play.fill") { tocco(); Regia.s.iniziaRoutine(r.id) }
                                    .labelStyle(.iconOnly).font(.footnote.weight(.semibold)).buttonStyle(.glassProminent).buttonBorderShape(.circle)
                            }
                        }
                        .padding(14)
                        .frame(width: 214, height: 132, alignment: .topLeading)
                        .scheda(24, viva: true)
                        .contentShape(Rectangle())
                        .onTapGesture { tocco(); Regia.s.modificaRoutine(r.id) }
                    }
                    Button { tocco(); Regia.s.modificaRoutine(nil) } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus").font(.title3.weight(.semibold))
                            Text("Nuova routine").font(.footnote.weight(.medium))
                        }
                        .foregroundStyle(.secondary)
                        .frame(width: 128, height: 132)
                        .scheda(24, viva: true)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .scrollClipDisabled()
            .padding(.horizontal, -16)
        }
    }
}
