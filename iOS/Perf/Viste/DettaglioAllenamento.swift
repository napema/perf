import Charts
import SwiftUI
import UniformTypeIdentifiers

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
    @State private var luogo: String?
    @State private var intera = false
    @State private var scegliFile = false
    @FocusState private var scrive: Bool

    /// Un chilometro da mostrare, da Salute o dai giri di Life.
    struct PonteGiro: Identifiable {
        var id: Int
        var km: Double
        var secondi: Double
        var fc: Double?
        var passo: Double { secondi / max(0.001, km) }
    }

    private var quadro: Carico.Quadro { Carico.quadro(Motore.s.storico.carico) }
    /// Il giorno dell'allenamento nelle serie del carico.
    private func indice(_ q: Carico.Quadro) -> Int? {
        let s = Motore.s.storico
        guard let i = s.indice(a.inizio) else { return nil }
        // Il carico parte prima dei novanta giorni dello storico: si conta dalla fine.
        let j = q.fatica.count - s.giorni.count + i
        return q.fatica.indices.contains(j) ? j : nil
    }

    private var forma: Double {
        let q = quadro
        return indice(q).map { q.forma[$0] } ?? q.formaOggi
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let p = t?.percorso { TestaMappa(a: a, percorso: p, intera: $intera).padding(.horizontal, -16).padding(.bottom, -40) }
                titolo
                testa
                AnalisiAllenamento(a: a)
                riflessione
                if t != nil, t?.percorso == nil, a.km != nil, !a.simbolo.contains("treadmill") { senzaMappa }
                cuore
                dislivello
                if giri.count > 1 { intertempi }
                grafici
                esercizi
                if !Traccia.muscoli(a).isEmpty { muscoli }
                Domanda(testo: "Com'è andata la mia ultima seduta di \(a.nome.lowercased()) rispetto alle altre?")
            }
            .padding(.horizontal, 16)
            .padding(.top, t?.percorso == nil ? 6 : 0)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .ignoresSafeArea(edges: t?.percorso == nil ? [] : .top)
        .background { SfondoVivo(colori: [.arancio, .corallo]) }
        .navigationTitle(t?.percorso == nil ? a.nome : "")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } } }
        .fullScreenCover(isPresented: $intera) { if let t, let p = t.percorso { MappaIntera(a: a, percorso: p, traccia: t) } }
        .fileImporter(isPresented: $scegliFile, allowedContentTypes: [.xml, .init(importedAs: "com.topografix.gpx"), .init(importedAs: "com.garmin.tcx")]) { esito in
            guard case .success(let file) = esito else { return }
            do {
                _ = try Percorso.importa(file)
                Task { await leggi() }
            } catch { Giro.s.erroreTraccia = error.localizedDescription }
        }
        .onDisappear { Diario.s.scriviNota(nota, a.id) }
        .onChange(of: scrive) { _, ora in if !ora { Diario.s.scriviNota(nota, a.id) } }
        .task {
            nota = Diario.s.nota(a.id)
            await leggi()
        }
    }

    private func leggi() async {
        let letta = await Traccia.leggi(a)
        giri = letta.chilometri.map { PonteGiro(id: $0.id, km: $0.km, secondi: $0.secondi, fc: $0.fc) }
        if giri.isEmpty { giri = Moduli.s.giri(a).map { PonteGiro(id: $0.id, km: $0.km, secondi: $0.secondi, fc: $0.fc) } }
        withAnimation { t = letta }
        if let primo = letta.percorso?.tappe.first, let nome = await Luogo.nome(primo) { withAnimation { luogo = nome } }
    }

    static func minuti(_ secondi: Double) -> String {
        guard secondi.isFinite else { return "-" }
        let s = Int(secondi.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: I pezzi

    private var titolo: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: a.simbolo).font(.title2.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(a.tinta.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(luogo.map { "\(a.nome) a \($0)" } ?? a.nome).font(.title2.weight(.bold)).lineLimit(2)
                Text("\(Formati.giorno(a.inizio)), \(Formati.ora(a.inizio)) a \(Formati.ora(a.fine))").font(.subheadline).foregroundStyle(.secondary)
                Text("Da \(a.fonte)").font(.caption).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private struct Numero: Identifiable {
        var id: String
        var valore: String
        var unita = ""
    }

    private var numeri: [Numero] {
        var v = [Numero(id: "Durata", valore: Self.minuti(a.minuti * 60))]
        let totale = a.fine.timeIntervalSince(a.inizio)
        if totale - a.minuti * 60 > 30 { v.append(Numero(id: "Con le pause", valore: Self.minuti(totale))) }
        if let km = a.km { v.append(Numero(id: "Distanza", valore: Formati.numero(km, decimali: 2), unita: "km")) }
        if let p = a.passo { v.append(Numero(id: "Passo medio", valore: p.replacingOccurrences(of: " /km", with: ""), unita: "/km")) }
        if let s = t?.percorso?.salita, s >= 5 { v.append(Numero(id: "Dislivello", valore: "+\(Formati.numero(s))", unita: "m")) }
        if let f = a.fc { v.append(Numero(id: "Battito medio", valore: Formati.numero(f), unita: "bpm")) }
        if let c = t?.cadenzaMedia { v.append(Numero(id: "Cadenza", valore: Formati.numero(c), unita: "al min")) }
        if let w = t?.potenzaMedia { v.append(Numero(id: "Potenza", valore: Formati.numero(w), unita: "W")) }
        if let k = a.kcal { v.append(Numero(id: "Energia", valore: Formati.numero(k), unita: "kcal")) }
        return v
    }

    private var testa: some View {
        let sforzo = Carico.sforzo(a.carico, forma: forma)
        return Vetro(spazio: 18) {
            HStack(spacing: 18) {
                Anello(valore: Double(sforzo) / 100, colore: .arancio, misura: 104, spessore: 11) {
                    Text("\(sforzo)%").font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sforzo dell'attività").font(.caption).foregroundStyle(.secondary)
                    Text(Punteggio.sforzo.giudizio(sforzo)).font(.title3.weight(.semibold))
                    Text("Quanto è pesata rispetto alla tua forma di quei giorni.").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                ForEach(numeri) { Dato(nome: $0.id, valore: $0.valore, unita: $0.unita) }
            }
        }
    }

    private var riflessione: some View {
        Vetro(spazio: 8) {
            Label("Come ti sei sentito?", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
            TextField("Scrivi due parole: le legge anche Claude", text: $nota, axis: .vertical).lineLimit(1...5).font(.subheadline).focused($scrive)
        }
    }

    private var senzaMappa: some View {
        Vetro {
            Label("Manca la mappa", systemImage: "map").font(.subheadline.weight(.semibold))
            Text("Garmin Connect manda a Salute i numeri ma non la strada. Dal sito di Garmin Connect apri l'attività, esporta il GPX e condividilo con Perf: si attacca da solo a questo allenamento.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Scegli il file", systemImage: "square.and.arrow.down") { scegliFile = true }.font(.footnote.weight(.semibold)).buttonStyle(.glass)
        }
    }

    @ViewBuilder private var cuore: some View {
        if let t, t.battito.count > 2 {
            Sezione(titolo: "Cuore") {
                caricoCuore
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
                }
                FocusCardio(zone: t.zone)
                if let r = t.recupero { recuperoFC(r) }
            }
        } else if t == nil {
            Vetro { HStack(spacing: 12) { ProgressView(); Text("Leggo battito e percorso").font(.subheadline) } }
        } else {
            Vetro { Text("Per questa seduta in Salute non c'è il battito.").font(.subheadline).foregroundStyle(.secondary) }
        }
    }

    /// Quanto ha spostato la fatica dei sette giorni.
    @ViewBuilder private var caricoCuore: some View {
        let q = quadro
        if let i = indice(q), i > 0 {
            let punti = q.fatica[max(0, i - 13)...i].enumerated().map { n, v in Punto(ora: a.inizio.addingTimeInterval(Double(n - min(13, i)) * 86_400), valore: v) }
            NavigationLink { PaginaCarico() } label: {
                Vetro {
                    Intestazione(oggetto: .cuore, titolo: "Carico cardio", freccia: true)
                    HStack(alignment: .bottom, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("+\(Formati.numero(a.carico))").font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                            Text("Media di 7 giorni da \(Formati.numero(q.fatica[i - 1])) a \(Formati.numero(q.fatica[i]))").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(width: 128, alignment: .leading)
                        LineaFascia(punti: punti, colore: .arancio, fascia: nil)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private struct Quota: Identifiable {
        var id: Int
        var km: Double
        var metri: Double
    }

    @ViewBuilder private var dislivello: some View {
        if let p = t?.percorso, let q = p.quote, q.massima - q.minima > 8 {
            let punti = p.tappe.compactMap { x in x.quota.map { Quota(id: x.id, km: x.metri / 1000, metri: $0) } }
            let margine = max(4, (q.massima - q.minima) * 0.12)
            Sezione(titolo: "Dislivello") {
                Vetro {
                    HStack {
                        Dato(nome: "Salita", valore: p.salita.map { "+\(Formati.numero($0))" } ?? "-", unita: "m")
                        Dato(nome: "Discesa", valore: p.discesa.map { Formati.numero($0) } ?? "-", unita: "m")
                        Dato(nome: "Più in alto", valore: Formati.numero(q.massima), unita: "m")
                    }
                    Chart(punti) { x in
                        AreaMark(x: .value("Chilometro", x.km), yStart: .value("Base", q.minima - margine), yEnd: .value("Quota", x.metri))
                            .foregroundStyle(LinearGradient(colors: [Color.verde.opacity(0.45), Color.verde.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Chilometro", x.km), y: .value("Quota", x.metri)).foregroundStyle(Color.verde).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                    .chartYScale(domain: (q.minima - margine)...(q.massima + margine))
                    .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { v in AxisGridLine(); AxisValueLabel { if let n = v.as(Double.self) { Text("\(Formati.numero(n, decimali: n == n.rounded() ? 0 : 1)) km") } } } }
                    .frame(height: 150)
                    .accessibilityLabel("Quota lungo il percorso")
                }
            }
        }
    }

    /// Le serie registrate in Life quel giorno, se è una seduta di forza.
    @ViewBuilder private var esercizi: some View {
        if a.nome == "Forza", let s = Moduli.s.foto.palestra.fatte.first(where: { $0.data == Formati.iso(a.inizio) }) {
            Sezione(titolo: s.titolo, nota: s.chili > 0 ? "\(Formati.numero(s.chili)) kg" : nil) {
                Vetro(spazio: 14) {
                    ForEach(s.righe, id: \.self) { r in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(r.nome).font(.subheadline.weight(.medium))
                                if r.record { Image(systemName: "trophy.fill").font(.caption).foregroundStyle(Color.ambra).accessibilityLabel("Record") }
                            }
                            Text(r.serie.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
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
        Sezione(titolo: "Muscoli", nota: "stima") {
            Vetro(spazio: 12) {
                ForEach(Traccia.muscoli(a), id: \.0) { nome, quota in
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

/// Che tipo di lavoro è stato: facile, sostenuto o al limite.
struct FocusCardio: View {
    let zone: [Double]
    static let nomi = ["Aerobico facile", "Aerobico intenso", "Anaerobico"]
    static let colori: [Color] = [.azzurro, .arancio, Color(esadecimale: 0xB36BFF)]

    static func quote(_ z: [Double]) -> [Double]? {
        guard z.count == 6 else { return nil }
        let v = [z[1] + z[2], z[3] + z[4], z[5]], totale = v.reduce(0, +)
        return totale > 60 ? v.map { $0 / totale } : nil
    }

    var body: some View {
        if let q = Self.quote(zone) {
            let i = q.indices.max { q[$0] < q[$1] } ?? 0
            Vetro {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tipo di lavoro").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(Self.nomi[i]).font(.subheadline.weight(.semibold)).foregroundStyle(Self.colori[i])
                }
                GeometryReader { g in
                    HStack(spacing: 3) {
                        ForEach(q.indices, id: \.self) { n in Capsule().fill(Self.colori[n]).frame(width: max(4, (g.size.width - 6) * q[n])) }
                    }
                }
                .frame(height: 9)
                HStack {
                    ForEach(q.indices, id: \.self) { n in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(Formati.numero(q[n] * 100))%").font(.subheadline.weight(.semibold)).monospacedDigit()
                            Text(Self.nomi[n]).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .accessibilityElement(children: .combine)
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
