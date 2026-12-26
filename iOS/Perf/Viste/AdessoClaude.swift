import LifeModuli
import SwiftUI

/// Che cosa conta a quest'ora, sotto gli anelli. Una cosa sola e un tasto che porta dove serve.
/// I punti in fondo sono le parti del giorno: si toccano per rileggere le altre.
struct Adesso: View {
    let g: Giornata
    @State private var scelta: ParteGiorno?
    @State private var linea = false

    var body: some View {
        // Le parole cambiano da sole quando passa l'ora, anche con la pagina aperta.
        TimelineView(.everyMinute) { t in
            let ora = ParteGiorno.di(t.date), parte = scelta ?? ora
            let m = Momenti.momento(parte, g)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    if m.diClaude { SegnoClaude(misura: 20) } else { Image(systemName: parte.simbolo).font(.caption.weight(.semibold)).foregroundStyle(Color.corallo).frame(width: 20, height: 20) }
                    Text(parte == ora ? "Adesso" : parte.nome).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    parti(parte, ora)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.titolo).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(m.testo).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .contentTransition(.opacity)
                HStack(spacing: 10) {
                    if !m.porta.isEmpty {
                        Button(m.fare.isEmpty ? "Vedi" : m.fare) { tocco(); Giro.s.vai(m.porta) }.buttonStyle(.glassProminent).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    if Letture.s.pagina(.oggi, g.giorno) != nil { Button("Perché") { tocco(); linea = true }.buttonStyle(.glass) }
                    Spacer(minLength: 0)
                    if Letture.s.analizza { ProgressView().controlSize(.small).accessibilityLabel("Claude sta scrivendo") }
                }
                .font(.subheadline.weight(.semibold))
            }
            .onChange(of: ora) { scelta = nil }
        }
        .sheet(isPresented: $linea) {
            if let l = Letture.s.pagina(.oggi, g.giorno) {
                FoglioClaude(parole: ParoleClaude(titolo: l.titolo.isEmpty ? l.breve : l.titolo, breve: l.titolo.isEmpty ? "" : l.breve, cambiato: l.cambiato, lettura: l, quando: Letture.s.quando(g.giorno)))
            }
        }
    }

    private func parti(_ scelta: ParteGiorno, _ ora: ParteGiorno) -> some View {
        HStack(spacing: 0) {
            ForEach(ParteGiorno.allCases, id: \.self) { p in
                Button { tocco(); withAnimation(.snappy) { self.scelta = p == ora ? nil : p } } label: {
                    Image(systemName: p.simbolo).font(.caption2.weight(.semibold))
                        .foregroundStyle(p == scelta ? Color.corallo : .secondary.opacity(p == ora ? 0.9 : 0.45))
                        .frame(width: 28, height: 28).background(Color.corallo.opacity(p == scelta ? 0.16 : 0), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.nome)
                .accessibilityAddTraits(p == scelta ? .isSelected : [])
            }
        }
    }
}

// MARK: La seduta di oggi

/// Claude cambierebbe la seduta di oggi. Un tocco e il piano cambia, un altro e resta com'è.
struct PropostaSeduta: View {
    let seduta: String

    var body: some View {
        if let p = Letture.s.proposta(seduta) {
            let m = p.modifica, attesa = Letture.s.rispostaProposta?.id == p.id
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SegnoClaude(misura: 22)
                    Text(m.fatta ? "Cambiata" : nome(m)).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    if m.fatta { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.verde) }
                }
                if !m.fatta { Text(m.perche).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if let e = m.errore { Text(e).font(.footnote).foregroundStyle(Color.ambra) }
                if !m.fatta, m.errore == nil {
                    HStack(spacing: 10) {
                        Button { tocco(); Task { await Letture.s.rispondi(p, true) } } label: { if attesa { ProgressView() } else { Text("Applica") } }.buttonStyle(.glassProminent)
                        Button("Lascia così") { tocco(); Task { await Letture.s.rispondi(p, false) } }.buttonStyle(.glass)
                    }
                    .font(.subheadline.weight(.semibold)).disabled(attesa)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.corallo.opacity(0.10), in: .rect(cornerRadius: 18, style: .continuous))
        }
    }

    private func nome(_ m: Letture.Piano.Modifica) -> String {
        if !m.dopo.isEmpty { return m.dopo.primaMaiuscola }
        return m.azione == "sposta" ? "La sposterei" : m.azione == "togli" ? "Oggi la salterei" : "La cambierei"
    }
}

/// Una seduta scritta apposta: quanto tempo c'è, che cosa si vuole fare, e Claude la prepara guardando il corpo e la settimana.
struct FammiSeduta: View {
    private enum Genere: String, CaseIterable, Identifiable {
        case scegli = "Decidi tu", corsa = "Corsa", palestra = "Palestra", casa = "In casa"
        var id: String { rawValue }
    }

    @State private var genere = Genere.scegli
    @State private var minuti = 40
    @State private var giorno = Date()
    @State private var testo = ""
    @State private var pronta: (id: String, seduta: Lavori.Seduta)?
    @State private var errore: String?
    @State private var lavoro: Task<Void, Never>?
    @State private var mette = false
    @FocusState private var scrive: Bool
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Pagina(colori: [.arancio]) {
                if let pronta { proposta(pronta.seduta) } else { richiesta }
                if lavoro != nil { AttesaClaude(testo: "Guardo recupero, carico e settimana") { lavoro?.cancel(); lavoro = nil } }
                if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if let pronta {
                        PulsantePieno(testo: "Metti nel piano", simbolo: "calendar.badge.plus", occupato: mette) { metti(pronta.id) }
                    } else {
                        PulsantePieno(testo: "Preparala", simbolo: "sparkles") { chiedi() }.disabled(lavoro != nil || !Lavori.s.disponibile)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            .navigationTitle(pronta == nil ? "Fammi una seduta" : "La tua seduta")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } }
                if pronta != nil { ToolbarItem(placement: .topBarTrailing) { Button("Rifalla") { tocco(); withAnimation { pronta = nil } } } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
        }
        .onDisappear { lavoro?.cancel() }
    }

    @ViewBuilder private var richiesta: some View {
        Picker("Che cosa", selection: $genere) { ForEach(Genere.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
        Vetro(spazio: 14) {
            Stepper(value: $minuti, in: 10...180, step: 5) { Text("\(minuti) minuti").font(.title3.weight(.semibold)).monospacedDigit() }
            DatePicker("Quando", selection: $giorno, in: Date()..., displayedComponents: .date).font(.subheadline)
            TextField("Altro? Per esempio: gambe stanche, solo manubri", text: $testo, axis: .vertical).lineLimit(1...4).font(.subheadline).focused($scrive)
        }
        if !Lavori.s.disponibile { Text(Rete.s.connesso ? "Il server di Claude è spento." : "Prima collega Life dal profilo.").font(.footnote).foregroundStyle(.secondary) }
    }

    @ViewBuilder private func proposta(_ s: Lavori.Seduta) -> some View {
        Vetro(spazio: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.titolo).font(.title2.weight(.bold))
                if !s.sottotitolo.isEmpty { Text(s.sottotitolo).font(.subheadline).foregroundStyle(.secondary) }
            }
            HStack {
                Dato(nome: "Durata", valore: Formati.durata(Double(s.minuti) / 60))
                if let km = s.km, km > 0 { Dato(nome: "Distanza", valore: Formati.numero(km, decimali: 1), unita: "km") }
                Dato(nome: "Quando", valore: nomeGiorno(s.data).components(separatedBy: " ").first ?? "")
            }
        }
        if !s.perche.isEmpty { FraseClaude(testo: s.perche) }
        Sezione(titolo: "Com'è fatta") {
            Elenco {
                ForEach(Array(s.passi.enumerated()), id: \.offset) { _, p in
                    HStack {
                        Text(p.nome).font(.subheadline)
                        Spacer(minLength: 8)
                        Text(p.quanto).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                    }
                }
                if let c = s.corta { Label("Se manca il tempo: \(c)", systemImage: "hare").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        if !s.attenzione.isEmpty { Label(s.attenzione, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.ambra) }
    }

    private func chiedi() {
        scrive = false
        errore = nil
        let campi: [String: J] = ["genere": .str(genere == .scegli ? "" : genere == .casa ? "in casa, a corpo libero" : genere.rawValue.lowercased()), "minuti": .num(Double(minuti)), "data": .str(Formati.iso(giorno)), "testo": .str(testo)]
        lavoro = Task {
            let e = await Lavori.s.chiedi(.seduta, campi)
            guard !Task.isCancelled else { return }
            lavoro = nil
            switch e {
            case .seduta(let id, let s):
                toccoRiuscito()
                withAnimation { pronta = (id, s) }
            case .errore(let t): errore = t
            default: errore = "Risposta non riconosciuta."
            }
        }
    }

    private func metti(_ id: String) {
        mette = true
        errore = nil
        Task {
            errore = await Lavori.s.metti(id)
            mette = false
            if errore == nil {
                toccoRiuscito()
                chiudi()
            }
        }
    }
}

// MARK: La settimana

/// Com'è andata la settimana finita: il giudizio, che cosa ha funzionato e che cosa si vede nei dati, e la prossima.
struct PaginaSettimana: View {
    var body: some View {
        Pagina(colori: [.ambra]) {
            if let s = Letture.s.settimana {
                VStack(alignment: .leading, spacing: 8) {
                    Text(s.voto == "bene" ? "Settimana buona" : s.voto == "male" ? "Settimana storta" : "Settimana così così").font(.footnote.weight(.semibold)).foregroundStyle(s.voto == "bene" ? Color.verde : s.voto == "male" ? .corallo : .ambra)
                    Text(s.lettura.titolo).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text(s.lettura.breve).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Approfondimento(lettura: s.lettura)
                if !s.scoperte.isEmpty {
                    Sezione(titolo: "Nei tuoi dati") {
                        ForEach(s.scoperte, id: \.self) { x in
                            Vetro(spazio: 6) {
                                Text(x.titolo).font(.headline)
                                Text(x.testo).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                Label(x.prova, systemImage: "chart.dots.scatter").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !s.prossima.testo.isEmpty {
                    Vetro(spazio: 6, tinta: .corallo) {
                        Text(s.prossima.titolo.isEmpty ? "La prossima" : s.prossima.titolo).font(.headline)
                        Text(s.prossima.testo).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Vetro {
                    Text("La prima arriva domenica sera").font(.headline)
                    Text("Claude guarda sonno, sedute, carico e pasti dei sette giorni e ti dice che cosa ha funzionato.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Elenco(rientro: 62) {
                if Moduli.s.foto.oggi.checkin { Button { tocco(); Regia.s.apri(.checkin) } label: { RigaPorta(simbolo: "heart.text.square.fill", tinta: .corallo, titolo: "Check-in della settimana", sotto: "Un minuto: serve al piano") } }
                Button { tocco(); Giro.s.apriChat("Sulla settimana appena finita: ", manda: false) } label: { RigaPorta(simbolo: "sparkles", tinta: .corallo, titolo: "Parlane con Claude") }
            }
        }
        .navigationTitle("La settimana")
        .navigationSubtitle(date)
        .toolbarTitleDisplayMode(.inline)
    }

    private var date: String {
        guard let s = Letture.s.settimana, let a = Formati.daISO(s.dal), let b = Formati.daISO(s.al) else { return "" }
        return "dal \(Formati.breve(a)) al \(Formati.breve(b))"
    }
}
