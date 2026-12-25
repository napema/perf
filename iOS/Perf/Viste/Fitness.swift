import SwiftUI

struct VistaFitness: View {
    private var m: Motore { .s }

    var body: some View {
        let s = m.storico
        let q = Carico.quadro(s.carico)
        Pagina(colori: [.arancio, .ambra, .corallo]) {
            Adesso()
            SettimanaAllenamenti()
            Sezione(titolo: "Carico", nota: q.stato.rawValue) {
                Vetro(tinta: colore(q.stato)) {
                    HStack {
                        Dato(nome: "Forma, 6 settimane", valore: Formati.numero(q.formaOggi, decimali: 1))
                        Dato(nome: "Fatica, 7 giorni", valore: Formati.numero(q.faticaOggi, decimali: 1))
                        Dato(nome: "Rapporto", valore: q.rapporto.map { Formati.numero($0, decimali: 2) } ?? "-")
                    }
                    GraficoCarico(quadro: q)
                    Text(q.stato.spiegazione).font(.subheadline)
                }
            }
            Cardio()
            Sezione(titolo: "Storico", nota: "\(s.allenamenti.count) in 4 mesi") {
                Vetro(spazio: 14) {
                    if s.allenamenti.isEmpty { Text("Nessun allenamento in Salute. Le corse arrivano da Garmin Connect, la palestra da Life.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(s.allenamenti.prefix(6)) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) }.buttonStyle(.plain) }
                    if s.allenamenti.count > 6 {
                        NavigationLink { TuttiAllenamenti() } label: { Text("Vedi tutti").font(.subheadline.weight(.medium)) }
                    }
                }
            }
            Domanda(testo: "Che allenamento mi conviene fare domani?")
        }
        .refreshable { await m.aggiorna(subito: true) }
        .navigationTitle("Fitness")
        .toolbarTitleDisplayMode(.inlineLarge)
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0) }
    }

    private func colore(_ s: Carico.Stato) -> Color {
        switch s {
        case .taratura: .azzurro
        case .calo: .ambra
        case .mantieni, .produttivo, .picco: .verde
        case .affaticato: .arancio
        case .troppo: .corallo
        }
    }
}

/// La seduta di oggi secondo Life, letta con il recupero di oggi.
private struct Adesso: View {
    var body: some View {
        if let g = Motore.s.oggi {
            let seduta = LifeDati.s.seduta(g.giorno)
            Vetro(tinta: g.livello.colore) {
                Intestazione(oggetto: .attivita, titolo: seduta.map { $0.fatto ? "Fatta: \($0.titolo)" : $0.titolo } ?? "Oggi", coda: seduta.map { Formati.ora($0.inizio) })
                Consiglio(pagina: .fitness, giornata: g, riserva: riserva(g, seduta))
                if let seduta, !seduta.fatto {
                    PulsantePieno(testo: "Apri in Life", simbolo: "arrow.up.right") {
                        if let u = URL(string: "life://modulo/allenamenti") { UIApplication.shared.open(u) }
                    }
                }
            }
        }
    }

    private func riserva(_ g: Giornata, _ s: Impegno?) -> String {
        guard let s, !s.fatto else { return g.consiglioSforzo }
        switch g.livello {
        case .impara: return "Falla come da programma: il recupero arriva dopo la prima notte."
        case .recupera: return "Il recupero è basso: falla facile o spostala."
        case .misura: return "Falla, ma resta dentro l'obiettivo di sforzo. \(g.consiglioSforzo)"
        case .spingi: return "Giornata giusta per farla a fondo."
        }
    }
}

private struct SettimanaAllenamenti: View {
    var body: some View {
        let c = Calendar.current
        let inizio = c.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let giorni = (0..<7).compactMap { c.date(byAdding: .day, value: $0, to: inizio) }
        let fatti = Motore.s.storico.allenamenti.filter { $0.inizio >= inizio }
        Sezione(titolo: "Questa settimana") {
            Vetro {
                HStack {
                    ForEach(giorni, id: \.self) { d in
                        let del = fatti.filter { c.isDate($0.inizio, inSameDayAs: d) }
                        let piano = LifeDati.s.seduta(d)
                        VStack(spacing: 6) {
                            Text(d.formatted(.dateTime.weekday(.narrow).locale(Formati.it))).font(.caption2).foregroundStyle(.secondary)
                            ZStack {
                                Circle().fill(del.isEmpty ? Color.primary.opacity(0.06) : Color.arancio.opacity(0.25))
                                if let primo = del.first {
                                    Image(systemName: primo.simbolo).font(.footnote.weight(.semibold)).foregroundStyle(Color.arancio)
                                } else if piano != nil {
                                    Circle().strokeBorder(Color.arancio.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                                }
                            }
                            .frame(width: 34, height: 34)
                            Circle().fill(c.isDateInToday(d) ? Color.corallo : .clear).frame(width: 5, height: 5)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Formati.giorno(d)): \(del.first?.nome ?? piano.map { "in programma \($0.titolo)" } ?? "riposo")")
                    }
                }
                HStack {
                    Dato(nome: "Allenamenti", valore: "\(fatti.count)")
                    Dato(nome: "Tempo", valore: Formati.durata(fatti.reduce(0) { $0 + $1.minuti } / 60))
                    Dato(nome: "Distanza", valore: Formati.numero(fatti.reduce(0) { $0 + ($1.km ?? 0) }, decimali: 1), unita: "km")
                    Dato(nome: "Carico", valore: Formati.numero(fatti.reduce(0) { $0 + $1.carico }))
                }
            }
        }
    }
}

private struct GraficoCarico: View {
    let quadro: Carico.Quadro

    var body: some View {
        let c = Calendar.current
        let oggi = c.startOfDay(for: Date())
        let n = min(60, quadro.forma.count)
        func punti(_ v: [Double]) -> [Punto] {
            v.suffix(n).enumerated().compactMap { i, x in c.date(byAdding: .day, value: i - n + 1, to: oggi).map { Punto(ora: $0, valore: x) } }
        }
        let forma = punti(quadro.forma), fatica = punti(quadro.fatica)
        let massimo = max(5, (forma + fatica).map(\.valore).max() ?? 5) * 1.1
        return VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Lineetta(punti: forma, colore: .verde, scala: 0...massimo)
                Lineetta(punti: fatica, colore: .arancio, scala: 0...massimo)
            }
            .frame(height: 44)
            HStack(spacing: 14) {
                Label("Forma", systemImage: "circle.fill").foregroundStyle(Color.verde)
                Label("Fatica", systemImage: "circle.fill").foregroundStyle(Color.arancio)
                Spacer()
                Text("ultimi 60 giorni").foregroundStyle(.secondary)
            }
            .font(.caption2)
        }
    }
}

private struct Cardio: View {
    var body: some View {
        let s = Motore.s.storico
        let c = Calendar.current
        let corse = s.allenamenti.filter { $0.simbolo == "figure.run" && ($0.km ?? 0) > 0.5 }
        let da = c.date(byAdding: .day, value: -28, to: Date()) ?? Date()
        let mese = corse.filter { $0.inizio >= da }
        Sezione(titolo: "Cardio", nota: "ultimi 28 giorni") {
            Vetro {
                HStack {
                    Dato(nome: "Corse", valore: "\(mese.count)")
                    Dato(nome: "Distanza", valore: Formati.numero(mese.reduce(0) { $0 + ($1.km ?? 0) }, decimali: 1), unita: "km")
                    Dato(nome: "Più lunga", valore: mese.compactMap(\.km).max().map { Formati.numero($0, decimali: 1) } ?? "-", unita: "km")
                }
                HStack {
                    NavigationLink(value: Metrica.vo2) { Dato(nome: "VO2 max", valore: Metrica.vo2.testo(s.ultimo(.vo2)?.valore)) }
                    NavigationLink(value: Metrica.riposo) { Dato(nome: "Battito a riposo", valore: Metrica.riposo.testo(s.ultimo(.riposo)?.valore), unita: "bpm") }
                    NavigationLink(value: Metrica.esercizio) { Dato(nome: "Minuti, 7 giorni", valore: Formati.numero(s.serie(.esercizio).suffix(7).compactMap { $0 }.reduce(0, +))) }
                }
                .buttonStyle(.plain)
                // Più metri per battito vuol dire più veloce a parità di fatica.
                let efficienza = corse.reversed().compactMap { a -> Punto? in
                    guard let km = a.km, let fc = a.fc, a.minuti > 5 else { return nil }
                    return Punto(ora: a.inizio, valore: km * 1000 / a.minuti / fc)
                }
                if efficienza.count > 2 {
                    Divider().opacity(0.5)
                    Text("Metri per battito nelle corse").font(.subheadline.weight(.medium))
                    GraficoLinea(punti: Array(efficienza), colore: .verde, decimali: 2, unita: "m", altezza: 120)
                }
            }
        }
    }
}

private struct TuttiAllenamenti: View {
    var body: some View {
        Pagina(colori: [.arancio, .ambra]) {
            Vetro(spazio: 14) {
                ForEach(Motore.s.storico.allenamenti) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) }.buttonStyle(.plain) }
            }
        }
        .navigationTitle("Allenamenti")
        .toolbarTitleDisplayMode(.inline)
    }
}
