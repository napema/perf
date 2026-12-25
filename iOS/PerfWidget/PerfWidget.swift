import SwiftUI
import WidgetKit

@main
struct WidgetDiPerf: WidgetBundle {
    var body: some Widget { WidgetGiornata() }
}

struct WidgetGiornata: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "perf.giornata", provider: Fornitore()) { v in
            Faccia(foto: v.foto).widgetURL(URL(string: "perf://oggi"))
        }
        .configurationDisplayName("La giornata")
        .description("Recupero, sonno, sforzo e il consiglio di oggi.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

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
        completion(Timeline(entries: [Voce(date: adesso, foto: diOggi(adesso)), Voce(date: mezzanotte, foto: diOggi(mezzanotte))], policy: .after(mezzanotte.addingTimeInterval(6 * 3600))))
    }

    private func diOggi(_ d: Date) -> FotoWidget? { FotoWidget.leggi().flatMap { Calendar.current.isDate($0.giorno, inSameDayAs: d) ? $0 : nil } }
}

private enum Tinta {
    static func rgb(_ e: UInt32) -> Color { Color(red: Double((e >> 16) & 0xFF) / 255, green: Double((e >> 8) & 0xFF) / 255, blue: Double(e & 0xFF) / 255) }
    static let arancio = rgb(0xFF8B3D), lilla = rgb(0xA58CF5), verde = rgb(0x34C77B), ambra = rgb(0xFFB92E), rosso = rgb(0xFF5A52)
    static func recupero(_ v: Int?) -> Color {
        guard let v else { return .secondary }
        return v < 34 ? rosso : v < 67 ? ambra : verde
    }
}

private struct Faccia: View {
    @Environment(\.widgetFamily) private var forma
    let foto: FotoWidget?

    var body: some View {
        switch forma {
        case .accessoryCircular: tondo.containerBackground(.clear, for: .widget)
        case .accessoryRectangular: riga.containerBackground(.clear, for: .widget)
        case .accessoryInline: Text("Recupero \(testo(foto?.recupero)), sforzo \(testo(foto?.sforzo))")
        case .systemMedium: medio.containerBackground(for: .widget) { fondo }
        default: piccolo.containerBackground(for: .widget) { fondo }
        }
    }

    private var fondo: some View {
        ZStack {
            Color("SfondoWidget")
            LinearGradient(colors: [Tinta.recupero(foto?.recupero).opacity(0.18), .clear], startPoint: .top, endPoint: .center)
        }
    }

    private func testo(_ v: Int?) -> String { v.map(String.init) ?? "-" }

    private func anello(_ v: Int?, _ colore: Color, misura: CGFloat, spessore: CGFloat) -> some View {
        ZStack {
            Circle().stroke(colore.opacity(0.18), lineWidth: spessore)
            Circle().trim(from: 0, to: Double(v ?? 0) / 100).stroke(colore, style: StrokeStyle(lineWidth: spessore, lineCap: .round)).rotationEffect(.degrees(-90)).widgetAccentable()
            Text(testo(v)).font(.system(size: misura * 0.36, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6)
        }
        .frame(width: misura, height: misura)
    }

    private var piccolo: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                anello(foto?.recupero, Tinta.recupero(foto?.recupero), misura: 66, spessore: 8)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    numero("Sonno", foto?.sonno, Tinta.lilla)
                    numero("Sforzo", foto?.sforzo, Tinta.arancio)
                }
            }
            Spacer(minLength: 6)
            Text(foto?.titolo ?? "Apri Perf per i dati di oggi").font(.footnote.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Recupero \(testo(foto?.recupero)), sonno \(testo(foto?.sonno)), sforzo \(testo(foto?.sforzo)). \(foto?.titolo ?? "")")
    }

    private func numero(_ nome: String, _ v: Int?, _ colore: Color) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(testo(v)).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit().foregroundStyle(v == nil ? Color.secondary : colore)
            Text(nome).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var medio: some View {
        HStack(spacing: 16) {
            piccolo.frame(width: 128)
            VStack(alignment: .leading, spacing: 5) {
                if let s = foto?.seduta {
                    Label(foto?.sedutaOra.map { "\($0) \(s)" } ?? s, systemImage: "figure.run").font(.caption.weight(.semibold)).foregroundStyle(Tinta.arancio).lineLimit(1)
                }
                Text(foto?.consiglio ?? "Appena arrivano i dati trovi qui che cosa fare.").font(.footnote).lineLimit(5).minimumScaleFactor(0.9)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    if foto?.consiglioDiClaude == true { Text("Claude") }
                    if let a = foto?.aLetto { Label(a, systemImage: "bed.double.fill") }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tondo: some View {
        Gauge(value: Double(foto?.recupero ?? 0), in: 0...100) { Image(systemName: "heart.fill") } currentValueLabel: { Text(testo(foto?.recupero)).monospacedDigit() }
            .gaugeStyle(.accessoryCircular)
            .accessibilityLabel("Recupero \(testo(foto?.recupero))")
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
