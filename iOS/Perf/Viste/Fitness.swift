import LifeModuli
import SwiftUI

/// Fitness ha cinque parti: la prima è di Perf, le altre sono proprio quelle di Life.
struct VistaFitness: View {
    enum Parte: String, CaseIterable, Identifiable {
        case carico = "Riepilogo", oggi = "Allenati", palestra = "Palestra", mobilita = "Mobilità", piano = "Piano"
        var id: String { rawValue }

        var simbolo: String {
            switch self {
            case .carico: "chart.line.uptrend.xyaxis"
            case .oggi: "play.fill"
            case .palestra: "dumbbell.fill"
            case .mobilita: "figure.flexibility"
            case .piano: "calendar"
            }
        }

        var pagina: PaginaLife.Scheda? {
            switch self {
            case .carico: nil
            case .oggi: .oggi
            case .palestra: .palestra
            case .mobilita: .mobilita
            case .piano: .piano
            }
        }
    }

    private var giro: Giro { .s }

    var body: some View {
        Group {
            if let pagina = giro.fitness.pagina {
                if Moduli.s.pronti, Rete.s.connesso {
                    // Una pagina nuova per parte: quella di prima smette di lavorare.
                    PaginaLife(pagina).id(giro.fitness)
                } else {
                    DaCollegare()
                }
            } else {
                Riepilogo()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { scelta }
        .toolbarTitleDisplayMode(.inline)
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0) }
    }

    private var scelta: some View {
        ScrollViewReader { lettore in
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(Parte.allCases) { p in
                            let attiva = p == giro.fitness
                            Button {
                                tocco()
                                giro.fitness = p
                            } label: {
                                Label(p.rawValue, systemImage: p.simbolo)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(attiva ? Color.white : .primary)
                                    .padding(.horizontal, 14)
                                    .frame(height: 38)
                                    .contentShape(Capsule())
                                    .glassEffect(attiva ? .regular.tint(.arancio).interactive() : .regular.interactive(), in: .capsule)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(attiva ? .isSelected : [])
                            .id(p)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
            .onChange(of: giro.fitness) { _, p in withAnimation { lettore.scrollTo(p, anchor: .center) } }
        }
    }
}

private struct DaCollegare: View {
    var body: some View {
        Pagina(colori: [.arancio, .corallo]) {
            Vetro {
                Intestazione(oggetto: .attivita, titolo: "I tuoi allenamenti di Life")
                if Rete.s.connesso {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Preparo allenamenti e mobilità.").font(.subheadline)
                    }
                } else {
                    Text("Palestra, corse, mobilità e piano sono gli stessi di Life: entra con il tuo account e li usi da qui.").font(.subheadline)
                    NavigationLink { Accesso() } label: { Text("Collega Life").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 34) }
                        .buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Fitness")
    }
}

private struct Riepilogo: View {
    private var m: Motore { .s }

    var body: some View {
        let s = m.storico
        Pagina(colori: [.arancio, .ambra, .corallo]) {
            Adesso()
            SettimanaAllenamenti()
            Sezione(titolo: "Carico") { SchedaCarico() }
            SchedaMuscoli()
            Cardio()
            Sezione(titolo: "Storico", nota: "\(s.allenamenti.count) in 4 mesi") {
                Vetro(spazio: 14) {
                    if s.allenamenti.isEmpty { Text("Nessun allenamento in Salute. Le corse arrivano da Garmin Connect, la palestra da qui o da Life.").font(.subheadline).foregroundStyle(.secondary) }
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
                    PulsantePieno(testo: "Vai alla seduta", simbolo: "play.fill") { withAnimation { Giro.s.fitness = .oggi } }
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

private struct Cardio: View {
    var body: some View {
        let s = Motore.s.storico
        let c = Calendar.current
        let corse = s.allenamenti.filter { $0.corsa && ($0.km ?? 0) > 0.5 }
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
