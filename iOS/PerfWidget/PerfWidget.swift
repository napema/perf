import SwiftUI
import WidgetKit

@main
struct WidgetDiPerf: WidgetBundle {
    var body: some Widget {
        WidgetGiornata()
        WidgetRiserva()
        WidgetClaude()
        Punteggi().body
        Misure().body
    }
}

struct Punteggi: WidgetBundle {
    var body: some Widget {
        Singolo<Recupero>()
        Singolo<Sonno>()
        Singolo<Sforzo>()
        Singolo<Stress>()
        Singolo<CaricoCardio>()
    }
}

struct Misure: WidgetBundle {
    var body: some Widget {
        Singolo<Riposo>()
        Singolo<Hrv>()
        Singolo<Passi>()
        Singolo<Prossima>()
        Singolo<Letto>()
    }
}

// MARK: Dati

struct Voce: TimelineEntry {
    var date: Date
    var foto: FotoWidget?
}

struct Fornitore: TimelineProvider {
    func placeholder(in context: Context) -> Voce { Voce(date: Date(), foto: .esempio) }
    func getSnapshot(in context: Context, completion: @escaping (Voce) -> Void) {
        completion(Voce(date: Date(), foto: context.isPreview ? .esempio : diOggi(Date())))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Voce>) -> Void) {
        let adesso = Date()
        // A mezzanotte i numeri di ieri spariscono: i nuovi li porta Perf.
        let mezzanotte = Calendar.current.startOfDay(for: adesso.addingTimeInterval(86_400))
        let foto = diOggi(adesso), inizio = Calendar.current.startOfDay(for: adesso)
        // A ogni parte del giorno le parole cambiano da sole.
        let cambi = (foto?.momenti ?? []).map { inizio.addingTimeInterval(Double($0.da) * 3600) }.filter { $0 > adesso && $0 < mezzanotte }
        let voci = [Voce(date: adesso, foto: foto)] + cambi.map { Voce(date: $0, foto: foto) } + [Voce(date: mezzanotte, foto: diOggi(mezzanotte))]
        completion(Timeline(entries: voci, policy: .after(mezzanotte.addingTimeInterval(6 * 3600))))
    }

    private func diOggi(_ d: Date) -> FotoWidget? { FotoWidget.leggi().flatMap { Calendar.current.isDate($0.giorno, inSameDayAs: d) ? $0 : nil } }
}

// MARK: Aspetto

private enum Tinta {
    static func rgb(_ e: UInt32) -> Color { Color(red: Double((e >> 16) & 0xFF) / 255, green: Double((e >> 8) & 0xFF) / 255, blue: Double(e & 0xFF) / 255) }
    static let arancio = rgb(0xFF8B3D), lilla = rgb(0xA58CF5), verde = rgb(0x34C77B), ambra = rgb(0xFFB92E), rosso = rgb(0xFF5A52), corallo = rgb(0xFF6B61)
    static let grafite = rgb(0x2B313B), notte = rgb(0x1D2128)
    static let tenue = Color.white.opacity(0.66)

    static func recupero(_ quota: Double?) -> Color {
        guard let quota else { return rgb(0x8A93A3) }
        return quota < 0.34 ? rosso : quota < 0.67 ? ambra : verde
    }
}

private extension View {
    /// Il fondo di tutti: il colore della misura in alto, grafite sotto.
    func fondo(_ colore: Color) -> some View {
        containerBackground(for: .widget) {
            LinearGradient(stops: [
                .init(color: Tinta.grafite.mix(with: colore, by: 0.5), location: 0),
                .init(color: Tinta.grafite.mix(with: colore, by: 0.12), location: 0.5),
                .init(color: Tinta.notte, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }
}

private struct Testata: View {
    let nome: String
    let simbolo: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: simbolo).font(.caption2.weight(.bold))
            Text(nome).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(.white.opacity(0.9))
    }
}

private struct Numero: View {
    let valore: String
    var unita = ""
    var misura: CGFloat = 38
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: unita == "%" ? 1 : 4) {
            Text(valore).font(.system(size: misura, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white).widgetAccentable()
            if !unita.isEmpty { Text(unita).font(.system(size: unita == "%" ? misura * 0.62 : 14, weight: .semibold, design: .rounded)).foregroundStyle(unita == "%" ? .white : Tinta.tenue) }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// Sette giorni in fila, oggi acceso.
private struct Barrette: View {
    let giorni: [Double?]
    let colore: Color

    var body: some View {
        let pieni = giorni.compactMap { $0 }
        let massimo = pieni.max() ?? 1, minimo = pieni.min() ?? 0
        // Il battito varia di poco: si parte da sotto il minimo, così le differenze si vedono.
        let base = minimo > massimo * 0.5 ? minimo - (massimo - minimo) * 0.6 - 0.5 : 0
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(giorni.indices, id: \.self) { i in
                    let quota = giorni[i].map { ($0 - base) / max(0.001, massimo - base) } ?? 0
                    let ultimo = i == giorni.count - 1
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(giorni[i] == nil ? Color.white.opacity(0.12) : ultimo ? colore : Color.white.opacity(0.3))
                        .widgetAccentable(ultimo)
                        .frame(height: max(4, g.size.height * quota))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

// MARK: Una misura per widget

/// Che cosa mostra un widget singolo.
struct Quale: Sendable {
    enum Forma: Sendable { case tacche, giorni, testo }
    var chiave: String
    var nome: String
    var simbolo: String
    var colore: UInt32
    var forma: Forma
    var descrizione: String
    /// La pagina di Perf che si apre toccandolo.
    var apre: String
}

protocol UnaMisura { static var q: Quale { get } }

enum Recupero: UnaMisura { static let q = Quale(chiave: "recupero", nome: "Recupero", simbolo: "heart.fill", colore: 0x34C77B, forma: .tacche, descrizione: "Quanto sei pronto oggi.", apre: "recupero") }
enum Sonno: UnaMisura { static let q = Quale(chiave: "sonno", nome: "Sonno", simbolo: "moon.fill", colore: 0xA58CF5, forma: .tacche, descrizione: "Quanto hai dormito e com'è andata.", apre: "sonno") }
enum Sforzo: UnaMisura { static let q = Quale(chiave: "sforzo", nome: "Sforzo", simbolo: "flame.fill", colore: 0xFF8B3D, forma: .tacche, descrizione: "Quanto hai caricato oggi, con l'obiettivo.", apre: "sforzo") }
enum Stress: UnaMisura { static let q = Quale(chiave: "stress", nome: "Stress", simbolo: "waveform.path", colore: 0x4AB4FF, forma: .tacche, descrizione: "Lo stress medio della giornata.", apre: "stress") }
enum CaricoCardio: UnaMisura { static let q = Quale(chiave: "carico", nome: "Carico", simbolo: "chart.bar.fill", colore: 0xFFB92E, forma: .giorni, descrizione: "Se ti stai allenando il giusto.", apre: "fitness") }
enum Riposo: UnaMisura { static let q = Quale(chiave: "riposo", nome: "Battito a riposo", simbolo: "heart.text.square.fill", colore: 0xFF6B7D, forma: .giorni, descrizione: "Il battito a riposo degli ultimi sette giorni.", apre: "riposo") }
enum Hrv: UnaMisura { static let q = Quale(chiave: "hrv", nome: "HRV", simbolo: "waveform.path.ecg", colore: 0x7C8CFF, forma: .giorni, descrizione: "La variabilità del battito degli ultimi sette giorni.", apre: "hrv") }
enum Passi: UnaMisura { static let q = Quale(chiave: "passi", nome: "Passi", simbolo: "figure.walk", colore: 0x3ED0B0, forma: .giorni, descrizione: "I passi di oggi e della settimana.", apre: "passi") }
enum Prossima: UnaMisura { static let q = Quale(chiave: "seduta", nome: "Prossima seduta", simbolo: "figure.run", colore: 0xFF8B3D, forma: .testo, descrizione: "Il prossimo allenamento del piano.", apre: "fitness") }
enum Letto: UnaMisura { static let q = Quale(chiave: "letto", nome: "A letto entro", simbolo: "bed.double.fill", colore: 0x6C6FE0, forma: .testo, descrizione: "A che ora andare a dormire stasera.", apre: "sonno") }

struct Singolo<U: UnaMisura>: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "perf.\(U.q.chiave)", provider: Fornitore()) { v in
            FacciaMisura(q: U.q, m: v.foto?.misure?[U.q.chiave]).widgetURL(URL(string: "perf://\(U.q.apre)"))
        }
        .configurationDisplayName(U.q.nome)
        .description(U.q.descrizione)
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct FacciaMisura: View {
    @Environment(\.widgetFamily) private var famiglia
    let q: Quale
    let m: FotoWidget.Misura?

    private var colore: Color { q.chiave == "recupero" ? Tinta.recupero(m?.quota) : Tinta.rgb(q.colore) }
    private var valore: String { m?.valore ?? "-" }
    private var nota: String { m?.nota ?? "Apri Perf per i dati di oggi" }

    var body: some View {
        switch famiglia {
        case .accessoryCircular: tondo.containerBackground(.clear, for: .widget)
        case .accessoryRectangular: riga.containerBackground(.clear, for: .widget)
        default: piccolo.fondo(colore)
        }
    }

    private var piccolo: some View {
        VStack(alignment: .leading, spacing: 0) {
            Testata(nome: q.nome, simbolo: q.simbolo)
            Spacer(minLength: 2)
            Numero(valore: valore, unita: m?.unita ?? "")
            Text(nota).font(q.forma == .testo ? .footnote.weight(.medium) : .caption.weight(.medium)).foregroundStyle(q.forma == .testo ? .white.opacity(0.85) : Tinta.tenue)
                .lineLimit(q.forma == .testo ? 3 : 1).minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            switch q.forma {
            case .tacche: BarraRiserva(quota: m?.quota, da: colore.mix(with: .white, by: 0.35), a: colore, altezza: 34)
            case .giorni: Barrette(giorni: m?.giorni ?? Array(repeating: nil, count: 7), colore: colore).frame(height: 38)
            case .testo: EmptyView()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var tondo: some View {
        if q.forma == .tacche {
            Gauge(value: m?.quota ?? 0) { Image(systemName: q.simbolo) } currentValueLabel: {
                Text(q.chiave == "sonno" ? m?.quota.map { "\(Int(($0 * 100).rounded()))" } ?? "-" : valore).monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
            .accessibilityLabel("\(q.nome) \(valore)")
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: q.simbolo).font(.caption2.weight(.semibold))
                    Text(valore).font(.system(.callout, design: .rounded, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.45).widgetAccentable()
                }
                .padding(.horizontal, 5)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(q.nome) \(valore)")
        }
    }

    private var riga: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(q.nome, systemImage: q.simbolo).font(.caption.weight(.semibold)).widgetAccentable()
            Text([valore, m?.unita == "%" ? nil : m?.unita].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit().lineLimit(1)
            Text(nota).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Riserva di energia

struct WidgetRiserva: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "perf.riserva", provider: Fornitore()) { v in
            FacciaRiserva(foto: v.foto).widgetURL(URL(string: "perf://energia"))
        }
        .configurationDisplayName("Riserva di energia")
        .description("Quanta ne resta, quanta ne hai ricaricata e quanta ne hai spesa.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct FacciaRiserva: View {
    @Environment(\.widgetFamily) private var famiglia
    let foto: FotoWidget?

    private var energia: Int? { foto?.energia }
    private var quota: Double? { energia.map { Double($0) / 100 } }
    private var numero: String { energia.map(String.init) ?? "-" }

    var body: some View {
        switch famiglia {
        case .accessoryCircular:
            Gauge(value: quota ?? 0) { Image(systemName: "bolt.fill") } currentValueLabel: { Text(numero).monospacedDigit() }
                .gaugeStyle(.accessoryCircular)
                .accessibilityLabel("Energia \(numero)")
                .containerBackground(.clear, for: .widget)
        case .accessoryRectangular: riga.containerBackground(.clear, for: .widget)
        default: piccolo.fondo(energia == nil ? Tinta.rgb(0x8A93A3) : TintaRiserva.colori(energia).1)
        }
    }

    private var piccolo: some View {
        let (da, a) = TintaRiserva.colori(energia)
        return VStack(alignment: .leading, spacing: 0) {
            Testata(nome: "Riserva di energia", simbolo: "bolt.fill")
            Spacer(minLength: 0)
            Numero(valore: numero, unita: energia == nil ? "" : "%", misura: 36)
            sotto.font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 5)
            BarraRiserva(quota: quota, da: da, a: a, altezza: 32)
            PilloleRiserva(ricaricato: foto?.carica?.ricaricato, consumato: foto?.carica?.consumato).padding(.top, 6)
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private var sotto: Text {
        guard let c = foto?.carica else { return Text(foto == nil ? "Apri Perf per i dati di oggi" : "Serve la notte per saperlo").foregroundStyle(Tinta.tenue) }
        let quanto = Text("\(c.ultima)%").foregroundStyle(TintaRiserva.lime).bold()
        return Text("Ultima carica al \(quanto)").foregroundStyle(Tinta.tenue)
    }

    private var riga: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(energia == nil ? "Energia -" : "Energia \(numero)%", systemImage: "bolt.fill").font(.headline).widgetAccentable()
            Gauge(value: quota ?? 0) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
            Text(foto?.carica.map { "Caricata \($0.ricaricato), spesa \($0.consumato)" } ?? "Serve la notte").font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Claude

struct WidgetClaude: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "perf.claude", provider: Fornitore()) { v in
            FacciaClaude(adesso: v.foto?.adesso(v.date)).widgetURL(URL(string: v.foto?.adesso(v.date)?.apri ?? "perf://chiedi"))
        }
        .configurationDisplayName("Claude")
        .description("Che cosa conta a quest'ora. Toccalo per aprire la pagina giusta.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct FacciaClaude: View {
    @Environment(\.widgetFamily) private var famiglia
    let adesso: FotoWidget.Adesso?
    private var titolo: String { adesso?.titolo ?? "Buongiorno" }
    private var testo: String { adesso?.testo ?? "Appena arrivano i dati di oggi trovi qui che cosa fare." }

    var body: some View {
        if famiglia == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                Text(titolo).font(.headline).lineLimit(1).widgetAccentable()
                Text(testo).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading).containerBackground(.clear, for: .widget)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Testata(nome: adesso?.diClaude == true ? "Claude" : "Oggi", simbolo: "sparkles")
                Text(titolo).font(.headline).foregroundStyle(.white).lineLimit(2)
                Text(testo).font(.subheadline).foregroundStyle(Tinta.tenue).lineSpacing(2).lineLimit(4).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .fondo(Tinta.corallo)
        }
    }
}

// MARK: La giornata

struct WidgetGiornata: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "perf.giornata", provider: Fornitore()) { v in
            FacciaGiornata(foto: v.foto).widgetURL(URL(string: "perf://oggi"))
        }
        .configurationDisplayName("La giornata")
        .description("Recupero, sonno e sforzo insieme, con la prossima seduta.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct FacciaGiornata: View {
    @Environment(\.widgetFamily) private var famiglia
    let foto: FotoWidget?

    private var recupero: Color { Tinta.recupero(foto?.recupero.map { Double($0) / 100 }) }

    var body: some View {
        switch famiglia {
        case .accessoryRectangular: riga.containerBackground(.clear, for: .widget)
        case .accessoryInline: Text("Recupero \(testo(foto?.recupero)), sforzo \(testo(foto?.sforzo))")
        case .systemMedium: medio.fondo(recupero)
        default: piccolo.fondo(recupero)
        }
    }

    private func testo(_ v: Int?) -> String { v.map(String.init) ?? "-" }

    private var piccolo: some View {
        VStack(alignment: .leading, spacing: 0) {
            Testata(nome: foto?.titolo ?? "Apri Perf", simbolo: "heart.fill")
            Spacer(minLength: 6)
            VStack(spacing: 9) {
                barra("Recupero", foto?.recupero, recupero)
                barra("Sonno", foto?.sonno, Tinta.lilla)
                barra("Sforzo", foto?.sforzo, Tinta.arancio)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func barra(_ nome: String, _ v: Int?, _ colore: Color) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(nome).font(.caption2.weight(.medium)).foregroundStyle(Tinta.tenue)
                Spacer(minLength: 4)
                Text(testo(v)).font(.system(.callout, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(.white)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule().fill(colore).widgetAccentable().frame(width: g.size.width * min(1, Double(v ?? 0) / 100))
                }
            }
            .frame(height: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nome) \(testo(v))")
    }

    private var medio: some View {
        VStack(alignment: .leading, spacing: 0) {
            Testata(nome: foto?.titolo ?? "Apri Perf per i dati di oggi", simbolo: "heart.fill")
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                anello("Recupero", foto?.recupero, recupero)
                anello("Sonno", foto?.sonno, Tinta.lilla)
                anello("Sforzo", foto?.sforzo, Tinta.arancio)
                anello("Energia", foto?.energia, TintaRiserva.colori(foto?.energia).1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 12) {
                if let s = foto?.seduta { Label(foto?.sedutaOra.map { "\($0) \(s)" } ?? s, systemImage: "figure.run") }
                Spacer(minLength: 0)
                if let a = foto?.aLetto { Label(a, systemImage: "bed.double.fill").fixedSize() }
            }
            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func anello(_ nome: String, _ v: Int?, _ colore: Color) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: 6)
                Circle().trim(from: 0, to: Double(v ?? 0) / 100).stroke(colore, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).widgetAccentable()
                Text(testo(v)).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)
            Text(nome).font(.caption2.weight(.medium)).foregroundStyle(Tinta.tenue)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nome) \(testo(v))")
    }

    private var riga: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Recupero \(testo(foto?.recupero))").font(.headline).widgetAccentable()
            Text("Sonno \(testo(foto?.sonno))  Sforzo \(testo(foto?.sforzo))").font(.caption)
            Text(foto?.seduta ?? foto?.titolo ?? "Apri Perf").font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
