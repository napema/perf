import LifeModuli
import SwiftUI

/// Quattro blocchi, dal più urgente: che cosa fare oggi, dove allenarti, quanto carico hai, com'è andata.
/// Tutto il resto sta dentro le sue pagine.
struct VistaFitness: View {
    @Bindable private var giro = Giro.s
    @State private var giorno = Calendar.current.startOfDay(for: Date())
    private var m: Motore { .s }

    var body: some View {
        Pagina(colori: [.arancio]) {
            StrisciaGiorni(giorno: $giorno)
            if Calendar.current.isDateInToday(giorno) {
                if Rete.s.connesso, Moduli.s.pronti {
                    SchedaRicalibra(aperto: $giro.ricalibra)
                    OggiFitness()
                    Porte()
                } else {
                    DaCollegare()
                }
                QuadrantiCarico()
                andamento
            } else {
                GiornoFitness(giorno: giorno)
            }
        }
        .refreshable { await m.aggiorna(subito: true) }
        // Passata la mezzanotte si torna su oggi.
        .onChange(of: m.oggi?.giorno) { _, d in if let d, giorno < d, Calendar.current.isDateInYesterday(giorno) { giorno = d } }
        .sheet(isPresented: $giro.ricalibra) { VistaRicalibra() }
        .sheet(isPresented: $giro.nuovaSeduta) { FammiSeduta() }
        .navigationTitle("Fitness")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            if !Calendar.current.isDateInToday(giorno) {
                ToolbarItem(placement: .topBarTrailing) { Button("Oggi") { tocco(); withAnimation(.snappy) { giorno = Calendar.current.startOfDay(for: Date()) } } }
            }
            if Moduli.s.pronti {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Nuovo", systemImage: "plus") {
                        Button("Fammi una seduta", systemImage: "sparkles") { giro.nuovaSeduta = true }
                        Divider()
                        Button("Allenamento libero", systemImage: "dumbbell") { Regia.s.allenamentoLibero() }
                        Button("Mobilità", systemImage: "figure.flexibility") { Regia.s.mobilita(Moduli.s.foto.mobilita.tipo) }
                        Button("Corsa nel piano", systemImage: "calendar.badge.plus") { Regia.s.nuovaCorsa() }
                        Divider()
                        Button("Ricalibra il piano", systemImage: "arrow.triangle.2.circlepath") { giro.ricalibra = true }
                    }
                }
            }
        }
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0).id($0.id) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0).id($0) }
        .navigationDestination(for: PaginaFitness.self) { p in
            switch p {
            case .palestra: PaginaPalestra()
            case .corsa: PaginaCorsa()
            case .mobilita: PaginaMobilita()
            case .piano: PaginaPiano()
            case .carico: PaginaCarico()
            case .settimana: PaginaSettimana()
            }
        }
    }

    private var andamento: some View {
        let s = m.storico, muscoli = Moduli.s.muscoli
        return Sezione(titolo: "Andamento") {
            Elenco(rientro: 62) {
                NavigationLink { PaginaCardio() } label: { RigaPorta(oggetto: .cuore, titolo: "Cardio e zone", coda: s.ultimo(.vo2).map { "VO2 \(Metrica.vo2.testo($0.valore))" }) }
                if !muscoli.isEmpty {
                    NavigationLink { PaginaCarico(muscoli: true) } label: { RigaPorta(oggetto: .corpo, titolo: "Muscoli", coda: "\(muscoli.count(where: { $0.pronto >= 80 })) su \(muscoli.count) pronti") }
                }
                NavigationLink { TuttiAllenamenti() } label: { RigaPorta(oggetto: .attivita, titolo: "Attività fatte", coda: "\(s.allenamenti.count)") }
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
                NavigationLink { Accesso() } label: { Text("Collega Life").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 34) }
                    .buttonStyle(.glassProminent)
            }
        }
    }
}

// MARK: Oggi

extension PonteLife.Seduta {
    /// Una corsa arrivata da Salute conta anche se Life non l'ha ancora vista.
    @MainActor
    func finita(_ parte: Regia.Parte = .tutta) -> Bool {
        if stato == .fatta || stato == .minima { return true }
        let corsa = fattaCorsa || haCorsa && Formati.daISO(data).flatMap { Motore.s.corsa($0) } != nil
        return switch parte {
        case .corsa: corsa
        case .palestra: fattaPalestra
        case .tutta: (haCorsa || haPalestra) && (!haCorsa || corsa) && (!haPalestra || fattaPalestra)
        }
    }

    var simbolo: String { haCorsa ? "figure.run" : haPalestra ? "dumbbell.fill" : "figure.flexibility" }

    /// Quanto, in una riga: "8,0 km, 50 min".
    var quanto: String {
        [km > 0 ? "\(Formati.numero(km, decimali: 1)) km" : nil, minuti > 0 ? Formati.durata(minuti / 60) : nil, esercizi.isEmpty ? nil : "\(esercizi.count) esercizi"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// Una scheda grande con quello che c'è da fare. Il già fatto e il prossimo stanno sotto, in righe.
private struct OggiFitness: View {
    var body: some View {
        let o = Moduli.s.foto.oggi
        let fatti = Array(Motore.s.storico.allenamenti.filter { Calendar.current.isDateInToday($0.inizio) }.reversed())
        let aperte = o.sedute.filter { !$0.finita() }, chiuse = o.sedute.filter { $0.finita() }
        Sezione(titolo: "Oggi", nota: fatti.isEmpty ? nil : "\(Formati.durata(fatti.reduce(0) { $0 + $1.minuti } / 60)) fatti") {
            if let b = o.bozza { SchedaRipresa(bozza: b) }
            if !o.haPiano {
                Vetro {
                    Intestazione(oggetto: .energia, titolo: "Nessun piano")
                    PulsantePieno(testo: "Importa il piano", simbolo: "square.and.arrow.down") { Regia.s.apri(.importa) }
                    Button("Crea una settimana d'esempio") { Regia.s.esempio() }.font(.footnote.weight(.medium)).frame(maxWidth: .infinity)
                }
            } else if let s = aperte.first {
                SchedaSeduta(s: s)
            }
            let avvisi = o.avvisi.filter { !$0.hasPrefix("Ieri è saltata") || !aperte.isEmpty && ieriSaltata }
            if !avvisi.isEmpty { SchedaAvvisi(oggi: o, avvisi: avvisi) }
            Elenco(rientro: 62) {
                ForEach(aperte.dropFirst()) { RigaSeduta(s: $0) }
                ForEach(fatti) { a in NavigationLink(value: a) { RigaAttivita(a: a) } }
                if fatti.isEmpty { ForEach(chiuse) { RigaSeduta(s: $0) } }
                if o.haPiano, o.sedute.isEmpty, fatti.isEmpty { RigaPorta(oggetto: .sonno, titolo: "Riposo", freccia: false) }
                if let p = o.prossima { RigaSeduta(s: p, sopra: quando(p)) }
                if o.checkin { Button { Regia.s.apri(.checkin) } label: { RigaPorta(oggetto: .cuore, titolo: "Check-in della settimana", coda: "1 min") } }
            }
            SchedaClaude(pagina: .fitness)
        }
    }

    /// Life non sa delle corse che Perf ha già trovato in Salute, e oggi può non esserci niente da fare.
    private var ieriSaltata: Bool {
        guard let ieri = Calendar.current.date(byAdding: .day, value: -1, to: Date()) else { return false }
        return Moduli.s.piano[Formati.iso(ieri)]?.contains { !$0.finita() } == true
    }

    private func quando(_ s: PonteLife.Seduta) -> String {
        guard let d = Formati.daISO(s.data) else { return "Poi" }
        return Calendar.current.isDateInTomorrow(d) ? "Domani" : d.formatted(.dateTime.weekday(.wide).day().locale(Formati.it)).primaMaiuscola
    }
}

/// Una seduta in una riga: si tocca e si apre la sua scheda.
struct RigaSeduta: View {
    let s: PonteLife.Seduta
    var sopra: String?

    var body: some View {
        let colore = Color.esa(s.colore)
        Button { tocco(); Regia.s.dettaglio(s.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: s.simbolo).font(.subheadline.weight(.semibold)).foregroundStyle(colore).frame(width: 34, height: 34).background(colore.opacity(0.17), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    if let sopra { Text(sopra).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
                    Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if sopra == nil { Text([s.ora, s.quanto].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if s.finita() {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.verde).accessibilityLabel("Fatta")
                } else if s.stato == .saltata {
                    Text("Saltata").font(.caption.weight(.medium)).foregroundStyle(Color.ambra)
                } else {
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SchedaRipresa: View {
    let bozza: PonteLife.Bozza
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle.fill").font(.system(size: 34)).foregroundStyle(Color.arancio)
            VStack(alignment: .leading, spacing: 2) {
                Text(bozza.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("In pausa, \(bozza.fatte) di \(bozza.totali) serie").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 6)
            Button("Riprendi") { tocco(); Regia.s.riprendi() }.font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent)
        }
        .padding(14)
        .scheda(tinta: .arancio)
    }
}

private struct SchedaAvvisi: View {
    let oggi: PonteLife.Oggi
    let avvisi: [String]
    var body: some View {
        Vetro(tinta: .ambra) {
            ForEach(avvisi, id: \.self) { a in
                Label { Text(a).font(.subheadline).lineLimit(2) } icon: { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.ambra) }
            }
            ForEach(oggi.proposte) { p in
                Button(p.testo) { tocco(); Regia.s.accetta(p) }.font(.subheadline.weight(.semibold)).buttonStyle(.glass)
            }
        }
    }
}

/// La seduta da fare: che cosa, quanto, e il tasto per partire. La stessa in Fitness, Palestra e Corsa.
struct SchedaSeduta: View {
    let s: PonteLife.Seduta
    /// In Palestra e in Corsa parte solo la sua metà.
    var parte: Regia.Parte = .tutta

    private var corsaVera: Allenamento? { s.haCorsa ? Motore.s.corsa(Date()) : nil }
    private var corsaFatta: Bool { s.finita(.corsa) }
    private var mista: Bool { s.haCorsa && s.haPalestra && parte == .tutta }

    var body: some View {
        let colore = Color.esa(s.colore), fatta = s.finita(parte)
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: parte == .palestra ? "dumbbell.fill" : s.simbolo)
                    Text([s.categoria, s.ora].compactMap { $0 }.joined(separator: ", ")).monospacedDigit()
                    Spacer(minLength: 4)
                    if fatta { Label(s.stato == .minima ? "Minima" : "Fatta", systemImage: "checkmark.circle.fill").foregroundStyle(Color.verde) }
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(colore)
                Text(s.titolo).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if s.km > 0, parte != .palestra { Dato(nome: s.tapis ? "Sul tapis" : "Distanza", valore: Formati.numero(s.km, decimali: 1), unita: "km") }
                if s.minuti > 0 { Dato(nome: "Durata", valore: Formati.durata(s.minuti / 60)) }
                if !s.esercizi.isEmpty, parte != .corsa { Dato(nome: "Esercizi", valore: "\(s.esercizi.count)") }
            }
            if !s.tratti.isEmpty, parte != .palestra { ProfiloSeduta(tratti: s.tratti) }
            if !fatta, parte == .tutta { PropostaSeduta(seduta: s.id) }
            if fatta { azioneFatta } else { azioni }
            if !fatta || s.mobilita != nil, parte == .tutta {
                if !fatta { ConsiglioSeduta(id: s.id) }
                if let mob = s.mobilita {
                    Button { tocco(); Regia.s.mobilita(mob.tipo) } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "figure.flexibility").font(.footnote.weight(.semibold)).foregroundStyle(Color.lilla).frame(width: 22, height: 22)
                            Text("Poi \(mob.titolo), \(mob.minuti) min").font(.footnote.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                            Spacer(minLength: 6)
                            Image(systemName: "play.fill").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [colore.opacity(0.20), .clear], startPoint: .top, endPoint: .center), in: .rect(cornerRadius: 24, style: .continuous))
        .scheda()
    }

    @ViewBuilder private var azioneFatta: some View {
        if let a = corsaVera, parte != .palestra {
            NavigationLink(value: a) { Text("Com'è andata").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 32) }.buttonStyle(.glass)
        } else {
            Button { Regia.s.dettaglio(s.id) } label: { Text("Com'è andata").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 32) }.buttonStyle(.glass)
        }
    }

    private var azioni: some View {
        HStack(spacing: 10) {
            if mista {
                mezza("Corsa", "figure.run", fatta: corsaFatta) { Regia.s.inizia(s.id, parte: .corsa) }
                mezza("Palestra", "dumbbell.fill", fatta: s.fattaPalestra) { Regia.s.inizia(s.id, parte: .palestra) }
            } else {
                PulsantePieno(testo: "Inizia", simbolo: "play.fill") { Regia.s.inizia(s.id, parte: parte == .tutta ? (s.haCorsa ? .corsa : .palestra) : parte) }
            }
            Menu {
                if s.haMinima {
                    Button(s.minutiMinima.map { "Versione minima, \($0) min" } ?? "Versione minima", systemImage: "hare") {
                        Regia.s.inizia(s.id, minima: true, parte: parte == .tutta ? (s.haCorsa && !corsaFatta ? .corsa : .palestra) : parte)
                    }
                }
                Button("Dettagli", systemImage: "list.bullet") { Regia.s.dettaglio(s.id) }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 28, height: 34)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Dettagli e versione minima")
        }
    }

    @ViewBuilder private func mezza(_ nome: String, _ simbolo: String, fatta: Bool, _ azione: @escaping () -> Void) -> some View {
        if fatta {
            Label(nome, systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.verde).frame(maxWidth: .infinity)
        } else {
            PulsantePieno(testo: nome, simbolo: simbolo, azione: azione)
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
        Sezione(titolo: "Allenati") {
            Elenco(rientro: 62) {
                NavigationLink(value: PaginaFitness.piano) { RigaPorta(oggetto: .energia, titolo: "Piano", sotto: "Questa settimana", coda: piano) }
                NavigationLink(value: PaginaFitness.corsa) { RigaPorta(oggetto: .attivita, titolo: "Corsa", sotto: "Questa settimana", coda: corsa) }
                NavigationLink(value: PaginaFitness.palestra) { RigaPorta(oggetto: .corpo, titolo: "Palestra", sotto: palestra(f), coda: "\(f.palestra.routine.count) routine") }
                NavigationLink(value: PaginaFitness.mobilita) { RigaPorta(oggetto: .mente, titolo: "Mobilità", sotto: f.mobilita.fattaOggi ? "Fatta oggi" : f.mobilita.nome, coda: "\(f.mobilita.minuti) min") }
            }
        }
    }

    private func palestra(_ f: PonteLife.Foto) -> String {
        guard let ultima = f.palestra.fatte.first, let d = Formati.daISO(ultima.data) else { return "Ancora nessuna" }
        let giorni = Calendar.current.dateComponents([.day], from: d, to: Calendar.current.startOfDay(for: Date())).day ?? 0
        return giorni <= 0 ? "Fatta oggi" : giorni == 1 ? "Ultima ieri" : "Ultima \(giorni) giorni fa"
    }

    private var corsa: String {
        let inizio = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let km = Motore.s.storico.allenamenti.filter { $0.corsa && $0.inizio >= inizio }.reduce(0) { $0 + ($1.km ?? 0) }
        let previsti = Moduli.s.settimana?.kmPrevisti ?? 0
        return previsti > 0 ? "\(Formati.numero(km)) di \(Formati.numero(previsti)) km" : "\(Formati.numero(km, decimali: 1)) km"
    }

    private var piano: String {
        guard let s = Moduli.s.settimana, s.previste > 0 else { return "Libera" }
        return "\(s.giorni.flatMap(\.sedute).count(where: { $0.finita() })) di \(s.previste)"
    }
}

/// Tutte le attività, un mese per sezione.
struct TuttiAllenamenti: View {
    var body: some View {
        let mesi = Dictionary(grouping: Motore.s.storico.allenamenti) { Calendar.current.dateInterval(of: .month, for: $0.inizio)?.start ?? $0.inizio }.sorted { $0.key > $1.key }
        Pagina(colori: [.arancio]) {
            if mesi.isEmpty { Vetro { Text("Nessun allenamento in Salute.").font(.subheadline).foregroundStyle(.secondary) } }
            ForEach(mesi, id: \.key) { mese, v in
                Sezione(titolo: mese.formatted(.dateTime.month(.wide).locale(Formati.it)).primaMaiuscola, nota: v.count == 1 ? "1 attività" : "\(v.count) attività") {
                    Elenco(rientro: 66) { ForEach(v) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) } } }
                }
            }
        }
        .navigationTitle("Attività")
        .toolbarTitleDisplayMode(.inline)
    }
}
