import Charts
import SwiftUI

/// Le ventiquattro ore in tondo: la notte che ti aspetta fuori, quella passata dentro.
struct OrologioNotte: View {
    let g: Giornata

    private struct Arco {
        var da: Double
        var a: Double
        var raggio: CGFloat
        var spessore: CGFloat
        var colore: Color
    }

    private static func ore(_ d: Date) -> Double {
        let p = Calendar.current.dateComponents([.hour, .minute], from: d)
        return Double(p.hour ?? 0) + Double(p.minute ?? 0) / 60
    }

    var body: some View {
        let letto = g.aLettoEntro, sveglia = g.ritmo?.sveglia
        VStack(spacing: 14) {
            ZStack {
                Canvas { contesto, spazio in
                    let centro = CGPoint(x: spazio.width / 2, y: spazio.height / 2), r = min(spazio.width, spazio.height) / 2 - 12
                    // La mezzanotte sta in alto.
                    func angolo(_ ora: Double) -> Angle { .degrees(ora / 24 * 360 - 90) }
                    func punto(_ ora: Double, _ raggio: CGFloat) -> CGPoint {
                        let a = angolo(ora).radians
                        return CGPoint(x: centro.x + cos(a) * raggio, y: centro.y + sin(a) * raggio)
                    }
                    func disegna(_ x: Arco) {
                        var p = Path()
                        let fine = x.a < x.da ? x.a + 24 : x.a
                        p.addArc(center: centro, radius: x.raggio, startAngle: angolo(x.da), endAngle: angolo(fine), clockwise: false)
                        contesto.stroke(p, with: .color(x.colore), style: StrokeStyle(lineWidth: x.spessore, lineCap: .round))
                    }
                    contesto.stroke(Path(ellipseIn: CGRect(x: centro.x - r, y: centro.y - r, width: r * 2, height: r * 2)), with: .color(.primary.opacity(0.08)), lineWidth: 20)
                    for h in 0..<24 {
                        var t = Path()
                        t.move(to: punto(Double(h), r - 17))
                        t.addLine(to: punto(Double(h), r - (h % 6 == 0 ? 25 : 21)))
                        contesto.stroke(t, with: .color(.primary.opacity(h % 6 == 0 ? 0.5 : 0.2)), lineWidth: 1.5)
                        if h % 6 == 0 { contesto.draw(Text(String(format: "%02d", h)).font(.caption2).foregroundStyle(.secondary), at: punto(Double(h), r - 36)) }
                    }
                    if let letto, let sveglia {
                        disegna(Arco(da: letto - 1, a: letto, raggio: r, spessore: 6, colore: Color.ambra.opacity(0.8)))
                        disegna(Arco(da: letto, a: sveglia, raggio: r, spessore: 20, colore: .lilla))
                    }
                    if let n = g.notte { disegna(Arco(da: Self.ore(n.inizio), a: Self.ore(n.fine), raggio: r - 52, spessore: 5, colore: Color.azzurro.opacity(0.75))) }
                    if Calendar.current.isDateInToday(g.giorno) {
                        let p = punto(Self.ore(Date()), r)
                        contesto.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(.white))
                    }
                }
                VStack(spacing: 1) {
                    Image(systemName: "bed.double.fill").font(.footnote).foregroundStyle(Color.lilla)
                    Text("A letto entro").font(.caption2).foregroundStyle(.secondary)
                    Text(Formati.ora(letto)).font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                }
            }
            .frame(height: 264)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("A letto entro le \(Formati.ora(letto)), sveglia alle \(Formati.ora(sveglia))")
            HStack {
                Dato(nome: "Sonno necessario", valore: Formati.durata(g.bisognoStanotte))
                Dato(nome: "Rilassati dalle", valore: Formati.ora(letto.map { $0 - 1 }), colore: .ambra)
                Dato(nome: "Sveglia solita", valore: Formati.ora(sveglia))
            }
            HStack(spacing: 14) {
                Label("Stanotte", systemImage: "circle.fill").foregroundStyle(Color.lilla)
                if g.notte != nil { Label("La notte passata", systemImage: "circle.fill").foregroundStyle(Color.azzurro) }
                Label("Adesso", systemImage: "circle.fill").foregroundStyle(.white)
            }
            .font(.caption2)
        }
        .frame(maxWidth: .infinity)
    }
}

/// La batteria della riserva di energia, coricata.
struct Batteria: View {
    var valore: Int?

    var body: some View {
        let (da, a) = TintaRiserva.colori(valore)
        let quota = Double(valore ?? 0) / 100
        HStack(spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).fill(a.opacity(0.14))
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(LinearGradient(colors: [da, a], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(14, (g.size.width - 12) * quota))
                        .padding(6)
                        .opacity(valore == nil ? 0 : 1)
                    RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(a.opacity(0.6), lineWidth: 2)
                }
            }
            .frame(width: 200, height: 96)
            .overlay {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Image(systemName: "bolt.fill").font(.headline)
                    Text(Formati.intero(valore)).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                    if valore != nil { Text("%").font(.title3.weight(.semibold)) }
                }
                .foregroundStyle(.white).shadow(color: .black.opacity(0.55), radius: 5)
            }
            Capsule().fill(a.opacity(0.6)).frame(width: 6, height: 34)
        }
        .shadow(color: a.opacity(0.35), radius: 22)
        .animation(.spring(duration: 0.7), value: valore)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Riserva di energia \(Formati.intero(valore)) per cento")
    }
}

/// L'energia della giornata, con il sonno e le attività dietro e lo stress sotto.
struct GraficoRiserva: View {
    let g: Giornata

    private struct Fascia: Identifiable {
        var id: String
        var da: Date
        var a: Date
        var simbolo: String
        var colore: Color
    }

    private var fasce: [Fascia] {
        var v = g.allenamenti.map { Fascia(id: $0.id, da: $0.inizio, a: $0.fine, simbolo: $0.simbolo, colore: $0.tinta) }
        if let n = g.notte { v.append(Fascia(id: "notte", da: n.inizio, a: n.fine, simbolo: "moon.zzz.fill", colore: .lilla)) }
        return v
    }

    var body: some View {
        let inizio = min(g.curvaEnergia.first?.ora ?? g.giorno, g.notte?.inizio ?? g.giorno)
        let fine = Calendar.current.date(byAdding: .day, value: 1, to: g.giorno) ?? g.giorno
        VStack(alignment: .leading, spacing: 10) {
            Text("Energia").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            energia(inizio...fine)
            if g.curvaStress.count > 1 {
                Text("Stress da fermo").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                stress(inizio...fine)
            }
        }
    }

    private func energia(_ tempo: ClosedRange<Date>) -> some View {
        let (da, a) = TintaRiserva.colori(g.energia)
        return Chart {
            ForEach(fasce) { f in
                RectangleMark(xStart: .value("Da", f.da), xEnd: .value("A", f.a), yStart: .value("Basso", 0), yEnd: .value("Alto", 100))
                    .foregroundStyle(f.colore.opacity(0.13))
                RuleMark(xStart: .value("Da", f.da), xEnd: .value("A", f.a), y: .value("Alto", 100))
                    .foregroundStyle(f.colore).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .annotation(position: .top, spacing: 3) { Image(systemName: f.simbolo).font(.caption2.weight(.semibold)).foregroundStyle(f.colore) }
            }
            ForEach(g.curvaEnergia) { p in
                AreaMark(x: .value("Ora", p.ora), y: .value("Energia", p.valore))
                    .foregroundStyle(LinearGradient(colors: [a.opacity(0.35), a.opacity(0)], startPoint: .top, endPoint: .bottom)).interpolationMethod(.monotone)
                LineMark(x: .value("Ora", p.ora), y: .value("Energia", p.valore))
                    .foregroundStyle(LinearGradient(colors: [a, da], startPoint: .leading, endPoint: .trailing))
                    .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).interpolationMethod(.monotone)
            }
            if let u = g.curvaEnergia.last { PointMark(x: .value("Ora", u.ora), y: .value("Energia", u.valore)).foregroundStyle(a).symbolSize(70) }
        }
        .chartXScale(domain: tempo)
        .chartYScale(domain: 0...108)
        .chartYAxis { AxisMarks(position: .trailing, values: [0, 25, 50, 75, 100]) }
        .chartXAxis { assi }
        .frame(height: 210)
        .accessibilityLabel("Energia durante la giornata")
    }

    private func stress(_ tempo: ClosedRange<Date>) -> some View {
        Chart(g.curvaStress) { p in
            BarMark(x: .value("Ora", p.ora), y: .value("Stress", p.valore), width: .fixed(3.5)).foregroundStyle(DettaglioStress.Fascia(p.valore).colore).cornerRadius(2)
        }
        .chartXScale(domain: tempo)
        .chartYScale(domain: 0...100)
        .chartYAxis { AxisMarks(position: .trailing, values: [0, 50, 100]) }
        .chartXAxis { assi }
        .frame(height: 90)
        .accessibilityLabel("Stress durante la giornata")
    }

    @AxisContentBuilder private var assi: some AxisContent {
        AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
            AxisGridLine()
            AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Formati.it))
        }
    }
}
