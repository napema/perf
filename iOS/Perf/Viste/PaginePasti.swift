import LifeModuli
import SwiftUI

// Le pagine dietro ai pasti: la settimana, il menu da scrivere, il peso, i cibi e gli obiettivi.

/// I giorni di cui si sta scrivendo il menu.
struct GiorniMenu: Identifiable {
    var giorni: [String]
    var id: String { giorni.first ?? "" }
}

// MARK: La settimana

struct PaginaSettimanaPasti: View {
    @State private var spostamento = 0
    @State private var pianifica: GiorniMenu?
    @State private var rifare = false
    @State private var errore: String?
    @State private var scelto: PastoScelto?
    @State private var passati = false

    var body: some View {
        let _ = Moduli.s.versione
        let s = PonteLife.settimanaPasti(spostamento)
        Pagina(colori: [.corallo]) {
            frecce(s)
            if let s {
                let oggi = Formati.iso(Date()), indietro = s.giorni.filter { $0.data < oggi }
                if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
                if !s.esiste, spostamento >= 0 { azioni(s) }
                // Si parte da oggi: quello che si è già mangiato sta in fondo, chiuso.
                ForEach(spostamento == 0 ? s.giorni.filter { $0.data >= oggi } : s.giorni) { giorno($0) }
                if spostamento == 0, !indietro.isEmpty {
                    Button(passati ? "Nascondi i giorni passati" : "Mostra i giorni passati") { tocco(); withAnimation(.snappy) { passati.toggle() } }
                        .font(.footnote.weight(.semibold)).frame(maxWidth: .infinity)
                    if passati { ForEach(indietro) { giorno($0) } }
                }
                if s.esiste, spostamento >= 0 { azioni(s) }
                media(s)
            }
        }
        .navigationTitle("La settimana")
        .toolbarTitleDisplayMode(.inline)
        .sheet(item: $scelto) { FoglioPasto(scelto: $0) }
        .fullScreenCover(item: $pianifica) { Pianifica(giorni: $0.giorni) }
        .confirmationDialog("Hai toccato questo menu a mano", isPresented: $rifare, titleVisibility: .visible) {
            Button("Rifallo da capo", role: .destructive) { genera(s) }
        } message: { Text("Le scelte fatte da oggi in poi si perdono. I giorni passati restano come sono.") }
    }

    private func frecce(_ s: PonteLife.SettimanaPasti?) -> some View {
        HStack {
            Button("Settimana prima", systemImage: "chevron.left") { tocco(); spostamento -= 1 }.labelStyle(.iconOnly).buttonStyle(.glass).disabled(spostamento <= -12)
            Spacer()
            VStack(spacing: 1) {
                Text(spostamento == 0 ? "Questa settimana" : spostamento == 1 ? "Settimana prossima" : "Settimana").font(.subheadline.weight(.semibold))
                if let a = s?.giorni.first.flatMap({ Formati.daISO($0.data) }), let b = s?.giorni.last.flatMap({ Formati.daISO($0.data) }) {
                    Text("dal \(Formati.breve(a)) al \(Formati.breve(b))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Settimana dopo", systemImage: "chevron.right") { tocco(); spostamento += 1 }.labelStyle(.iconOnly).buttonStyle(.glass).disabled(spostamento >= 4)
        }
    }

    /// Un giorno: che cosa si mangia, pasto per pasto. I conti stanno nella pagina del giorno.
    private func giorno(_ g: PonteLife.GiornoPasti) -> some View {
        let fasce = g.fasce.filter { $0.stato != .nonPrevisto }
        return Vetro(spazio: 11) {
            NavigationLink { PaginaGiornoPasti(giorno: g.data) } label: {
                HStack(spacing: 8) {
                    Text(nomeGiorno(g.data)).font(.headline)
                    Spacer(minLength: 8)
                    Text(g.tipo).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if fasce.allSatisfy({ $0.stato == .daScegliere }), g.extra.isEmpty {
                Text("Menu da scrivere").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(fasce) { f in
                    Button { tocco(); scelto = PastoScelto(giorno: g.data, fascia: f) } label: { pasto(f.nome, f.cosa, vuoto: f.stato == .daScegliere || f.stato == .saltato) }.buttonStyle(.plain)
                }
                ForEach(g.extra) { pasto("In più", $0.nome, vuoto: false) }
            }
        }
    }

    private func pasto(_ nome: String, _ cosa: String, vuoto: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(nome).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).frame(width: 76, alignment: .leading)
            Text(cosa).font(.subheadline).foregroundStyle(vuoto ? Color.secondary : .primary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func media(_ s: PonteLife.SettimanaPasti) -> some View {
        Vetro(spazio: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("In media al giorno").font(.caption).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(s.media.kcalTesto).font(.title2.weight(.bold)).fontDesign(.rounded)
                    Text("di \(s.bersaglio.kcalTesto) kcal").font(.subheadline).foregroundStyle(.secondary)
                }
                .monospacedDigit()
            }
            BarreMacro(macro: s.media, bersaglio: s.bersaglio)
        }
    }

    private func azioni(_ s: PonteLife.SettimanaPasti) -> some View {
        let oggi = Formati.iso(Date()), restanti = s.giorni.map(\.data).filter { $0 >= oggi }
        return VStack(spacing: 10) {
            PulsantePieno(testo: spostamento == 0 ? "Scrivi il menu dei giorni che restano" : "Scrivi il menu", simbolo: "sparkles") { pianifica = GiorniMenu(giorni: restanti) }
            Button { tocco(); if s.tua { rifare = true } else { genera(s) } } label: {
                Label(s.esiste ? "Rifallo in automatico" : "Riempilo in automatico", systemImage: "wand.and.stars").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 34)
            }
            .buttonStyle(.glass)
        }
    }

    private func genera(_ s: PonteLife.SettimanaPasti?) {
        guard let s else { return }
        errore = PonteLife.genera(s.lunedi)
        if errore == nil { toccoRiuscito() }
    }
}

/// Un giorno qualunque della settimana.
struct PaginaGiornoPasti: View {
    let giorno: String
    @State private var scelto: PastoScelto?
    @State private var mangiato = false

    var body: some View {
        let _ = Moduli.s.versione
        Pagina(colori: [.corallo]) {
            if let g = PonteLife.pasti(giorno: giorno) {
                Bersaglio(g: g)
                MenuGiorno(g: g) { scelto = PastoScelto(giorno: giorno, fascia: $0) }
                if !g.perche.isEmpty { Spiega(titolo: "Perché questi numeri", testo: [g.perche, g.fase.isEmpty ? "" : "Fase: \(g.fase.lowercased())."].filter { !$0.isEmpty }.joined(separator: " ")) }
            }
        }
        .navigationTitle(nomeGiorno(giorno))
        .toolbarTitleDisplayMode(.inline)
        .toolbar { if giorno <= Formati.iso(Date()) { ToolbarItem(placement: .topBarTrailing) { Button("Ho mangiato", systemImage: "plus") { tocco(); mangiato = true } } } }
        .sheet(item: $scelto) { FoglioPasto(scelto: $0) }
        .sheet(isPresented: $mangiato) { NavigationStack { FoglioMangiato(giorno: giorno, fascia: nil, alPosto: false) } }
    }
}

// MARK: Scrivere il menu

/// Il menu di più giorni: lo scrive Claude, si riempie da solo o si incolla. Poi si ritocca toccando un pasto e si conferma.
struct Pianifica: View {
    let giorni: [String]
    @State private var voglia = ""
    @State private var bozza: PonteLife.PianoLetto?
    @State private var nota = ""
    @State private var errore: String?
    @State private var lavoro: Task<Void, Never>?
    @State private var scelto: PastoScelto?
    @State private var incolla = false
    @FocusState private var scrive: Bool
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        let _ = Moduli.s.versione
        NavigationStack {
            Pagina(colori: [.corallo]) {
                if let bozza { anteprima(bozza) } else {
                    richiesta
                    if lavoro != nil { AttesaClaude(testo: "Claude sta scrivendo il menu. Ci mette un paio di minuti.") { lavoro?.cancel(); lavoro = nil } }
                    if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
                    ForEach(Array(giorni.enumerated()), id: \.element) { i, d in giorno(d, prima: i > 0 ? giorni[i - 1] : nil) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if let bozza {
                        PulsantePieno(testo: "Metti nel menu", simbolo: "checkmark") { metti(bozza) }
                    } else {
                        PulsantePieno(testo: "Va bene così", simbolo: "checkmark") { conferma() }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            .navigationTitle(bozza == nil ? "Il menu" : "La proposta")
            .navigationSubtitle(sottotitolo)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(bozza == nil ? "Chiudi" : "Lascia perdere", systemImage: "xmark") { if bozza == nil { chiudi() } else { withAnimation { bozza = nil } } }
                }
                if bozza == nil { ToolbarItem(placement: .topBarTrailing) { Button("Incolla un piano", systemImage: "doc.on.clipboard") { tocco(); incolla = true } } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
            }
            .sheet(item: $scelto) { s in
                NavigationStack { FoglioMenu(giorno: s.giorno, fascia: s.fascia) }.environment(\.chiudiPasto, { scelto = nil })
            }
            .sheet(isPresented: $incolla) {
                IncollaPiano { letto in
                    nota = ""
                    withAnimation { bozza = letto }
                }
            }
        }
        .onDisappear { lavoro?.cancel() }
    }

    private var sottotitolo: String {
        guard let a = giorni.first.flatMap(Formati.daISO), let b = giorni.last.flatMap(Formati.daISO) else { return "" }
        return giorni.count == 1 ? nomeGiorno(giorni[0]) : "dal \(Formati.breve(a)) al \(Formati.breve(b))"
    }

    private var richiesta: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Richieste? Per esempio: niente pesce, cena fuori venerdì", text: $voglia, axis: .vertical).lineLimit(1...4).focused($scrive)
            HStack(spacing: 10) {
                Button("Scrivilo con Claude", systemImage: "sparkles") { chiedi() }.buttonStyle(.glassProminent).disabled(lavoro != nil || !Lavori.s.disponibile)
                Button("Automatico") { riempi() }.buttonStyle(.glass).disabled(lavoro != nil)
            }
            .font(.subheadline.weight(.semibold))
            if !Lavori.s.disponibile { Text("Il server di Claude è spento: puoi riempirlo in automatico o a mano.").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(16).scheda()
    }

    private func giorno(_ d: String, prima: String?) -> some View {
        let g = PonteLife.pasti(giorno: d)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(nomeGiorno(d)).font(.headline)
                    if let g { Text("\(g.tipo), \(g.totale.kcalTesto) di \(g.bersaglio.kcalTesto) kcal").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                }
                Spacer(minLength: 8)
                if let prima, let g { Button("Come il giorno prima") { copia(prima, in: g) }.font(.footnote.weight(.semibold)) }
            }
            .padding(.horizontal, 4)
            Elenco(rientro: 62) {
                ForEach(g?.fasce.filter(\.aCasa) ?? []) { f in
                    Button { tocco(); scelto = PastoScelto(giorno: d, fascia: f) } label: {
                        RigaPorta(simbolo: simboloFascia(f.id), tinta: f.stato == .daScegliere ? .ambra : .secondary, titolo: f.cosa, sotto: f.nome, coda: f.macro.kcal > 0 ? f.macro.kcalTesto : nil)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func anteprima(_ b: PonteLife.PianoLetto) -> some View {
        if !nota.isEmpty { FraseClaude(testo: nota) }
        ForEach(b.menu) { g in
            Sezione(titolo: nomeGiorno(g.data)) {
                Elenco {
                    ForEach(g.righe) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.fascia).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            Text(r.cosa).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        if !b.nuovi.isEmpty {
            Sezione(titolo: "Cibi nuovi", nota: "\(b.nuovi.count)") { Elenco { ForEach(b.nuovi, id: \.nome) { RigaCibo(cibo: $0) } } }
        }
        if !b.problemi.isEmpty { Spiega(titolo: b.problemi.count == 1 ? "Una riga lasciata fuori" : "\(b.problemi.count) righe lasciate fuori", testo: b.problemi.joined(separator: "\n")) }
    }

    private func chiedi() {
        tocco()
        scrive = false
        errore = nil
        let richiesti: [J] = giorni.compactMap { d in
            guard let g = PonteLife.pasti(giorno: d) else { return nil }
            let fasce = g.fasce.filter(\.aCasa).map { J.str($0.id) }
            guard !fasce.isEmpty else { return nil }
            let b = g.bersaglio
            return .obj(["data": .str(d), "fasce": .arr(fasce), "kcal": .num(b.kcal.rounded()), "p": .num(b.p.rounded()), "c": .num(b.c.rounded()), "g": .num(b.g.rounded())])
        }
        guard !richiesti.isEmpty else { return errore = "In questi giorni non mangi mai a casa: cambia la settimana tipo." }
        lavoro = Task {
            let e = await Lavori.s.chiedi(.menu, ["testo": .str(voglia), "giorni": .arr(richiesti)])
            guard !Task.isCancelled else { return }
            lavoro = nil
            switch e {
            case .menu(let testo, let detta):
                let letto = PonteLife.leggiPiano(testo)
                if letto.menu.isEmpty { errore = "La proposta non si legge. Riprova." } else {
                    nota = detta
                    toccoRiuscito()
                    withAnimation { bozza = letto }
                }
            case .errore(let t): errore = t
            default: errore = "Risposta non riconosciuta."
            }
        }
    }

    private func riempi() {
        tocco()
        errore = nil
        let settimane = Set(giorni.map { PonteLife.lunedi($0) })
        for l in settimane.sorted() { if let e = PonteLife.genera(l, solo: giorni) { errore = e } }
        if errore == nil { toccoRiuscito() }
    }

    private func copia(_ prima: String, in g: PonteLife.GiornoPasti) {
        tocco()
        for f in g.fasce where f.aCasa {
            let voci = PonteLife.menu(prima, f.id)
            if !voci.isEmpty { PonteLife.scegli(g.data, f.id, voci) }
        }
    }

    private func metti(_ b: PonteLife.PianoLetto) {
        if PonteLife.importa(b).isEmpty { errore = "Non sono riuscito a scriverlo nel menu." } else { toccoRiuscito() }
        withAnimation { bozza = nil }
    }

    private func conferma() {
        for l in Set(giorni.map { PonteLife.lunedi($0) }) { PonteLife.conferma(l) }
        toccoRiuscito()
        chiudi()
    }
}

/// Un piano scritto in un'altra chat: si copia la richiesta, si incolla la risposta.
private struct IncollaPiano: View {
    let letto: (PonteLife.PianoLetto) -> Void
    @State private var testo = ""
    @State private var problemi: [String] = []
    @State private var copiato = false
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Pagina(colori: [.corallo]) {
                Vetro {
                    TextField("Incolla qui la risposta della chat", text: $testo, axis: .vertical).lineLimit(5...14).font(.footnote.monospaced())
                    HStack(spacing: 10) {
                        PasteButton(payloadType: String.self) { x in Task { @MainActor in testo = x.first ?? "" } }.buttonBorderShape(.capsule)
                        Spacer()
                        Button("Leggi") { leggi() }.fontWeight(.semibold).buttonStyle(.glassProminent).disabled(testo.isEmpty)
                    }
                }
                ForEach(problemi, id: \.self) { Label($0, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
                Button(copiato ? "Copiata" : "Copia la richiesta da dare alla chat", systemImage: copiato ? "checkmark" : "doc.on.doc") {
                    tocco()
                    UIPasteboard.general.string = PonteLife.richiestaPiano
                    withAnimation { copiato = true }
                }
                .font(.subheadline.weight(.semibold)).buttonStyle(.glass)
            }
            .navigationTitle("Un piano da fuori")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
        }
    }

    private func leggi() {
        let p = PonteLife.leggiPiano(testo)
        guard !p.menu.isEmpty else { return problemi = p.problemi.isEmpty ? ["Non ci trovo nessun giorno."] : p.problemi }
        letto(p)
        chiudi()
    }
}

// MARK: Il peso

struct PaginaPeso: View {
    @State private var kg = 70.0
    @State private var scrive = false
    @State private var errore: String?

    var body: some View {
        let p = Moduli.s.pasti?.peso ?? PonteLife.PesoPasti()
        Pagina(colori: [.lilla]) {
            Vetro(spazio: 16) {
                HStack {
                    Dato(nome: "Media di 7 giorni", valore: p.media.map { Formati.numero($0, decimali: 1) } ?? "-", unita: "kg")
                    Dato(nome: "Alla settimana", valore: p.velocita.map { segno($0, 2) } ?? "-", unita: "kg")
                    if p.obiettivo > 0 { Dato(nome: "Obiettivo", valore: Formati.numero(p.obiettivo, decimali: 1), unita: "kg") }
                }
                GraficoLinea(punti: p.punti.compactMap { x in Formati.daISO(x.data).map { Punto(ora: $0, valore: x.kg) } }, colore: .lilla, decimali: 1, unita: "kg")
            }
            if let c = p.correzione {
                Vetro {
                    Label("\(segno(c.delta, 0)) kcal al giorno", systemImage: "arrow.up.arrow.down").font(.headline).foregroundStyle(Color.ambra)
                    Text(c.perche).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("Applica") { PonteLife.applica(c); toccoRiuscito() }.font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent)
                }
            }
            if scrive {
                Vetro {
                    Stepper(value: $kg, in: 30...250, step: 0.1) { Text("\(Formati.numero(kg, decimali: 1)) kg").font(.title2.weight(.bold)).monospacedDigit() }
                    PulsantePieno(testo: "Salva", simbolo: "checkmark") { salva() }
                }
            } else {
                PulsantePieno(testo: p.pesatoOggi ? "Correggi il peso di oggi" : "Segna il peso di oggi", simbolo: "scalemass.fill") { withAnimation { scrive = true } }
            }
            if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
            if p.obiettivo > 0 { Sezione(titolo: "Rispetto al piano") {
                Elenco {
                    riga("Oggi dovresti stare a", p.previsto.map { "\(Formati.numero($0, decimali: 1)) kg" })
                    riga("Quanto ti scosti", p.scarto.map { "\(segno($0, 1)) kg" })
                    riga("Dove arrivi a questo ritmo", p.proiezione.map { "\(Formati.numero($0, decimali: 1)) kg" })
                    riga("Pesate nella media", "\(p.pesate)")
                }
            } }
            Spiega(titolo: "Come si legge", testo: "Il peso di un giorno sale e scende di un chilo per acqua, sale e cene tardi. Conta la media dei sette giorni. Se per due settimane non va dove vuoi, qui compare una correzione alle calorie: si applica solo se la tocchi.")
        }
        .navigationTitle("Peso")
        .toolbarTitleDisplayMode(.inline)
        .onAppear { if let u = Moduli.s.pasti?.peso.punti.last?.kg ?? Motore.s.storico.ultimo(.peso)?.valore { kg = (u * 10).rounded() / 10 } }
    }

    private func segno(_ v: Double, _ decimali: Int) -> String { (v > 0 ? "+" : "") + Formati.numero(v, decimali: decimali) }

    private func riga(_ nome: String, _ valore: String?) -> some View {
        HStack {
            Text(nome).font(.subheadline)
            Spacer(minLength: 8)
            Text(valore ?? "-").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func salva() {
        guard PonteLife.pesata(kg) else { return errore = "Questo non sembra un peso." }
        errore = nil
        toccoRiuscito()
        withAnimation { scrive = false }
        Task {
            // Lo stesso numero va anche in Salute, così resta uno solo.
            do { try await Salute.salva(.peso, kg) } catch { errore = "Segnato nei pasti. In Salute no: attiva la scrittura in Impostazioni, Salute, Perf." }
            await Motore.s.aggiorna(subito: true)
        }
    }
}

// MARK: I cibi

struct PaginaCibi: View {
    @State private var fascia = "colazione"
    @State private var cerca = ""
    @State private var nuovo = false

    var body: some View {
        let _ = Moduli.s.versione
        let profilo = PonteLife.profiloPasti
        let cibi = PonteLife.archivioCibi(fascia).filter { cerca.isEmpty || $0.nome.localizedStandardContains(cerca) }
        Pagina(colori: [.verde]) {
            Picker("Pasto", selection: $fascia) { ForEach(profilo.fasce) { Text($0.nome).tag($0.id) } }.pickerStyle(.segmented)
            let spesso = profilo.spesso.filter { $0.id == fascia }
            if !spesso.isEmpty {
                Sezione(titolo: "Lo mangi spesso") {
                    Elenco { ForEach(spesso, id: \.nome) { c in Button { tocco(); PonteLife.salva([c], fascia: c.id) } label: { RigaCibo(cibo: c, simbolo: "plus.circle.fill", tinta: .verde) } } }
                }
            }
            Sezione(titolo: "Salvati", nota: "\(cibi.count)") {
                if cibi.isEmpty { Text("Nessun cibo per questo pasto.").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4) }
                Elenco {
                    ForEach(cibi) { c in
                        Menu {
                            Button(c.acceso ? "Non usarlo nel menu" : "Usalo nel menu", systemImage: c.acceso ? "eye.slash" : "eye") { PonteLife.alterna(c.id) }
                            Button("Elimina", systemImage: "trash", role: .destructive) { PonteLife.elimina(c.id) }
                        } label: { RigaCibo(cibo: c, simbolo: c.acceso ? "ellipsis" : "eye.slash").opacity(c.acceso ? 1 : 0.5) }
                    }
                }
            }
            ForEach(profilo.avvisi, id: \.self) { Label($0, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary) }
        }
        .searchable(text: $cerca, prompt: "Cerca")
        .navigationTitle("I tuoi cibi")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Nuovo cibo", systemImage: "plus") { tocco(); nuovo = true } } }
        .sheet(isPresented: $nuovo) { NuovoCibo(fascia: fascia) }
    }
}

private struct NuovoCibo: View {
    let fascia: String
    @State private var testo = ""
    @State private var trovati: [PonteLife.Cibo] = []
    @State private var errore: String?
    @State private var lavoro: Task<Void, Never>?
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Pagina(colori: [.verde]) {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Per esempio: 100 g di yogurt greco", text: $testo, axis: .vertical).lineLimit(1...4)
                    Button(Lavori.s.disponibile ? "Calcola con Claude" : "Leggi", systemImage: "sparkles") { leggi() }
                        .font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent).disabled(testo.isEmpty || lavoro != nil)
                }
                .padding(16).scheda()
                if lavoro != nil { AttesaClaude(testo: "Claude sta calcolando") { lavoro?.cancel(); lavoro = nil } }
                if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
                ForEach($trovati, id: \.nome) { $c in
                    Vetro {
                        Text(c.nome).font(.headline)
                        TextField("Porzione", text: $c.porzione).font(.subheadline)
                        CampiMacro(m: $c.macro)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !trovati.isEmpty {
                    PulsantePieno(testo: "Salva", simbolo: "checkmark") { PonteLife.salva(trovati, fascia: fascia); toccoRiuscito(); chiudi() }.padding(.horizontal, 16).padding(.bottom, 8)
                }
            }
            .navigationTitle("Nuovo cibo")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
        }
        .onDisappear { lavoro?.cancel() }
    }

    private func leggi() {
        tocco()
        errore = nil
        if let c = PonteLife.leggi(testo) { return trovati = [c] }
        guard Lavori.s.disponibile else { return errore = "Scrivi anche le calorie: yogurt 120 kcal 15p." }
        lavoro = Task {
            let e = await Lavori.s.chiedi(.stima, ["testo": .str(testo), "fascia": .str(fascia)])
            guard !Task.isCancelled else { return }
            lavoro = nil
            switch e {
            case .stima(let cibi, _): withAnimation { trovati = cibi }
            case .errore(let t): errore = t
            default: errore = "Risposta non riconosciuta."
            }
        }
    }
}

/// Calorie e macro da correggere a mano.
struct CampiMacro: View {
    @Binding var m: PonteLife.Macro

    var body: some View {
        HStack(spacing: 10) {
            campo("kcal", $m.kcal)
            campo("P", $m.p)
            campo("C", $m.c)
            campo("G", $m.g)
        }
    }

    private func campo(_ nome: String, _ v: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(nome).font(.caption).foregroundStyle(.secondary)
            TextField(nome, value: v, format: .number.precision(.fractionLength(0))).keyboardType(.numberPad).font(.subheadline.weight(.semibold)).monospacedDigit()
                .padding(.horizontal, 10).frame(height: 36).background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 11, style: .continuous))
        }
    }
}

// MARK: Obiettivi e settimana tipo

struct PaginaProfiloPasti: View {
    var body: some View {
        let _ = Moduli.s.versione
        let p = PonteLife.profiloPasti
        Pagina(colori: [.ambra]) {
            Vetro(spazio: 14) {
                HStack {
                    Dato(nome: "Oggi", valore: p.bersaglio.kcalTesto, unita: "kcal")
                    Dato(nome: "Mantenimento", valore: Formati.numero(p.mantenimento), unita: "kcal")
                    Dato(nome: "A riposo", valore: Formati.numero(p.basale), unita: "kcal")
                }
                Text("Proteine \(Formati.numero(p.bersaglio.p)) g, carboidrati \(Formati.numero(p.bersaglio.c)) g, grassi \(Formati.numero(p.bersaglio.g)) g").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            }
            Sezione(titolo: "Obiettivo") {
                Elenco {
                    Toggle(isOn: Binding(get: { p.programma }, set: { PonteLife.scrivi(.attivo, si: $0) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Segui il programma di corsa").font(.subheadline.weight(.medium))
                            Text("Più carboidrati nei giorni duri, meno a riposo").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if p.programma { conProgramma(p) } else { senzaProgramma(p) }
                }
            }
            Sezione(titolo: "La settimana tipo") {
                GrigliaTipo(p: p)
                Text("Tocca una casella: a casa, fuori, saltato.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            StimeFuori(p: p)
            Sezione(titolo: "Tu") {
                Elenco {
                    riga("Peso", p.peso > 0 ? "\(Formati.numero(p.peso, decimali: 1)) kg" : "-")
                    passo("Altezza", p.altezza, 1, 120...220, "cm") { PonteLife.scrivi(.altezzaCm, numero: $0) }
                    passo("Età", p.eta, 1, 12...100, "anni") { PonteLife.scrivi(.eta, numero: $0) }
                }
            }
        }
        .navigationTitle("Obiettivi")
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func conProgramma(_ p: PonteLife.ProfiloPasti) -> some View {
        HStack {
            Text("Che cosa vuoi").font(.subheadline)
            Spacer(minLength: 8)
            Picker("Che cosa vuoi", selection: Binding(get: { p.scopo }, set: { PonteLife.scegli($0) })) { ForEach(PonteLife.Scopo.allCases) { Text($0.nome).tag($0) } }.labelsHidden()
        }
        if p.scopo == .deficit {
            passo("Calorie medie", p.kcalDeficit, 25, 1200...5000, "kcal") { PonteLife.scrivi(.kcalDeficit, numero: $0) }
        } else {
            passo("Calorie medie", p.kcalMantenimento, 25, 1200...6000, "kcal") { PonteLife.scrivi(.kcalMedia, numero: $0) }
        }
        passo("Proteine", p.proteine, 2, 40...300, "g") { PonteLife.scrivi(.proteine, numero: $0) }
        if p.scopo == .deficit {
            passo("Peso da raggiungere", p.pesoObiettivo, 0.5, 40...150, "kg", 1) { PonteLife.scrivi(.pesoObiettivo, numero: $0) }
            DatePicker("Entro il", selection: Binding(get: { Formati.daISO(p.fineDeficit) ?? Date() }, set: { PonteLife.scrivi(.fineDeficit, testo: Formati.iso($0)) }), displayedComponents: .date).font(.subheadline)
        }
        if p.correzione != 0 { riga("Correzioni applicate", "\(Formati.numero(p.correzione)) kcal") }
    }

    @ViewBuilder
    private func senzaProgramma(_ p: PonteLife.ProfiloPasti) -> some View {
        scelta("Obiettivo", p.obiettivo, p.obiettivi) { PonteLife.scrivi(.obiettivo, testo: $0) }
        scelta("Quanto ti muovi", p.attivita, p.livelli) { PonteLife.scrivi(.attivita, testo: $0) }
        passo("In più o in meno", p.surplus, 50, -1000...1000, "kcal") { PonteLife.scrivi(.surplusKcal, numero: $0) }
        passo("Proteine per chilo", p.proteineKg, 0.1, 0.8...3.5, "g", 1) { PonteLife.scrivi(.proteineGkg, numero: $0) }
        passo("Grassi per chilo", p.grassiKg, 0.1, 0.4...2, "g", 1) { PonteLife.scrivi(.grassiGkg, numero: $0) }
    }

    private func riga(_ nome: String, _ valore: String) -> some View {
        HStack { Text(nome).font(.subheadline); Spacer(minLength: 8); Text(valore).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary) }
    }

    private func passo(_ nome: String, _ valore: Double, _ salto: Double, _ limiti: ClosedRange<Double>, _ unita: String, _ decimali: Int = 0, _ scrivi: @escaping (Double) -> Void) -> some View {
        let v = Binding<Double>(get: { min(limiti.upperBound, max(limiti.lowerBound, valore)) }, set: { scrivi(($0 * 10).rounded() / 10) })
        return Stepper(value: v, in: limiti, step: salto) {
            HStack {
                Text(nome).font(.subheadline)
                Spacer(minLength: 8)
                Text("\(Formati.numero(valore, decimali: decimali)) \(unita)").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func scelta(_ nome: String, _ valore: String, _ voci: [PonteLife.ProfiloPasti.Scelta], _ scrivi: @escaping (String) -> Void) -> some View {
        HStack {
            Text(nome).font(.subheadline)
            Spacer(minLength: 8)
            Picker(nome, selection: Binding(get: { valore }, set: { scrivi($0) })) { ForEach(voci) { Text($0.nome).tag($0.id) } }.labelsHidden()
        }
    }
}

/// Sette giorni per cinque pasti: dove si mangia di solito.
private struct GrigliaTipo: View {
    let p: PonteLife.ProfiloPasti
    private let giorni = ["L", "M", "M", "G", "V", "S", "D"]

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.clear.frame(width: 74, height: 1)
                ForEach(0..<7, id: \.self) { Text(giorni[$0]).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity) }
            }
            ForEach(p.fasce) { f in
                GridRow {
                    Text(f.nome).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 74, alignment: .leading)
                    ForEach(0..<7, id: \.self) { i in casella(i, f) }
                }
            }
        }
        .padding(16).scheda()
    }

    private func casella(_ i: Int, _ f: PonteLife.ProfiloPasti.Scelta) -> some View {
        let r = p.tipo.indices.contains(i) ? p.tipo[i][f.id] ?? "casa" : "casa"
        let tinta: Color = r == "casa" ? .verde : r == "fuori" ? .ambra : .secondary
        return Button { tocco(); PonteLife.gira(giorno: i, fascia: f.id) } label: {
            Image(systemName: r == "casa" ? "house.fill" : r == "fuori" ? "bag.fill" : "minus").font(.caption2.weight(.semibold)).foregroundStyle(tinta)
                .frame(maxWidth: .infinity).frame(height: 32).background(tinta.opacity(r == "salto" ? 0.08 : 0.17), in: .rect(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(f.nome), \(giorni[i]), \(r == "casa" ? "a casa" : r == "fuori" ? "fuori" : "saltato")")
    }
}

/// Quanto vale un pasto fuori casa, quando non si segna che cos'era.
private struct StimeFuori: View {
    let p: PonteLife.ProfiloPasti
    @State private var aperta: String?
    @State private var m = PonteLife.Macro()

    var body: some View {
        let usate = p.fasce.filter { f in p.tipo.contains { $0[f.id] == "fuori" } }
        if !usate.isEmpty {
            Sezione(titolo: "Quanto vale un pasto fuori") {
                Elenco {
                    ForEach(usate) { f in
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                tocco()
                                m = p.fuori[f.id] ?? PonteLife.Macro()
                                withAnimation(.snappy) { aperta = aperta == f.id ? nil : f.id }
                            } label: {
                                HStack {
                                    Text(f.nome).font(.subheadline)
                                    Spacer(minLength: 8)
                                    Text("\((p.fuori[f.id] ?? PonteLife.Macro()).kcalTesto) kcal").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            if aperta == f.id {
                                CampiMacro(m: $m)
                                Button("Salva") { PonteLife.stimaFuori(f.id, m); toccoRiuscito(); withAnimation { aperta = nil } }.font(.footnote.weight(.semibold)).buttonStyle(.glass)
                            }
                        }
                    }
                }
            }
        }
    }
}
