import Charts
import SwiftUI

/// I colori delle zone: dalla 0 alla 5.
enum ColoriZona {
    static let tutti: [Color] = [
        Color(esadecimale: 0x8FD3F4), .azzurro, .verde, .arancio, Color(esadecimale: 0xFF5A52), Color(esadecimale: 0xB36BFF),
    ]
}

/// Zona, barra, percentuale, tempo e battiti: dalla più dura alla più facile.
struct ZoneBattito: View {
    let zone: [Double]
    /// In un allenamento conta anche il tempo sotto la zona 1; in una giornata riempirebbe tutto.
    var conZero = false
    private static let nomi = ["Sotto", "Zona 1", "Zona 2", "Zona 3", "Zona 4", "Zona 5"]

    var body: some View {
        let limiti = ZoneFC.tue
        let mostrate = Array(zone.indices.dropFirst(conZero ? 0 : 1).reversed())
        let totale = max(1, mostrate.reduce(0) { $0 + zone[$1] })
        ForEach(mostrate, id: \.self) { i in
            RigaQuota(nome: Self.nomi[i], sotto: "\(limiti.testo(i)) bpm", quota: zone[i] / totale,
                      coda: Formati.durata(zone[i] / 3600), colore: ColoriZona.tutti[i])
        }
    }
}

struct VistaAllenamento: View {
    let a: Allenamento
    @State private var t: Traccia?
    @State private var giri: [PonteGiro] = []
    @State private var nota = ""
    @FocusState private var scrive: Bool

    /// Un chilometro da mostrare, da Salute o dai giri di Life.
    struct PonteGiro: Identifiable {
        var id: Int
        var km: Double
        var secondi: Double
        var fc: Double?
        var passo: Double { secondi / max(0.001, km) }
    }

    private var forma: Double {
        let s = Motore.s.storico
        let q = Carico.quadro(s.carico)
        guard let i = s.indice(a.inizio), q.forma.indices.contains(i) else { return q.formaOggi }
        return q.forma[i]
    }

    var body: some View {
        Pagina(colori: [.arancio, .corallo]) {
            testa
            AnalisiAllenamento(a: a)
            riflessione
            numeri
            cuore
            if a.corsa { muscoli }
            if giri.count > 1 { intertempi }
            grafici
            Domanda(testo: "Com'è andata la mia ultima seduta di \(a.nome.lowercased()) rispetto alle altre?")
        }
        .navigationTitle(a.nome)
        .navigationSubtitle("\(Formati.giorno(a.inizio)), \(Formati.ora(a.inizio)) a \(Formati.ora(a.fine))")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } } }
        .onDisappear { Diario.s.scriviNota(nota, a.id) }
        .onChange(of: scrive) { _, ora in if !ora { Diario.s.scriviNota(nota, a.id) } }
        .task {
            nota = Diario.s.nota(a.id)
            let letta = await Traccia.leggi(a)
            giri = letta.chilometri.map { PonteGiro(id: $0.id, km: $0.km, secondi: $0.secondi, fc: $0.fc) }
            if giri.isEmpty { giri = Moduli.s.giri(a).map { PonteGiro(id: $0.id, km: $0.km, secondi: $0.secondi, fc: $0.fc) } }
            withAnimation { t = letta }
        }
    }

    static func minuti(_ secondi: Double) -> String {
        let s = Int(secondi.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: I pezzi

    private var testa: some View {
        let sforzo = Carico.sforzo(a.carico, forma: forma)
        return Vetro {
            HStack(spacing: 18) {
                Anello(valore: Double(sforzo) / 100, colore: .arancio, misura: 112, spessore: 12) {
                    VStack(spacing: 0) {
                        Image(systemName: a.simbolo).font(.title3.weight(.semibold)).foregroundStyle(Color.arancio)
                        Text("\(sforzo)%").font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sforzo dell'attività").font(.caption).foregroundStyle(.secondary)
                    Text(Punteggio.sforzo.giudizio(sforzo)).font(.title3.weight(.semibold))
                    Text("Carico +\(Formati.numero(a.carico))").font(.subheadline).monospacedDigit()
                    Text("Da \(a.fonte)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var riflessione: some View {
        Vetro(spazio: 8) {
            Label("Come ti sei sentito?", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
            TextField("Scrivi due parole: le legge anche Claude", text: $nota, axis: .vertical).lineLimit(1...5).font(.subheadline).focused($scrive)
        }
    }

    private struct Numero: Identifiable {
        var id: String
        var valore: String
        var unita = ""
    }

    private var numeri: some View {
        var v = [Numero(id: "Durata", valore: Self.minuti(a.minuti * 60))]
        let totale = a.fine.timeIntervalSince(a.inizio)
        if totale - a.minuti * 60 > 30 { v.append(Numero(id: "Durata con pause", valore: Self.minuti(totale))) }
        if let km = a.km { v.append(Numero(id: "Distanza", valore: Formati.numero(km, decimali: 2), unita: "km")) }
        if let p = a.passo { v.append(Numero(id: "Passo medio", valore: p.replacingOccurrences(of: " /km", with: ""), unita: "/km")) }
        if let c = t?.cadenzaMedia { v.append(Numero(id: "Cadenza", valore: Formati.numero(c), unita: "passi/min")) }
        if let f = a.fc { v.append(Numero(id: "Battito medio", valore: Formati.numero(f), unita: "bpm")) }
        if let w = t?.potenzaMedia { v.append(Numero(id: "Potenza", valore: Formati.numero(w), unita: "W")) }
        if let k = a.kcal { v.append(Numero(id: "Energia", valore: Formati.numero(k), unita: "kcal")) }
        return Vetro {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                ForEach(v) { Dato(nome: $0.id, valore: $0.valore, unita: $0.unita) }
            }
        }
    }

    @ViewBuilder private var cuore: some View {
        if let t, t.battito.count > 2 {
            Sezione(titolo: "Cuore") {
                Vetro {
                    HStack {
                        Dato(nome: "Medio", valore: a.fc.map { Formati.numero($0) } ?? "-", unita: "bpm")
                        Dato(nome: "Minimo", valore: t.minimo.map { Formati.numero($0) } ?? "-", unita: "bpm")
                        Dato(nome: "Massimo", valore: a.fcMax.map { Formati.numero($0) } ?? "-", unita: "bpm")
                    }
                    GraficoZone(punti: t.battito)
                }
                Vetro(spazio: 14) {
                    Text("Zone di battito").font(.subheadline.weight(.semibold))
                    ZoneBattito(zone: t.zone, conZero: true)
                    let duro = t.zone.suffix(2).reduce(0, +), totale = max(1, t.zone.reduce(0, +))
                    Text(duro / totale > 0.2 ? "Seduta intensa: \(Formati.numero(duro / totale * 100))% del tempo in zona 4 e 5." : "Seduta aerobica: quasi tutto il tempo sotto la zona 4.").font(.footnote).foregroundStyle(.secondary)
                }
                if let r = t.recupero { recuperoFC(r) }
            }
        } else if t == nil {
            Vetro { HStack(spacing: 12) { ProgressView(); Text("Leggo il battito").font(.subheadline) } }
        } else {
            Vetro { Text("Per questa seduta in Salute non c'è il battito.").font(.subheadline).foregroundStyle(.secondary) }
        }
    }

    private func recuperoFC(_ r: Traccia.RecuperoFC) -> some View {
        let colori: [Color] = [.corallo, .arancio, .ambra, .verde, .azzurro]
        return Vetro {
            HStack(alignment: .firstTextBaseline) {
                Text("Recupero in un minuto").font(.subheadline.weight(.semibold))
                Spacer()
                Text("-\(Formati.numero(r.calo)) bpm").font(.title3.weight(.bold)).fontDesign(.rounded).monospacedDigit()
            }
            HStack(spacing: 5) {
                ForEach(0..<5, id: \.self) { i in Capsule().fill(colori[i].opacity(i == r.grado ? 1 : 0.22)).frame(height: 8) }
            }
            Text("\(Traccia.RecuperoFC.gradi[r.grado]). Da \(Formati.numero(r.da)) a \(Formati.numero(r.a)) bpm appena finito.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var muscoli: some View {
        Sezione(titolo: "Muscoli", nota: "stima per la corsa") {
            Vetro(spazio: 12) {
                ForEach(Traccia.muscoliCorsa, id: \.0) { nome, quota in
                    HStack(spacing: 10) {
                        Text(nome).font(.subheadline).frame(width: 128, alignment: .leading)
                        Barra(quota: quota / 30, colore: .arancio, altezza: 7)
                        Text("\(Formati.numero(quota))%").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var intertempi: some View {
        // I pezzi corti alla fine non fanno da riferimento.
        let interi = giri.filter { $0.km > 0.3 }
        let lento = interi.map(\.passo).max() ?? 1, veloce = interi.map(\.passo).min() ?? 1
        return Sezione(titolo: "Intertempi") {
            Vetro(spazio: 10) {
                ForEach(giri) { g in
                    HStack(spacing: 10) {
                        Text(g.km > 0.97 && g.km < 1.03 ? "\(g.id)" : Formati.numero(g.km, decimali: 2)).font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
                        // Più lunga vuol dire più veloce.
                        Barra(quota: lento > veloce ? 0.35 + 0.65 * (lento - g.passo) / (lento - veloce) : 1, colore: abs(g.passo - veloce) < 0.5 ? .verde : .arancio, altezza: 8)
                        Text("\(Self.minuti(g.passo)) /km").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 84, alignment: .trailing)
                        Text(g.fc.map { "\(Formati.numero($0))" } ?? "-").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Chilometro, passo e battito medio").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var grafici: some View {
        if let t {
            if t.velocita.count > 3 {
                Sezione(titolo: "Passo", nota: a.passo.map { "medio \($0)" }) {
                    Vetro { GraficoLinea(punti: t.velocita, colore: .azzurro, aOre: true, altezza: 150, formato: { $0 > 1 ? "\(Self.minuti(3600 / $0)) /km" : "-" }) }
                }
            }
            if t.cadenza.count > 3 {
                Sezione(titolo: "Cadenza", nota: t.cadenzaMedia.map { "media \(Formati.numero($0))" }) {
                    Vetro { GraficoLinea(punti: t.cadenza, colore: .lilla, unita: "passi al minuto", aOre: true, altezza: 150) }
                }
            }
            if t.potenza.count > 3 {
                Sezione(titolo: "Potenza", nota: t.potenzaMedia.map { "media \(Formati.numero($0)) W" }) {
                    Vetro { GraficoLinea(punti: t.potenza, colore: .ambra, unita: "W", aOre: true, altezza: 150) }
                }
            }
        }
    }
}

/// Il battito colorato secondo la zona, con le soglie tratteggiate.
struct GraficoZone: View {
    let punti: [Punto]

    var body: some View {
        let limiti = ZoneFC.tue.inizio
        let basso = (punti.map(\.valore).min() ?? 60) - 6, alto = (punti.map(\.valore).max() ?? 180) + 6
        // Uno stacco netto a ogni soglia: due fermate nello stesso punto.
        let bordi = [basso] + limiti.filter { $0 > basso && $0 < alto } + [alto]
        let fermate = zip(bordi, bordi.dropFirst()).flatMap { da, a -> [Gradient.Stop] in
            let colore = ColoriZona.tutti[ZoneFC.tue.zona((da + a) / 2)]
            return [Gradient.Stop(color: colore, location: (da - basso) / (alto - basso)), Gradient.Stop(color: colore, location: (a - basso) / (alto - basso))]
        }
        Chart {
            ForEach(Array(limiti.enumerated()), id: \.offset) { i, v in
                if v > basso && v < alto {
                    RuleMark(y: .value("Soglia", v))
                        .foregroundStyle(ColoriZona.tutti[i + 1].opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            ForEach(punti) { p in
                LineMark(x: .value("Ora", p.ora), y: .value("Battito", p.valore))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .foregroundStyle(LinearGradient(gradient: Gradient(stops: fermate), startPoint: .bottom, endPoint: .top))
            .alignsMarkStylesWithPlotArea()
        }
        .chartYScale(domain: basso...alto)
        .chartYAxis {
            AxisMarks(position: .trailing, values: limiti.filter { $0 > basso && $0 < alto }) { v in
                AxisValueLabel {
                    if let n = v.as(Double.self) {
                        Text(Formati.numero(n)).foregroundStyle(ColoriZona.tutti[ZoneFC.tue.zona(n)])
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Formati.it))
            }
        }
        .frame(height: 180)
        .accessibilityLabel("Battito durante l'allenamento")
    }
}
