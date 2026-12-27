import Charts
import MapKit
import SwiftUI

/// Che cosa colora la strada.
enum StratoTraccia: String, CaseIterable, Identifiable {
    case fc = "Battito", passo = "Passo", cadenza = "Cadenza", quota = "Quota"
    var id: String { rawValue }

    var simbolo: String {
        switch self {
        case .fc: "heart.fill"
        case .passo: "speedometer"
        case .cadenza: "shoeprints.fill"
        case .quota: "mountain.2.fill"
        }
    }

    var colore: Color {
        switch self {
        case .fc: .corallo
        case .passo: .azzurro
        case .cadenza: .lilla
        case .quota: .verde
        }
    }

    /// Un valore per tappa. Il battito viene dalle tappe, la cadenza dai suoi campioni.
    func valori(_ p: Percorso, _ t: Traccia) -> [Double?] {
        switch self {
        case .fc: return p.tappe.map(\.fc)
        case .passo: return p.tappe.map { $0.kmh.flatMap { $0 > 1.5 ? $0 : nil } }
        case .quota: return p.tappe.map(\.quota)
        case .cadenza:
            var i = 0
            return p.tappe.map { x in
                while i + 1 < t.cadenza.count, t.cadenza[i + 1].ora <= x.ora { i += 1 }
                guard t.cadenza.indices.contains(i), abs(t.cadenza[i].ora.timeIntervalSince(x.ora)) < 120 else { return nil }
                return t.cadenza[i].valore
            }
        }
    }

    func testo(_ v: Double) -> String {
        switch self {
        case .fc: "\(Formati.numero(v)) bpm"
        case .passo: "\(VistaAllenamento.minuti(3600 / max(0.5, v))) /km"
        case .cadenza: "\(Formati.numero(v)) al min"
        case .quota: "\(Formati.numero(v)) m"
        }
    }
}

/// La strada divisa in pezzi dello stesso colore.
struct StradaColorata {
    struct Pezzo: Identifiable {
        var id: Int
        var punti: [CLLocationCoordinate2D]
        var colore: Color
    }

    var pezzi: [Pezzo] = []

    /// Il battito prende i colori delle zone; il resto sfuma dal più basso al più alto.
    init(_ p: Percorso, _ strato: StratoTraccia, _ valori: [Double?]) {
        let zone = ZoneFC.tue
        let ordinati = valori.compactMap { $0 }.sorted()
        // Un picco solo non deve schiacciare tutta la scala.
        let basso = ordinati.isEmpty ? 0 : ordinati[ordinati.count / 20], alto = ordinati.isEmpty ? 1 : ordinati[ordinati.count * 19 / 20]
        func grado(_ v: Double?) -> Int {
            guard let v else { return -1 }
            if strato == .fc { return zone.zona(v) }
            return alto > basso ? Int((min(1, max(0, (v - basso) / (alto - basso))) * 7).rounded()) : 3
        }
        func colore(_ g: Int) -> Color {
            if g < 0 { return Color.white.opacity(0.7) }
            return strato == .fc ? ColoriZona.tutti[g] : Color.azzurro.mix(with: .corallo, by: Double(g) / 7)
        }
        var gradi = p.tappe.indices.map { grado(valori.indices.contains($0) ? valori[$0] : nil) }
        // Un battito che balla fra due zone farebbe centinaia di pezzetti, e la mappa si inchioda: quelli corti restano del colore di prima.
        let corto = max(3, gradi.count / 100)
        var da = 0
        while da < gradi.count {
            var a = da
            while a < gradi.count, gradi[a] == gradi[da] { a += 1 }
            if da > 0, a - da < corto { for k in da..<a { gradi[k] = gradi[da - 1] } }
            da = a
        }
        var ultimo = Int.min
        for (i, t) in p.tappe.enumerated() {
            let g = gradi[i]
            if g != ultimo {
                // Il pezzo nuovo comincia dove finisce quello prima, senza buchi.
                let attacco = pezzi.last?.punti.last
                pezzi.append(Pezzo(id: pezzi.count, punti: [attacco, t.luogo].compactMap { $0 }, colore: colore(g)))
                ultimo = g
            } else {
                pezzi[pezzi.count - 1].punti.append(t.luogo)
            }
        }
    }

    static func regione(_ p: Percorso, margine: Double = 1.4) -> MKCoordinateRegion {
        let lat = p.tappe.map(\.lat), lon = p.tappe.map(\.lon)
        let (a, b, c, d) = (lat.min() ?? 0, lat.max() ?? 0, lon.min() ?? 0, lon.max() ?? 0)
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (a + b) / 2, longitude: (c + d) / 2),
                                  span: MKCoordinateSpan(latitudeDelta: max(0.004, (b - a) * margine), longitudeDelta: max(0.004, (d - c) * margine)))
    }
}

/// La strada disegnata, uguale in testa alla pagina e a tutto schermo.
struct DisegnoStrada: MapContent {
    let percorso: Percorso
    let strada: StradaColorata
    var cartelli = false
    var scelta: Percorso.Tappa?

    var body: some MapContent {
        MapPolyline(coordinates: percorso.tappe.map(\.luogo))
            .stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        ForEach(strada.pezzi) { x in
            MapPolyline(coordinates: x.punti).stroke(x.colore, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
        }
        if let a = percorso.tappe.first { Annotation("Partenza", coordinate: a.luogo) { estremo(.verde, "play.fill") }.annotationTitles(.hidden) }
        if let b = percorso.tappe.last { Annotation("Arrivo", coordinate: b.luogo) { estremo(.corallo, "flag.checkered") }.annotationTitles(.hidden) }
        if cartelli {
            ForEach(percorso.chilometri) { k in
                Annotation("", coordinate: k.luogo) {
                    Text("\(Int(k.metri / 1000))").font(.caption2.weight(.bold)).monospacedDigit().foregroundStyle(.black)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(.white, in: .capsule)
                }
            }
        }
        if let s = scelta {
            Annotation("", coordinate: s.luogo) {
                Circle().fill(.white).frame(width: 18, height: 18).overlay { Circle().fill(Color.corallo).padding(4) }.shadow(radius: 3)
            }
        }
    }

    private func estremo(_ colore: Color, _ simbolo: String) -> some View {
        Image(systemName: simbolo).font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            .frame(width: 22, height: 22).background(colore, in: .circle).overlay { Circle().strokeBorder(.white, lineWidth: 2) }
    }
}

/// La testa della pagina: la strada a tutta larghezza, che sfuma nel fondo.
struct TestaMappa: View {
    let a: Allenamento
    let percorso: Percorso
    @Binding var intera: Bool
    /// Si colora una volta sola: la pagina si ridisegna anche a ogni lettera scritta nella nota.
    @State private var strada: StradaColorata?

    var body: some View {
        Map(initialPosition: .region(StradaColorata.regione(percorso, margine: 1.9)), interactionModes: []) {
            if let strada { DisegnoStrada(percorso: percorso, strada: strada) }
        }
        .task(id: percorso.tappe.count) { strada = StradaColorata(percorso, .fc, percorso.tappe.map(\.fc)) }
        .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll))
        .environment(\.colorScheme, .dark)
        .frame(height: 380)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, Color("Sfondo")], startPoint: .top, endPoint: .bottom).frame(height: 130).allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { tocco(); intera = true }
        .overlay(alignment: .bottomTrailing) {
            Button("Apri la mappa", systemImage: "arrow.up.left.and.arrow.down.right") { tocco(); intera = true }
                .font(.footnote.weight(.semibold)).buttonStyle(.glass).padding(.trailing, 16).padding(.bottom, 34)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mappa del percorso")
    }
}

/// La mappa a tutto schermo: si sceglie che cosa la colora, e il dito sul grafico cammina sulla strada.
struct MappaIntera: View {
    let a: Allenamento
    let percorso: Percorso
    let traccia: Traccia
    @Environment(\.dismiss) private var chiudi
    @State private var strato = StratoTraccia.fc
    @State private var valori: [Double?] = []
    @State private var strada: StradaColorata?
    @State private var km: Double?
    @State private var satellite = false

    private var strati: [StratoTraccia] {
        StratoTraccia.allCases.filter { s in s.valori(percorso, traccia).count(where: { $0 != nil }) > 5 }
    }

    private var scelta: Percorso.Tappa? {
        guard let km else { return nil }
        return percorso.tappe.min { abs($0.metri / 1000 - km) < abs($1.metri / 1000 - km) }
    }

    var body: some View {
        Map(initialPosition: .region(StradaColorata.regione(percorso))) {
            if let strada { DisegnoStrada(percorso: percorso, strada: strada, cartelli: true, scelta: scelta) }
        }
        .mapStyle(satellite ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll) : .standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControls { MapCompass(); MapScaleView() }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom) { pannello }
        .overlay(alignment: .topLeading) {
            Button("Chiudi", systemImage: "xmark") { chiudi() }.labelStyle(.iconOnly).font(.body.weight(.semibold)).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).padding(16)
        }
        .overlay(alignment: .topTrailing) {
            Button(satellite ? "Mappa" : "Satellite", systemImage: satellite ? "map" : "globe.europe.africa") { tocco(); satellite.toggle() }
                .labelStyle(.iconOnly).font(.body.weight(.semibold)).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).padding(16)
        }
        .onAppear { if !strati.contains(strato), let primo = strati.first { strato = primo }; colora() }
        .onChange(of: strato) { _, _ in colora() }
    }

    private func colora() {
        valori = strato.valori(percorso, traccia)
        strada = StradaColorata(percorso, strato, valori)
    }

    private var pannello: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(strati) { s in
                        Button { tocco(); withAnimation(.snappy) { strato = s } } label: {
                            Label(s.rawValue, systemImage: s.simbolo).font(.footnote.weight(.semibold))
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .foregroundStyle(s == strato ? Color.white : .secondary)
                                .background(s == strato ? s.colore.opacity(0.55) : Color.primary.opacity(0.08), in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(s == strato ? .isSelected : [])
                    }
                }
            }
            HStack { ForEach(numeri, id: \.0) { Dato(nome: $0.0, valore: $0.1) } }
            grafico
        }
        .padding(16)
        .scheda(30)
        .padding(.horizontal, 10)
    }

    private var numeri: [(String, String)] {
        if let s = scelta, valori.indices.contains(s.id) {
            return [("Al chilometro", Formati.numero(s.metri / 1000, decimali: 2)), (strato.rawValue, valori[s.id].map(strato.testo) ?? "-"), ("Alle", Formati.ora(s.ora))]
        }
        let v = valori.compactMap { $0 }.sorted()
        guard let primo = v.first, let ultimo = v.last else { return [] }
        let media = v.reduce(0, +) / Double(v.count)
        switch strato {
        case .fc: return [("Medio", strato.testo(a.fc ?? media)), ("Minimo", strato.testo(primo)), ("Massimo", strato.testo(ultimo))]
        case .passo:
            // Il più veloce si prende un poco sotto il massimo: il GPS ogni tanto salta.
            return [("Medio", a.passo ?? strato.testo(media)), ("Più veloce", strato.testo(v[v.count * 97 / 100]))]
        case .cadenza: return [("Media", strato.testo(traccia.cadenzaMedia ?? media)), ("Massima", strato.testo(ultimo))]
        case .quota: return [("Salita", percorso.salita.map { "\(Formati.numero($0)) m" } ?? "-"), ("Discesa", percorso.discesa.map { "\(Formati.numero($0)) m" } ?? "-"), ("Punto più alto", strato.testo(ultimo))]
        }
    }

    private struct Segno: Identifiable {
        var id: Int
        var km: Double
        var valore: Double
    }

    private var grafico: some View {
        let punti = zip(percorso.tappe, valori).compactMap { t, v in v.map { Segno(id: t.id, km: t.metri / 1000, valore: $0) } }
        let v = punti.map(\.valore)
        let basso = v.min() ?? 0, alto = v.max() ?? 1, margine = max(1, (alto - basso) * 0.12)
        return Chart {
            ForEach(punti) { p in
                AreaMark(x: .value("Chilometro", p.km), yStart: .value("Base", basso - margine), yEnd: .value("Valore", p.valore))
                    .foregroundStyle(LinearGradient(colors: [strato.colore.opacity(0.4), strato.colore.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Chilometro", p.km), y: .value("Valore", p.valore))
                    .foregroundStyle(strato.colore).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let s = scelta { RuleMark(x: .value("Chilometro", s.metri / 1000)).foregroundStyle(Color.white.opacity(0.7)) }
        }
        .chartYScale(domain: (basso - margine)...(alto + margine))
        .chartXScale(domain: 0...max(0.1, (percorso.tappe.last?.metri ?? 1000) / 1000))
        .chartXSelection(value: $km)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { x in
                AxisGridLine()
                AxisValueLabel { if let n = x.as(Double.self) { Text(strato == .passo ? VistaAllenamento.minuti(3600 / max(0.5, n)) : Formati.numero(n)) } }
            }
        }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { x in AxisValueLabel { if let n = x.as(Double.self) { Text("\(Formati.numero(n, decimali: n == n.rounded() ? 0 : 1)) km") } } } }
        .frame(height: 110)
        .accessibilityLabel("\(strato.rawValue) lungo il percorso")
    }
}

/// Il nome del posto da cui si è partiti, per il titolo.
enum Luogo {
    static func nome(_ t: Percorso.Tappa) async -> String? {
        guard let r = MKReverseGeocodingRequest(location: CLLocation(latitude: t.lat, longitude: t.lon)), let posto = try? await r.mapItems.first else { return nil }
        return posto.addressRepresentations?.cityName ?? posto.name
    }
}
