import Charts
import SwiftUI
import UIKit

extension Color {
    init(esadecimale: UInt32) {
        self.init(red: Double((esadecimale >> 16) & 0xFF) / 255, green: Double((esadecimale >> 8) & 0xFF) / 255, blue: Double(esadecimale & 0xFF) / 255)
    }

    /// Da "#30D158", come arrivano da Life.
    static func esa(_ testo: String) -> Color { Color(esadecimale: UInt32(testo.trimmingCharacters(in: ["#"]), radix: 16) ?? 0x8E8E93) }

    static let corallo = Color(esadecimale: 0xFF6B61)
    static let arancio = Color(esadecimale: 0xFF8B3D)
    static let ambra = Color(esadecimale: 0xFFB92E)
    static let verde = Color(esadecimale: 0x34C77B)
    static let lilla = Color(esadecimale: 0xA58CF5)
    static let azzurro = Color(esadecimale: 0x4AB4FF)
}

extension Punteggio {
    var colore: Color {
        switch self {
        case .sforzo: .arancio
        case .recupero: .verde
        case .sonno: .lilla
        case .energia: .ambra
        case .stress: .azzurro
        }
    }

    /// Il recupero cambia colore con il livello, come in Whoop.
    func colore(_ valore: Int?) -> Color {
        guard self == .recupero else { return colore }
        return Livello(valore).colore
    }

    func giudizio(_ v: Int?) -> String {
        guard let v else { return "In attesa" }
        switch self {
        case .sforzo: return v < 25 ? "Leggero" : v < 50 ? "Moderato" : v < 75 ? "Alto" : "Molto alto"
        case .recupero: return v < 34 ? "Basso" : v < 67 ? "Medio" : "Alto"
        case .sonno: return v < 60 ? "Scarso" : v < 75 ? "Discreto" : v < 88 ? "Buono" : "Ottimo"
        case .energia: return v < 25 ? "Quasi finita" : v < 50 ? "Media" : v < 75 ? "Buona" : "Piena"
        case .stress: return v < 30 ? "Basso" : v < 60 ? "Medio" : "Alto"
        }
    }
}

extension Livello {
    var colore: Color {
        switch self {
        case .impara: .secondary
        case .recupera: Color(esadecimale: 0xFF5A52)
        case .misura: .ambra
        case .spingi: .verde
        }
    }
}

extension Notte.Fase.Stadio {
    var colore: Color {
        switch self {
        case .sveglio: .arancio
        case .rem: .azzurro
        case .leggero: Color(esadecimale: 0x8C7BEA)
        case .profondo: Color(esadecimale: 0x5A45C8)
        }
    }

    var riga: Int {
        switch self {
        case .sveglio: 3
        case .rem: 2
        case .leggero: 1
        case .profondo: 0
        }
    }
}

@MainActor
func tocco() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }

@MainActor
func toccoRiuscito() { UINotificationFeedbackGenerator().notificationOccurred(.success) }

/// Il fondo di ogni pagina, lo stesso di Life: nero neutro, con una luce sola in alto a sinistra del colore della pagina.
/// I colori chiari si dosano meno, gli scuri di più. Mai un secondo colore, mai blu notte.
struct SfondoVivo: View {
    let colori: [Color]
    private static let gradini: [(quanto: Double, dove: CGFloat)] = [(1, 0), (0.78, 0.18), (0.50, 0.38), (0.25, 0.58), (0.08, 0.80), (0, 1)]
    @Environment(\.colorScheme) private var schema

    var body: some View {
        let luce = (colori.first ?? .azzurro).comeLuce
        let dose = self.dose(luce)
        GeometryReader { g in
            ZStack {
                Color("Sfondo")
                RadialGradient(
                    stops: Self.gradini.map { Gradient.Stop(color: luce.opacity(dose * $0.quanto), location: $0.dove) },
                    center: UnitPoint(x: 0.2, y: 0), startRadius: 0, endRadius: max(1, g.size.width * 1.05)
                )
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.5), value: colori)
        .accessibilityHidden(true)
    }

    private func dose(_ c: Color) -> Double {
        let peso = pow(0.32 / max(0.05, c.chiarezza), 0.4)
        return min(0.24, max(0.12, 0.18 * peso)) * (schema == .dark ? 1 : 0.6)
    }
}

private extension Color {
    /// Quanto è chiaro all'occhio, da 0 a 1.
    var chiarezza: Double {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func l(_ c: CGFloat) -> Double { c <= 0.03928 ? Double(c) / 12.92 : pow((Double(c) + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b)
    }

    /// Il giallo sfumato sul nero diventa oliva: come luce si usa la sua ambra.
    var comeLuce: Color {
        var (h, s, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return h > 0.1 && h < 0.2 ? Color(hue: 0.085, saturation: Double(s), brightness: Double(b)) : self
    }
}

extension View {
    /// Il vetro delle schede, fumé: sotto resta un velo del colore della scheda, così i testi si leggono.
    /// `tinta` lo scalda appena, solo per quello che chiede attenzione; `viva` risponde al dito.
    func scheda(_ raggio: CGFloat = 24, tinta: Color? = nil, viva: Bool = false) -> some View {
        scheda(in: RoundedRectangle(cornerRadius: raggio, style: .continuous), tinta: tinta, viva: viva)
    }

    func scheda(in forma: some Shape, tinta: Color? = nil, viva: Bool = false) -> some View {
        let base = Color("Scheda")
        let colore = tinta.map { base.mix(with: $0, by: 0.12) } ?? base
        return glassEffect(.regular.tint(colore.opacity(0.55)).interactive(viva), in: forma)
    }
}

/// Una scheda di vetro.
struct Vetro<Contenuto: View>: View {
    var spazio: CGFloat = 12
    var tinta: Color? = nil
    @ViewBuilder var contenuto: () -> Contenuto

    var body: some View {
        VStack(alignment: .leading, spacing: spazio) { contenuto() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scheda(tinta: tinta)
    }
}

/// La pagina di ogni tab: sfondo vivo, scorrimento, stessi margini.
struct Pagina<Contenuto: View>: View {
    var colori: [Color]
    @ViewBuilder var contenuto: () -> Contenuto

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) { contenuto() }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { SfondoVivo(colori: colori) }
    }
}

struct Icona3D: View {
    let oggetto: Oggetto
    var misura: CGFloat = 28
    var body: some View {
        Image(oggetto.rawValue).resizable().scaledToFit().frame(width: misura, height: misura).accessibilityHidden(true)
    }
}

struct Sezione<Contenuto: View>: View {
    let titolo: String
    var nota: String? = nil
    @ViewBuilder var contenuto: () -> Contenuto

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(titolo).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if let nota { Text(nota).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 4)
            contenuto()
        }
    }
}

/// Il titolo dentro una scheda: icona, nome e quello che c'è a destra.
struct Intestazione: View {
    var oggetto: Oggetto
    var titolo: String
    var coda: String? = nil
    var freccia = false

    var body: some View {
        HStack(spacing: 8) {
            Icona3D(oggetto: oggetto, misura: 24)
            Text(titolo).font(.subheadline.weight(.semibold))
            Spacer(minLength: 4)
            if let coda { Text(coda).font(.footnote).foregroundStyle(.secondary).monospacedDigit() }
            if freccia { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
    }
}

struct Anello<Centro: View>: View {
    var valore: Double?
    var colore: Color
    var misura: CGFloat = 92
    var spessore: CGFloat = 10
    /// Una fascia da raggiungere, da 0 a 1.
    var fascia: ClosedRange<Double>? = nil
    @ViewBuilder var centro: () -> Centro

    var body: some View {
        ZStack {
            Circle().stroke(colore.opacity(0.16), lineWidth: spessore)
            if let fascia {
                Circle().trim(from: fascia.lowerBound, to: fascia.upperBound)
                    .stroke(colore.opacity(0.32), style: StrokeStyle(lineWidth: spessore, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Circle().trim(from: 0, to: min(1, max(0, valore ?? 0)))
                .stroke(AngularGradient(colors: [colore.opacity(0.7), colore], center: .center, startAngle: .zero, endAngle: .degrees(360 * max(0.05, valore ?? 0))),
                        style: StrokeStyle(lineWidth: spessore, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(valore == nil ? 0 : 1)
            centro()
        }
        .frame(width: misura, height: misura)
        .animation(.spring(duration: 0.7), value: valore)
    }
}

/// Un numero grande con la sua etichetta.
struct Dato: View {
    let nome: String
    let valore: String
    var unita: String = ""
    var colore: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(nome).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valore).font(.title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit()
                if !unita.isEmpty { Text(unita).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(colore ?? .primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct Barra: View {
    var quota: Double
    var colore: Color
    var altezza: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(colore.opacity(0.16))
                Capsule().fill(colore).frame(width: max(altezza, g.size.width * min(1, max(0, quota.isFinite ? quota : 0))))
            }
        }
        .frame(height: altezza)
    }
}

/// Dove cade una misura rispetto alla sua fascia abituale.
struct RigaFascia: View {
    let parametro: Parametro

    private var colore: Color {
        guard let p = parametro.posizione else { return .secondary }
        switch (p, parametro.metrica.megliosu) {
        case (.dentro, _), (.sopra, .some(true)), (.sotto, .some(false)): return .verde
        default: return .arancio
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(parametro.metrica.nome).font(.subheadline)
                if let b = parametro.basso, let a = parametro.alto {
                    Text("Di solito \(parametro.metrica.testo(b)) a \(parametro.metrica.testo(a))").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("Fascia in arrivo dopo 5 notti").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let f = parametro.frazione {
                Righello(frazione: f, colore: colore).frame(width: 74)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(parametro.metrica.testo(parametro.valore)).font(.body.weight(.semibold)).fontDesign(.rounded).monospacedDigit()
                Text(parametro.metrica.unita).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(minWidth: 62, alignment: .trailing)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct PulsantePieno: View {
    let testo: String
    var simbolo: String? = nil
    var occupato = false
    let azione: () -> Void

    var body: some View {
        Button {
            tocco()
            azione()
        } label: {
            HStack(spacing: 8) {
                if occupato { ProgressView().tint(.white) } else if let simbolo { Image(systemName: simbolo) }
                Text(testo).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34)
        }
        .buttonStyle(.glassProminent)
        .disabled(occupato)
    }
}

// MARK: Grafici

/// Una linea nel tempo con la fascia abituale e il valore sotto il dito.
struct GraficoLinea: View {
    let punti: [Punto]
    var colore: Color
    var decimali = 0
    var unita = ""
    var fascia: (Double, Double)? = nil
    var scala: ClosedRange<Double>? = nil
    var aOre = false
    var altezza: CGFloat = 170
    /// Per i numeri che si scrivono in un altro modo, come il passo.
    var formato: ((Double) -> String)?
    @State private var scelto: Date?

    private var vicino: Punto? {
        guard let scelto else { return nil }
        return punti.min { abs($0.ora.timeIntervalSince(scelto)) < abs($1.ora.timeIntervalSince(scelto)) }
    }

    private var dominio: ClosedRange<Double> {
        if let scala { return scala }
        let tutti = punti.map(\.valore) + (fascia.map { [$0.0, $0.1] } ?? [])
        let a = tutti.min() ?? 0, b = tutti.max() ?? 1
        let margine = max((b - a) * 0.15, 0.5)
        return max(0, a - margine)...(b + margine)
    }

    var body: some View {
        if punti.count < 2 {
            Text("Il grafico arriva con qualche giorno di dati in più.")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 70)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(vicino.map { "\(aOre ? Formati.ora($0.ora) : Formati.giorno($0.ora)): \(formato?($0.valore) ?? "\(Formati.numero($0.valore, decimali: decimali)) \(unita)")" } ?? " ")
                    .font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                Chart {
                    if let fascia, let da = punti.first?.ora, let a = punti.last?.ora {
                        RectangleMark(xStart: .value("Da", da), xEnd: .value("A", a), yStart: .value("Basso", fascia.0), yEnd: .value("Alto", fascia.1))
                            .foregroundStyle(colore.opacity(0.10))
                    }
                    ForEach(punti) { p in
                        AreaMark(x: .value("Quando", p.ora), yStart: .value("Base", dominio.lowerBound), yEnd: .value("Valore", p.valore))
                            .foregroundStyle(LinearGradient(colors: [colore.opacity(0.28), colore.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Quando", p.ora), y: .value("Valore", p.valore))
                            .foregroundStyle(colore)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                    }
                    if let v = vicino {
                        RuleMark(x: .value("Quando", v.ora)).foregroundStyle(.secondary.opacity(0.4))
                        PointMark(x: .value("Quando", v.ora), y: .value("Valore", v.valore)).foregroundStyle(colore).symbolSize(70)
                    }
                }
                .chartYScale(domain: dominio)
                .chartXSelection(value: $scelto)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine()
                        AxisValueLabel {
                            if let n = v.as(Double.self) {
                                Text(formato?(n).replacingOccurrences(of: " /km", with: "") ?? n.formatted(.number.precision(.fractionLength(0...2)).locale(Formati.it)))
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine()
                        if aOre {
                            AxisValueLabel { EtichettaOra(v) }
                        } else {
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Formati.it))
                        }
                    }
                }
                .frame(height: altezza)
            }
        }
    }
}

/// L'ora sotto un grafico. Con la misura scelta dal grafico l'ultima cifra a volte sparisce.
struct EtichettaOra: View {
    let valore: AxisValue
    var corta = false

    init(_ valore: AxisValue, corta: Bool = false) { (self.valore, self.corta) = (valore, corta) }

    var body: some View {
        if let d = valore.as(Date.self) { Text(corta ? String(Formati.ora(d).prefix(2)) : Formati.ora(d)).fixedSize() }
    }
}

/// Le barre degli ultimi giorni.
struct GraficoBarre: View {
    let punti: [Punto]
    var colore: Color
    var altezza: CGFloat = 130

    var body: some View {
        Chart(punti) { p in
            BarMark(x: .value("Giorno", p.ora, unit: .day), y: .value("Valore", p.valore), width: .ratio(0.62))
                .foregroundStyle(colore.gradient)
                .cornerRadius(5)
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: max(1, punti.count / 7))) { _ in
                AxisValueLabel(format: .dateTime.day().locale(Formati.it))
            }
        }
        .frame(height: altezza)
    }
}

/// Una linea piccola dentro una scheda.
struct Lineetta: View {
    let punti: [Punto]
    let colore: Color
    var scala: ClosedRange<Double> = 0...100

    var body: some View {
        Chart(punti) { p in
            // La base è il fondo della scala: da zero uscirebbe dalla scheda.
            AreaMark(x: .value("Ora", p.ora), yStart: .value("Base", scala.lowerBound), yEnd: .value("Valore", p.valore))
                .foregroundStyle(LinearGradient(colors: [colore.opacity(0.35), colore.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Ora", p.ora), y: .value("Valore", p.valore))
                .foregroundStyle(colore)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                .interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: scala)
        .frame(height: 44)
        .accessibilityHidden(true)
    }
}

/// Sette, trenta o novanta giorni.
struct SceltaPeriodo: View {
    @Binding var giorni: Int
    var body: some View {
        Picker("Periodo", selection: $giorni) {
            Text("7 giorni").tag(7)
            Text("30 giorni").tag(30)
            Text("90 giorni").tag(90)
        }
        .pickerStyle(.segmented)
    }
}
