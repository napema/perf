import LifeModuli
import SwiftUI

enum PaginaFitness: Hashable { case palestra, corsa, mobilita, piano }

/// Una pagina sola: in cima cosa fare oggi, sotto le quattro porte, poi come sta andando.
struct VistaFitness: View {
    @State private var ricalibra = false
    private var m: Motore { .s }

    var body: some View {
        let s = m.storico
        Pagina(colori: [.arancio]) {
            if Rete.s.connesso, Moduli.s.pronti {
                SchedaRicalibra(aperto: $ricalibra)
                DaFareOggi()
                SchedaClaude(pagina: .fitness)
                Porte()
            } else {
                DaCollegare()
            }
            SettimanaAllenamenti()
            Sezione(titolo: "Carico") { SchedaCarico() }
            SchedaMuscoli()
            Cardio()
            Sezione(titolo: "Storico", nota: "\(s.allenamenti.count) in 7 mesi") {
                Vetro(spazio: 14) {
                    if s.allenamenti.isEmpty { Text("Nessun allenamento in Salute. Le corse arrivano da Garmin Connect, la palestra da qui o da Life.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(s.allenamenti.prefix(5)) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) }.buttonStyle(.plain) }
                    if s.allenamenti.count > 5 {
                        NavigationLink { TuttiAllenamenti() } label: { Text("Vedi tutti").font(.subheadline.weight(.medium)) }
                    }
                }
            }
            Domanda(testo: "Che allenamento mi conviene fare domani?")
        }
        .refreshable { await m.aggiorna(subito: true) }
        .sheet(isPresented: $ricalibra) { VistaRicalibra() }
        .navigationTitle("Fitness")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            if Moduli.s.pronti {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Nuovo", systemImage: "plus") {
                        Button("Allenamento libero", systemImage: "dumbbell") { Regia.s.allenamentoLibero() }
                        Button("Mobilità", systemImage: "figure.flexibility") { Regia.s.mobilita(Moduli.s.foto.mobilita.tipo) }
                        Divider()
                        Button("Ricalibra il piano", systemImage: "arrow.triangle.2.circlepath") { ricalibra = true }
                        Button("Corsa nel piano", systemImage: "calendar.badge.plus") { Regia.s.nuovaCorsa() }
                        Button("Risultato di un test", systemImage: "stopwatch") { Regia.s.apri(.test) }
                    }
                }
            }
        }
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0) }
        .navigationDestination(for: PaginaFitness.self) { p in
            switch p {
            case .palestra: PaginaPalestra()
            case .corsa: PaginaCorsa()
            case .mobilita: PaginaMobilita()
            case .piano: PaginaPiano()
            }
        }
    }
}

private struct DaCollegare: View {
    var body: some View {
        Vetro {
            Intestazione(oggetto: .attivita, titolo: "I tuoi allenamenti di Life")
            if Rete.s.connesso {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Preparo palestra, corsa e mobilità.").font(.subheadline)
                }
            } else {
                Text("Palestra, corse, mobilità e piano sono gli stessi di Life: entra con il tuo account e li usi da qui.").font(.subheadline)
                NavigationLink { Accesso() } label: { Text("Collega Life").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 34) }
                    .buttonStyle(.glassProminent)
            }
        }
    }
}

// MARK: Oggi

private struct DaFareOggi: View {
    var body: some View {
        let o = Moduli.s.foto.oggi
        if let b = o.bozza { SchedaRipresa(bozza: b) }
        if !o.haPiano {
            Vetro {
                Intestazione(oggetto: .energia, titolo: "Nessun piano")
                Text("Fattelo scrivere da Claude, poi incollalo qui: le sedute arrivano da sole in Oggi, Corsa e Palestra.").font(.subheadline)
                PulsantePieno(testo: "Importa il piano", simbolo: "square.and.arrow.down") { Regia.s.apri(.importa) }
                Button("Crea una settimana d'esempio") { Regia.s.esempio() }.font(.footnote.weight(.medium)).frame(maxWidth: .infinity)
            }
        } else if o.sedute.isEmpty {
            Vetro {
                Intestazione(oggetto: .sonno, titolo: "Oggi riposo")
                Text("Nel piano oggi non c'è niente. Una mobilità leggera va sempre bene.").font(.subheadline)
                if let p = o.prossima { Divider().opacity(0.5); RigaProssima(s: p); ConsiglioSeduta(id: p.id) }
            }
        } else {
            ForEach(o.sedute) { SchedaSeduta(s: $0) }
        }
        if !o.avvisi.isEmpty { SchedaAvvisi(oggi: o) }
        if !o.sedute.isEmpty, let p = o.prossima { Vetro { RigaProssima(s: p); ConsiglioSeduta(id: p.id) } }
        if o.checkin {
            Button { Regia.s.apri(.checkin) } label: {
                Vetro { Intestazione(oggetto: .cuore, titolo: "Check-in della settimana", coda: "un minuto", freccia: true) }
            }
            .buttonStyle(.plain)
        }
    }
}

struct SchedaRipresa: View {
    let bozza: PonteLife.Bozza
    var body: some View {
        Vetro {
            Intestazione(oggetto: .corpo, titolo: "Allenamento in pausa", coda: "\(bozza.fatte) di \(bozza.totali) serie")
            Text(bozza.titolo).font(.title3.weight(.bold))
            Barra(quota: Double(bozza.fatte) / Double(max(1, bozza.totali)), colore: .arancio)
            PulsantePieno(testo: "Riprendi", simbolo: "play.fill") { Regia.s.riprendi() }
        }
    }
}

private struct SchedaAvvisi: View {
    let oggi: PonteLife.Oggi
    var body: some View {
        Vetro {
            ForEach(oggi.avvisi, id: \.self) { a in
                Label { Text(a).font(.subheadline) } icon: { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.ambra) }
            }
            ForEach(oggi.proposte) { p in
                Button(p.testo) { tocco(); Regia.s.accetta(p) }.font(.subheadline.weight(.semibold)).buttonStyle(.glass)
            }
        }
    }
}

private struct RigaProssima: View {
    let s: PonteLife.Seduta
    var body: some View {
        Button { Regia.s.dettaglio(s.id) } label: {
            HStack(spacing: 12) {
                Capsule().fill(Color.esa(s.colore)).frame(width: 4, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Poi, \(quando)").font(.caption).foregroundStyle(.secondary)
                    Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var quando: String {
        guard let d = Formati.daISO(s.data) else { return "" }
        return Calendar.current.isDateInTomorrow(d) ? "domani" : Formati.giorno(d).lowercased()
    }
}

/// Una seduta con tutto quello che serve per partire. La stessa in Fitness, Palestra e Corsa.
struct SchedaSeduta: View {
    let s: PonteLife.Seduta
    /// In Palestra e in Corsa parte solo la sua metà.
    var parte: Regia.Parte = .tutta

    private var corsaVera: Allenamento? { s.haCorsa ? Motore.s.corsa(Date()) : nil }
    private var corsaFatta: Bool { s.fattaCorsa || corsaVera != nil }
    private var mista: Bool { s.haCorsa && s.haPalestra && parte == .tutta }

    private var fatta: Bool {
        if s.stato == .fatta || s.stato == .minima { return true }
        switch parte {
        case .corsa: return corsaFatta
        case .palestra: return s.fattaPalestra
        case .tutta: return (!s.haCorsa || corsaFatta) && (!s.haPalestra || s.fattaPalestra)
        }
    }

    var body: some View {
        Vetro(spazio: 14) {
            HStack(spacing: 8) {
                Circle().fill(Color.esa(s.colore)).frame(width: 9, height: 9)
                Text(s.categoria).font(.subheadline.weight(.semibold))
                if let o = s.ora { Text(o).font(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
                Spacer(minLength: 4)
                if fatta {
                    Label(s.stato == .minima ? "Minima" : "Fatta", systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color.verde)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(s.titolo).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                if let p = s.perche { Text(p).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
            }
            HStack {
                if s.km > 0, parte != .palestra { Dato(nome: s.tapis ? "Sul tapis" : "Distanza", valore: Formati.numero(s.km, decimali: 1), unita: "km") }
                if s.minuti > 0 { Dato(nome: "Durata", valore: Formati.durata(s.minuti / 60)) }
                if !s.esercizi.isEmpty, parte != .corsa { Dato(nome: "Esercizi", valore: "\(s.esercizi.count)") }
            }
            if !s.tratti.isEmpty, parte != .palestra { ProfiloSeduta(tratti: s.tratti) }
            if !s.esercizi.isEmpty, parte != .corsa {
                Text(s.esercizi.prefix(6).map { "\($0.nome) \($0.quanto)" }.joined(separator: "\n")).font(.footnote).foregroundStyle(.secondary)
            }
            if fatta { azioniFatta } else { azioni }
            if let mob = s.mobilita, parte == .tutta {
                Divider().opacity(0.5)
                Button { Regia.s.mobilita(mob.tipo) } label: {
                    HStack(spacing: 10) {
                        Icona3D(oggetto: .mente, misura: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Dopo: \(mob.titolo)").font(.subheadline.weight(.medium))
                            Text("\(mob.minuti) minuti guidati").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.arancio)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var azioniFatta: some View {
        HStack(spacing: 10) {
            if let a = corsaVera, parte != .palestra {
                NavigationLink(value: a) { Text("Com'è andata").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 30) }.buttonStyle(.glass)
            } else {
                Button { Regia.s.dettaglio(s.id) } label: { Text("Com'è andata").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 30) }.buttonStyle(.glass)
            }
        }
    }

    @ViewBuilder private var azioni: some View {
        if Letture.s.seduta(s.id) != nil {
            ConsiglioSeduta(id: s.id)
        } else if let c = consiglio { Label(c, systemImage: "heart.text.square").font(.footnote).foregroundStyle(.secondary) }
        if mista {
            HStack(spacing: 10) {
                mezza("Corsa", "figure.run", fatta: corsaFatta) { Regia.s.inizia(s.id, parte: .corsa) }
                mezza("Palestra", "dumbbell.fill", fatta: s.fattaPalestra) { Regia.s.inizia(s.id, parte: .palestra) }
            }
        } else {
            PulsantePieno(testo: "Inizia", simbolo: "play.fill") { Regia.s.inizia(s.id, parte: parte == .tutta ? (s.haCorsa ? .corsa : .palestra) : parte) }
        }
        HStack(spacing: 10) {
            if s.haMinima {
                Button { Regia.s.inizia(s.id, minima: true, parte: parte == .tutta ? (s.haCorsa && !corsaFatta ? .corsa : .palestra) : parte) } label: {
                    Text(s.minutiMinima.map { "Minima, \($0) min" } ?? "Versione minima").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).frame(height: 28)
                }
            }
            Button { Regia.s.dettaglio(s.id) } label: { Text("Dettagli").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).frame(height: 28) }
        }
        .buttonStyle(.glass)
    }

    @ViewBuilder private func mezza(_ nome: String, _ simbolo: String, fatta: Bool, _ azione: @escaping () -> Void) -> some View {
        if fatta {
            Label(nome, systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.verde).frame(maxWidth: .infinity)
        } else {
            PulsantePieno(testo: nome, simbolo: simbolo, azione: azione)
        }
    }

    /// Il recupero di oggi applicato a questa seduta.
    private var consiglio: String? {
        guard let g = Motore.s.oggi, g.recupero != nil else { return nil }
        switch g.livello {
        case .impara: return nil
        case .recupera: return s.haMinima ? "Recupero \(g.recupero ?? 0): oggi basta la versione minima." : "Recupero \(g.recupero ?? 0): falla facile o spostala."
        case .misura: return "Recupero \(g.recupero ?? 0): falla, senza forzare."
        case .spingi: return "Recupero \(g.recupero ?? 0): giornata giusta per farla a fondo."
        }
    }
}

/// I tratti della corsa: più alto è più forte, più largo è più lungo.
struct ProfiloSeduta: View {
    let tratti: [PonteLife.Tratto]

    var body: some View {
        let totale = max(1, tratti.reduce(0) { $0 + $1.secondi })
        Canvas { contesto, spazio in
            var x = 0.0
            for t in tratti {
                let largo = t.secondi / totale * spazio.width, alto = max(6, min(1, t.livello / 5) * spazio.height)
                let r = CGRect(x: x, y: spazio.height - alto, width: max(1.5, largo - 1.5), height: alto)
                contesto.fill(Path(roundedRect: r, cornerRadius: min(4, r.width / 2)), with: .color(.esa(t.colore)))
                x += largo
            }
        }
        .frame(height: 44)
        .accessibilityLabel("Profilo della corsa, \(tratti.count) tratti")
    }
}

// MARK: Le quattro porte

private struct Porte: View {
    var body: some View {
        let f = Moduli.s.foto
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            porta(.palestra, .corpo, "Palestra", palestra(f))
            porta(.corsa, .attivita, "Corsa", corsa)
            porta(.mobilita, .mente, "Mobilità", f.mobilita.fattaOggi ? "Fatta oggi" : "\(f.mobilita.minuti) min, \(f.mobilita.nome.lowercased())")
            porta(.piano, .energia, "Piano", piano)
        }
    }

    private func porta(_ p: PaginaFitness, _ o: Oggetto, _ nome: String, _ sotto: String) -> some View {
        NavigationLink(value: p) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Icona3D(oggetto: o, misura: 40)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(nome).font(.headline)
                    Text(sotto).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(14)
            .scheda(24, viva: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func palestra(_ f: PonteLife.Foto) -> String {
        if let s = f.oggi.sedute.first(where: { $0.haPalestra && !$0.fattaPalestra && $0.stato == .daFare }) { return "Oggi, \(s.esercizi.count) esercizi" }
        guard let ultima = f.palestra.fatte.first, let d = Formati.daISO(ultima.data) else { return "\(f.palestra.routine.count) routine" }
        let giorni = Calendar.current.dateComponents([.day], from: d, to: Calendar.current.startOfDay(for: Date())).day ?? 0
        return giorni <= 0 ? "Fatta oggi" : giorni == 1 ? "Ultima ieri" : "Ultima \(giorni) giorni fa"
    }

    private var corsa: String {
        let inizio = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let km = Motore.s.storico.allenamenti.filter { $0.corsa && $0.inizio >= inizio }.reduce(0) { $0 + ($1.km ?? 0) }
        let previsti = Moduli.s.settimana?.kmPrevisti ?? 0
        return previsti > 0 ? "\(Formati.numero(km, decimali: 1)) di \(Formati.numero(previsti, decimali: 1)) km" : "\(Formati.numero(km, decimali: 1)) km questa settimana"
    }

    private var piano: String {
        guard let s = Moduli.s.settimana, s.previste > 0 else { return "Settimana libera" }
        return "\(s.fatte) di \(s.previste) sedute"
    }
}

// MARK: La settimana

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

struct Cardio: View {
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
                    NavigationLink(value: Metrica.vo2) { Dato(nome: s.vo2Stimato == true ? "VO2 max, stima" : "VO2 max", valore: Metrica.vo2.testo(s.ultimo(.vo2)?.valore)) }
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

struct TuttiAllenamenti: View {
    var body: some View {
        Pagina(colori: [.arancio]) {
            Vetro(spazio: 14) {
                ForEach(Motore.s.storico.allenamenti) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) }.buttonStyle(.plain) }
            }
        }
        .navigationTitle("Allenamenti")
        .toolbarTitleDisplayMode(.inline)
    }
}
