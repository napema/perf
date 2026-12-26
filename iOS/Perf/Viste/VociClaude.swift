import LifeModuli
import SwiftUI

// Le parole di Claude dentro le pagine. A vista c'è solo una riga con la conclusione: il resto sta in un foglio.
// Apple Intelligence compare solo se accesa dalle impostazioni.

/// Quello che si legge aprendo una riga di Claude.
struct ParoleClaude {
    var titolo: String
    var breve = ""
    var cambiato: String?
    var lettura: Letture.Lettura?
    var quando: Date?
    /// Con che cosa si comincia a parlarne in chat.
    var argomento = "oggi"
}

/// Una riga sola: il fumetto e la conclusione. Si tocca e si apre tutto.
struct RigaClaude: View {
    let parole: ParoleClaude
    @State private var aperto = false

    var body: some View {
        Button {
            tocco()
            aperto = true
        } label: {
            HStack(spacing: 11) {
                SegnoClaude()
                Text(parole.titolo).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Claude: \(parole.titolo)")
        .sheet(isPresented: $aperto) { FoglioClaude(parole: parole) }
    }
}

struct FoglioClaude: View {
    let parole: ParoleClaude
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Pagina(colori: [.corallo]) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(parole.titolo).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    if !parole.breve.isEmpty { Text(parole.breve).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
                    if let c = parole.cambiato {
                        Label { Text(c).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "arrow.triangle.branch").foregroundStyle(Color.ambra) }
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let l = parole.lettura { Approfondimento(lettura: l) }
                VStack(alignment: .leading, spacing: 10) {
                    if let d = parole.lettura?.domanda { domanda(d, d, manda: true) }
                    domanda("Parlane con Claude", "Su \(parole.argomento), \"\(parole.titolo)\": ", manda: false)
                }
            }
            .navigationTitle("Claude")
            .navigationSubtitle(parole.quando.map { "Alle \(Formati.ora($0))" } ?? "")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
        }
        .presentationDetents([.medium, .large])
    }

    /// Una domanda già pronta parte subito; se no la chat si apre con l'argomento scritto, da completare.
    private func domanda(_ nome: String, _ testo: String, manda: Bool) -> some View {
        Button(nome, systemImage: "sparkles") {
            tocco()
            chiudi()
            Task {
                // La chat si apre dalla radice: prima deve chiudersi questo foglio.
                try? await Task.sleep(for: .seconds(0.6))
                Giro.s.apriChat(testo, manda: manda)
            }
        }
        .font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).buttonStyle(.glass)
    }
}

/// La riga di Claude in un giorno passato: la linea che valeva quel giorno.
struct LineaClaude: View {
    let giornata: Giornata

    private var parole: ParoleClaude? {
        let l = Letture.s.pagina(.oggi, giornata.giorno), quando = Letture.s.quando(giornata.giorno)
        guard let l else { return nil }
        return ParoleClaude(titolo: l.titolo.isEmpty ? l.breve : l.titolo, breve: l.titolo.isEmpty ? "" : l.breve, cambiato: l.cambiato, lettura: l, quando: quando)
    }

    var body: some View {
        if let parole {
            RigaClaude(parole: parole)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Circle().fill(giornata.livello.colore).frame(width: 9, height: 9)
                    Text(giornata.livello.titolo).font(.subheadline.weight(.semibold))
                }
                if Intelligenza.s.attiva { TestoTelefono(pagina: .oggi, giornata: giornata) }
                if Calendar.current.isDateInToday(giornata.giorno) { StatoAnalisi() }
            }
        }
    }
}

/// Il testo di Apple Intelligence, dove Claude non ha scritto.
struct TestoTelefono: View {
    let pagina: Intelligenza.Pagina
    let giornata: Giornata

    var body: some View {
        let t = Intelligenza.s.consiglio(pagina, giornata)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "apple.intelligence").font(.caption).foregroundStyle(.secondary)
            TestoCorto(testo: t ?? "Sto leggendo i dati")
        }
        .task(id: "\(pagina.rawValue)\(giornata.giorno)\(giornata.recupero ?? -1)\(giornata.sonno ?? -1)") { await Intelligenza.s.prepara(pagina, giornata) }
    }
}

private struct Firma: View {
    var quando: Date?
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles").foregroundStyle(Color.corallo)
            Text(quando.map { "Claude, \(Formati.ora($0))" } ?? "Claude")
        }
        .font(.caption2.weight(.medium)).foregroundStyle(.secondary)
    }
}

/// Che cosa sta facendo Claude quando la pagina non ha ancora parole sue.
struct StatoAnalisi: View {
    var body: some View {
        let l = Letture.s
        if l.analizza {
            HStack(spacing: 7) {
                ProgressView().controlSize(.mini)
                Text("Claude sta analizzando i tuoi dati")
            }
            .font(.caption).foregroundStyle(.secondary)
        } else if !Rete.s.connesso {
            Text("Collega Life dal profilo per avere Claude.").font(.caption).foregroundStyle(.secondary)
        } else if !Coach.s.collegato {
            Text(Coach.s.maiVisto ? "Claude non è ancora collegato." : "Il server di Claude è spento.").font(.caption).foregroundStyle(.secondary)
        } else {
            Button(l.errore == nil ? "Fai analizzare a Claude" : "Riprova l'analisi", systemImage: "sparkles") {
                tocco()
                Task { await l.rianalizza() }
            }
            .font(.footnote.weight(.semibold)).buttonStyle(.glass)
        }
    }
}

/// L'analisi da leggere a colpo d'occhio: i numeri in riquadri, poi pezzi corti con il loro titolo, poi che cosa fare.
struct Approfondimento: View {
    let lettura: Letture.Lettura

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !lettura.punti.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .top), GridItem(.flexible(), spacing: 8, alignment: .top)], spacing: 8) {
                    ForEach(lettura.punti, id: \.self) { riquadro($0) }
                }
            }
            ForEach(lettura.parti, id: \.self) { p in
                VStack(alignment: .leading, spacing: 4) {
                    if !p.titolo.isEmpty { Text(p.titolo).font(.subheadline.weight(.semibold)) }
                    Text(p.testo).font(.subheadline).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                .accessibilityElement(children: .combine)
            }
            if !lettura.fare.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Da fare", systemImage: "arrow.right.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Color.corallo)
                    Text(lettura.fare).font(.subheadline.weight(.medium)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.corallo.opacity(0.12), in: .rect(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private func riquadro(_ p: Letture.Punto) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(p.segno == "bene" ? Color.verde : p.segno == "attenzione" ? .arancio : .secondary).frame(width: 6, height: 6)
                Text(p.nome).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            Text(p.valore).font(.title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if !p.nota.isEmpty { Text(p.nota).font(.caption).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .scheda(20)
        .accessibilityElement(children: .combine)
    }
}

/// La riga di Claude di una pagina. Se non ha ancora scritto niente non c'è.
struct SchedaClaude: View {
    let pagina: Intelligenza.Pagina
    var giornata: Giornata? = Motore.s.oggi

    var body: some View {
        if let g = giornata {
            if let l = Letture.s.pagina(pagina, g.giorno) {
                RigaClaude(parole: ParoleClaude(titolo: l.titolo.isEmpty ? "Analisi di Claude" : l.titolo, breve: l.breve, lettura: l, quando: Letture.s.quando(g.giorno), argomento: pagina.argomento))
                    .padding(.horizontal, 16).padding(.vertical, 13).scheda(viva: true)
            } else if Intelligenza.s.attiva {
                Vetro { TestoTelefono(pagina: pagina, giornata: g) }
            }
        }
    }
}

/// Una frase sola, per una misura.
struct FraseClaude: View {
    let testo: String
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            SegnoClaude(misura: 24)
            TestoCorto(testo: testo).padding(.top, 2)
        }
        .padding(16).scheda()
    }
}

/// L'analisi di un allenamento fatto.
struct AnalisiAllenamento: View {
    let a: Allenamento
    var body: some View {
        if let l = Letture.s.allenamento(a) {
            RigaClaude(parole: ParoleClaude(titolo: l.titolo.isEmpty ? "Com'è andata" : l.titolo, breve: l.breve, lettura: l, argomento: "l'allenamento di \(Formati.giorno(a.inizio).lowercased())"))
                .padding(.horizontal, 16).padding(.vertical, 13).scheda(viva: true)
        }
    }
}

// MARK: Le sedute

/// Il consiglio per una seduta: perché conta, come farla, e che cosa fare se salta.
struct ConsiglioSeduta: View {
    let id: String
    @State private var aperto = false

    var body: some View {
        if let s = Letture.s.seduta(id) {
            Button {
                tocco()
                aperto = true
            } label: {
                HStack(spacing: 9) {
                    SegnoClaude(misura: 22)
                    Text("Perché e come farla").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $aperto) { foglio(s) }
        }
    }

    private func foglio(_ s: Letture.PerSeduta) -> some View {
        NavigationStack {
            Pagina(colori: [.corallo]) {
                Text(s.breve).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if !s.come.isEmpty { Vetro { elenco("Come farla", s.come.split(separator: "\n").map(String.init)) } }
                if !s.salti.isEmpty { Vetro { parte("Se la salti", s.salti) } }
            }
            .navigationTitle("Claude")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { aperto = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func elenco(_ nome: String, _ righe: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(nome).font(.subheadline.weight(.semibold))
            ForEach(righe, id: \.self) { r in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    if righe.count > 1 { Circle().fill(Color.corallo).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 } }
                    Text(r).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
        }
    }

    private func parte(_ nome: String, _ testo: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(nome).font(.footnote.weight(.semibold))
            Text(testo).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
}

// MARK: Ricalibra

/// Compare in Fitness solo quando c'è qualcosa da decidere: una seduta saltata nuova o delle proposte in attesa.
/// Appena fatto resta una riga per un'ora, poi sparisce. Dal più di Fitness si apre sempre.
struct SchedaRicalibra: View {
    /// Il foglio lo tiene la pagina: qui la scheda cambia mentre lui è aperto.
    @Binding var aperto: Bool
    private var l: Letture { .s }

    var body: some View {
        let perse = l.daRicalibrare
        Group {
            if l.controlla {
                riga("Claude sta ricalibrando", nil, gira: true)
            } else if !perse.isEmpty {
                invito(perse)
            } else if l.proposte > 0 {
                riga(l.proposte == 1 ? "Una proposta per il piano" : "\(l.proposte) proposte per il piano", "arrow.triangle.2.circlepath")
            } else if let q = fattoAlle {
                riga("Piano ricalibrato alle \(Formati.ora(q))", "checkmark.circle.fill")
            }
        }
        .animation(.snappy, value: perse.count)
        .animation(.snappy, value: l.controlla)
    }

    private var fattoAlle: Date? {
        guard let p = l.piano, p.errore == nil, p.superato == nil else { return nil }
        let q = p.applicato ?? p.quando
        return Date().timeIntervalSince(q) < 3600 ? q : nil
    }

    private func invito(_ perse: [PonteLife.Seduta]) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.title3.weight(.semibold))
                .foregroundStyle(LinearGradient(colors: [.ambra, .corallo], startPoint: .topLeading, endPoint: .bottomTrailing))
                .symbolEffect(.breathe)
            VStack(alignment: .leading, spacing: 1) {
                Text(perse.count == 1 ? "Una seduta saltata" : "\(perse.count) sedute saltate").font(.subheadline.weight(.semibold))
                Text(perse.count == 1 ? perse[0].titolo : "Rimetto in riga il piano").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button("Ricalibra") { tocco(); aperto = true }.font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent)
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 12)
        .scheda(tinta: .ambra)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.ambra.opacity(0.7), .corallo.opacity(0.15), .clear], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contextMenu { Button("Lascia il piano com'è", systemImage: "eye.slash") { l.ignora(perse) } }
    }

    private func riga(_ testo: String, _ simbolo: String?, gira: Bool = false) -> some View {
        Button { tocco(); aperto = true } label: {
            HStack(spacing: 10) {
                if gira { ProgressView().controlSize(.small) } else if let simbolo { Image(systemName: simbolo).foregroundStyle(simbolo.hasPrefix("check") ? Color.verde : .ambra) }
                Text(testo).font(.footnote.weight(.medium))
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16).padding(.vertical, 11)
            .contentShape(Rectangle())
            .scheda(20, viva: true)
        }
        .buttonStyle(.plain)
    }
}

struct VistaRicalibra: View {
    @Environment(\.dismiss) private var chiudi
    @State private var nota = ""
    @State private var scelte: Set<String> = []
    @FocusState private var scrive: Bool
    private var l: Letture { .s }

    var body: some View {
        NavigationStack {
            Pagina(colori: [.arancio]) {
                if !Coach.s.collegato, !l.controlla {
                    Vetro { Label(Coach.s.maiVisto ? "Claude non è ancora collegato." : "Il server di Claude non dà segni di vita.", systemImage: "exclamationmark.circle").font(.subheadline) }
                }
                if l.controlla { lavora } else if let p = l.piano, p.superato == nil { esito(p) }
                if !l.controlla { richiesta }
            }
            .navigationTitle("Ricalibra")
            .navigationSubtitle(l.controlla ? "Claude sta guardando" : l.piano.map { "\(Formati.giorno($0.quando)), \(Formati.ora($0.quando))" } ?? "")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
        }
        .onAppear {
            // Quello di poco fa vale ancora, se nel frattempo non è saltato altro.
            let valido = l.daRicalibrare.isEmpty && l.piano.map { $0.errore == nil && $0.superato == nil && Date().timeIntervalSince($0.quando) < 2 * 3600 } ?? false
            if !valido, !l.controlla, Coach.s.collegato { Task { await l.controllaPiano() } }
            seleziona()
        }
        .onChange(of: l.piano) { _, _ in seleziona() }
    }

    private func seleziona() { scelte = Set(l.piano?.modifiche.filter { !$0.fatta }.map(\.id) ?? []) }

    private var lavora: some View {
        Vetro {
            HStack(spacing: 12) {
                ProgressView()
                Text("Ci metto circa un minuto. Puoi anche uscire e tornare.").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func esito(_ p: Letture.Piano) -> some View {
        if let e = p.errore {
            Vetro { Label(e, systemImage: "exclamationmark.circle").font(.subheadline) }
        } else {
            Vetro {
                Text(p.titolo).font(.title3.weight(.bold))
                Text(p.sintesi).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Firma(quando: p.quando)
            }
            if let o = p.oggi, Calendar.current.isDateInToday(p.quando) {
                Sezione(titolo: "Oggi") {
                    Vetro {
                        if !o.titolo.isEmpty { Text(o.titolo).font(.headline) }
                        Text(o.testo).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        if o.ora != nil || o.minuti != nil {
                            HStack {
                                if let h = o.ora { Dato(nome: "Alle", valore: h) }
                                if let m = o.minuti { Dato(nome: "Durata", valore: "\(m)", unita: "min") }
                            }
                        }
                    }
                }
            }
            if !p.saltate.isEmpty {
                Sezione(titolo: "Sedute saltate") {
                    Vetro(spazio: 16) { ForEach(p.saltate) { saltata($0) } }
                }
            }
            if !p.modifiche.isEmpty { modifiche(p) }
        }
    }

    private func saltata(_ s: Letture.Piano.Saltata) -> some View {
        let (nome, colore): (String, Color) = s.scelta == "recupera" ? ("Recupera", .verde) : s.scelta == "accorcia" ? ("Accorcia", .ambra) : ("Lascia andare", .secondary)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(2)
                Spacer(minLength: 8)
                Text(nome).font(.caption.weight(.semibold)).foregroundStyle(colore)
            }
            Text(s.testo).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func modifiche(_ p: Letture.Piano) -> some View {
        let aperte = p.modifiche.filter { !$0.fatta }
        Sezione(titolo: "Che cosa cambio", nota: aperte.isEmpty ? "fatto" : "scegli tu") {
            Vetro(spazio: 16) {
                ForEach(p.modifiche) { m in
                    Button {
                        tocco()
                        if scelte.contains(m.id) { scelte.remove(m.id) } else { scelte.insert(m.id) }
                    } label: { modifica(m) }
                        .buttonStyle(.plain)
                        .disabled(m.fatta || l.applica)
                        .accessibilityAddTraits(scelte.contains(m.id) ? .isSelected : [])
                }
            }
            if aperte.isEmpty {
                Button("Vedi le modifiche in Life", systemImage: "clock.arrow.circlepath") {
                    chiudi()
                    Task {
                        // Il registro si apre dalla radice: prima deve chiudersi questo foglio.
                        try? await Task.sleep(for: .seconds(0.6))
                        Regia.s.apri(.registro)
                    }
                }
                .font(.subheadline.weight(.medium)).buttonStyle(.glass)
            } else {
                PulsantePieno(testo: scelte.count == 1 ? "Applica una modifica" : "Applica \(scelte.count) modifiche", simbolo: "checkmark", occupato: l.applica) { Task { await l.applica(scelte) } }
                    .disabled(scelte.isEmpty)
                Text("Il piano cambia solo adesso, e solo per quelle scelte.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
    }

    private func modifica(_ m: Letture.Piano.Modifica) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: m.fatta || scelte.contains(m.id) ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(m.fatta ? Color.verde : scelte.contains(m.id) ? .corallo : .secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.titolo).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(giorno(m.primaData, m.primaOra))
                    if m.azione == "sposta" {
                        Image(systemName: "arrow.right")
                        Text(giorno(m.data ?? m.primaData, m.ora ?? m.primaOra)).foregroundStyle(Color.corallo)
                    } else {
                        Text(m.azione == "togli" ? "da togliere" : "da cambiare").foregroundStyle(Color.corallo)
                    }
                }
                .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                if !m.dopo.isEmpty, m.azione != "togli" { Text(m.dopo).font(.footnote).multilineTextAlignment(.leading) }
                Text(m.perche).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                if let e = m.errore { Text(e).font(.footnote).foregroundStyle(Color.arancio) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private func giorno(_ iso: String, _ ora: String?) -> String {
        let g = Formati.daISO(iso).map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Formati.it)) } ?? iso
        return ora.map { "\(g), \($0)" } ?? g
    }

    private var richiesta: some View {
        Vetro {
            Text("Qualcosa che devo sapere?").font(.subheadline.weight(.semibold))
            TextField("Per esempio: oggi ho solo mezz'ora, mi fa male il polpaccio", text: $nota, axis: .vertical).lineLimit(1...4).font(.subheadline).focused($scrive)
            Button(l.piano == nil ? "Ricalibra" : "Ricalibra di nuovo", systemImage: "arrow.clockwise") {
                tocco()
                scrive = false
                let testo = nota.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await l.controllaPiano(nota: testo) }
            }
            .font(.subheadline.weight(.semibold)).buttonStyle(.glass)
            .disabled(!Coach.s.collegato)
        }
    }
}

// MARK: La memoria

/// Quello che Claude sa di te. La memoria di claude.ai non arriva da sola: si porta qui con un tocco.
struct VistaMemoria: View {
    @State private var testo = Letture.s.memoria
    @State private var errore: String?
    @FocusState private var scrive: Bool

    private static let richiesta = "Usa il connettore Life. Scrivi in italiano, in seconda persona e in meno di 600 parole, quello che sai di me dalla tua memoria e che serve a un allenatore: obiettivi, orari, lavoro o studio, sport, infortuni, cibo, sonno, preferenze, come voglio che mi parli. Salvalo con lo strumento scrivi_config_modulo: modulo allenamenti, chiave perf_memoria, patch con il solo campo testo. Poi dimmi che cosa hai scritto."

    var body: some View {
        Form {
            Group {
                Section {
                    Button("Portala dal mio Claude", systemImage: "square.and.arrow.down") { Claude.apri(diretta: Self.richiesta) }
                    TextField("Obiettivi, orari, infortuni, come vuoi che ti parli", text: $testo, axis: .vertical).lineLimit(4...24).focused($scrive)
                    if testo != Letture.s.memoria { Button("Salva") { salva { try await Letture.s.scriviMemoria(testo) } } }
                    if let errore { Text(errore).font(.footnote).foregroundStyle(Color.arancio) }
                } header: { Text("Chi sei") } footer: {
                    Text("Il primo tasto apre Claude, che scrive qui quello che ricorda di te dalle vostre chat. Ripetilo quando cambia qualcosa di importante. Resta nel tuo database di Life.")
                }
                let ricordi = Coach.s.ricordi.filter { !Letture.s.dimenticato($0.id) }
                Section {
                    if ricordi.isEmpty { Text("Ancora niente.").foregroundStyle(.secondary) }
                    ForEach(ricordi.reversed()) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.testo).font(.subheadline)
                            Text(Formati.giorno(r.quando)).font(.caption).foregroundStyle(.secondary)
                        }
                        .swipeActions { Button("Dimentica", role: .destructive) { salva { try await Letture.s.dimentica(r.id) } } }
                    }
                } header: { Text("Imparato parlando") } footer: { Text("Scorri a sinistra per far dimenticare una cosa.") }
            }
            .listRowBackground(Color("Scheda").opacity(0.7))
        }
        .scrollContentBackground(.hidden)
        .background { SfondoVivo(colori: [.corallo]) }
        .navigationTitle("Cosa sa di te")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } } }
        .task { await Letture.s.leggi() }
        .onChange(of: Letture.s.memoria) { prima, dopo in if testo == prima { testo = dopo } }
    }

    private func salva(_ fai: @escaping () async throws -> Void) {
        errore = nil
        Task { do { try await fai(); toccoRiuscito() } catch { errore = "Non salvato: \(error.localizedDescription)" } }
    }
}

extension Intelligenza.Pagina {
    var argomento: String {
        switch self {
        case .oggi: "oggi"
        case .sforzo: "lo sforzo"
        case .sonno: "il sonno"
        case .recupero: "il recupero"
        case .energia: "l'energia"
        case .stress: "lo stress"
        case .biologia: "la mia età biologica"
        case .diario: "le mie abitudini"
        case .fitness: "l'allenamento"
        case .carico: "il carico"
        case .corsa: "la corsa"
        case .palestra: "la palestra"
        case .mobilita: "la mobilità"
        case .piano: "il piano"
        case .pasti: "i pasti"
        }
    }
}
