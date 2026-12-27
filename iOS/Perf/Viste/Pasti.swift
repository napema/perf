import LifeModuli
import SwiftUI

/// Il pasto che si sta toccando: il giorno e la fascia.
struct PastoScelto: Identifiable, Hashable {
    var giorno: String
    var fascia: PonteLife.Fascia
    var id: String { giorno + fascia.id }
}

/// Pasti: quanto ti serve oggi, che cosa mangi, e la settimana. Il menu conta da solo: si segna solo quello che cambia.
struct VistaPasti: View {
    @State private var scelto: PastoScelto?
    @State private var mangiato = false
    @State private var idee = false
    @State private var pianifica: GiorniMenu?

    var body: some View {
        let f = Moduli.s.pasti
        Pagina(colori: [.corallo]) {
            if let f {
                Bersaglio(g: f.oggi, finoraAlle: Date())
                SchedaClaude(pagina: .pasti)
                if f.daPianificare { invito }
                MenuGiorno(g: f.oggi, evidenzia: true) { scelto = PastoScelto(giorno: f.oggi.data, fascia: $0) }
                azioni
                if !prossimi(f.consigli).isEmpty { ordine(prossimi(f.consigli)) }
                resto(f)
            } else if Rete.s.connesso {
                Vetro { HStack(spacing: 12) { ProgressView(); Text("Preparo i pasti.").font(.subheadline) } }
            } else {
                Vetro {
                    Intestazione(oggetto: .natura, titolo: "I tuoi pasti di Life")
                    NavigationLink { Accesso() } label: { Text("Collega Life").fontWeight(.semibold).frame(maxWidth: .infinity).frame(height: 34) }.buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Pasti")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            if f != nil {
                ToolbarItem(placement: .topBarTrailing) { Button("Ho mangiato", systemImage: "plus") { tocco(); mangiato = true } }
            }
        }
        .sheet(item: $scelto) { FoglioPasto(scelto: $0) }
        .sheet(isPresented: $mangiato) { NavigationStack { FoglioMangiato(giorno: Formati.iso(Date()), fascia: nil, alPosto: false) } }
        .sheet(isPresented: $idee) { NavigationStack { FoglioIdee(giorno: Formati.iso(Date()), fascia: nil) } }
        .fullScreenCover(item: $pianifica) { Pianifica(giorni: $0.giorni) }
    }

    private var invito: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.plus").font(.title3.weight(.semibold)).foregroundStyle(Color.ambra)
            Text("La settimana prossima è da pianificare").font(.subheadline.weight(.semibold)).lineLimit(2)
            Spacer(minLength: 4)
            Button("Pianifica") { tocco(); pianifica = GiorniMenu(giorni: PonteLife.settimanaPasti(1)?.giorni.map(\.data) ?? []) }.font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent)
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 12)
        .scheda(tinta: .ambra)
    }

    private var azioni: some View {
        HStack(spacing: 10) {
            tasto("Ho mangiato altro", "square.and.pencil") { mangiato = true }
            tasto("Che cosa mangio?", "sparkles") { idee = true }
        }
    }

    private func tasto(_ nome: String, _ simbolo: String, _ azione: @escaping () -> Void) -> some View {
        Button { tocco(); azione() } label: {
            Label(nome, systemImage: simbolo).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: .infinity).frame(height: 34)
        }
        .buttonStyle(.glass)
    }

    private func prossimi(_ c: [PonteLife.Consiglio]) -> [PonteLife.Consiglio] {
        let adesso = Formati.ora(Date())
        return Array(c.filter { $0.ora >= adesso }.prefix(3))
    }

    private func ordine(_ c: [PonteLife.Consiglio]) -> some View {
        Sezione(titolo: "Più tardi") {
            Elenco(rientro: 66) {
                ForEach(c) { x in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(x.ora).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .leading)
                        Text(x.testo).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func resto(_ f: PonteLife.FotoPasti) -> some View {
        Sezione(titolo: "Il quadro") {
            Elenco(rientro: 62) {
                NavigationLink { PaginaSettimanaPasti() } label: { RigaPorta(simbolo: "calendar", tinta: .corallo, titolo: "La settimana", sotto: "Che cosa mangi ogni giorno") }
                NavigationLink { PaginaPeso() } label: { RigaPorta(simbolo: "scalemass.fill", tinta: .lilla, titolo: "Peso", sotto: f.peso.correzione == nil ? "Media della settimana" : "C'è una correzione da guardare", coda: f.peso.media.map { "\(Formati.numero($0, decimali: 1)) kg" }) }
                NavigationLink { PaginaCibi() } label: { RigaPorta(simbolo: "refrigerator.fill", tinta: .verde, titolo: "I tuoi cibi", sotto: "Quelli da cui nasce il menu") }
                NavigationLink { PaginaProfiloPasti() } label: { RigaPorta(simbolo: "target", tinta: .ambra, titolo: "Obiettivi", sotto: "Calorie e settimana tipo", coda: "\(f.oggi.bersaglio.kcalTesto) kcal") }
            }
        }
    }
}

/// Quanto serve oggi e quanto è già entrato, contando il menu fino a quest'ora.
struct Bersaglio: View {
    let g: PonteLife.GiornoPasti
    /// Solo per oggi: gli altri giorni si guardano interi.
    var finoraAlle: Date?

    private var finora: PonteLife.Macro {
        guard let finoraAlle else { return g.totale }
        let ora = Formati.ora(finoraAlle)
        let pasti = g.fasce.filter { $0.ora <= ora }.reduce(PonteLife.Macro()) { $0 + $1.macro }
        return g.extra.filter { $0.ora <= ora }.reduce(pasti) { $0 + $1.macro }
    }

    var body: some View {
        let m = finora, b = g.bersaglio, resta = b.kcal - m.kcal
        let quota = b.kcal > 0 ? m.kcal / b.kcal : 0, previsto = b.kcal > 0 ? min(1, g.totale.kcal / b.kcal) : 0
        Vetro(spazio: 18) {
            HStack(spacing: 20) {
                Anello(valore: quota, colore: quota > 1.05 ? .ambra : .corallo, misura: 112, spessore: 11, fascia: previsto > min(1, quota) ? min(1, quota)...previsto : nil) {
                    VStack(spacing: 0) {
                        Text(m.kcalTesto).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit().contentTransition(.numericText())
                        Text("di \(b.kcalTesto)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    if !g.tipo.isEmpty {
                        Text(g.tipo).font(.caption.weight(.semibold)).foregroundStyle(Color.esa(g.colore))
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Color.esa(g.colore).opacity(0.17), in: .capsule)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Formati.numero(abs(resta))) kcal").font(.title3.weight(.semibold)).fontDesign(.rounded).monospacedDigit()
                        Text(resta >= 0 ? finoraAlle == nil ? "ancora da riempire" : "restano per oggi" : "oltre il bersaglio").font(.caption).foregroundStyle(.secondary)
                    }
                    if let s = g.sedute.first { Text([s.titolo, s.ora].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                }
                Spacer(minLength: 0)
            }
            BarreMacro(macro: m, bersaglio: b)
            if g.incerte > 0 { Text(g.incerte == 1 ? "Una fascia è da scegliere: il totale è parziale." : "\(g.incerte) fasce sono da scegliere: il totale è parziale.").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// Le cinque fasce di un giorno e quello che si è aggiunto.
struct MenuGiorno: View {
    let g: PonteLife.GiornoPasti
    var evidenzia = false
    let apri: (PonteLife.Fascia) -> Void

    var body: some View {
        let adesso = evidenzia ? prossima : nil
        Sezione(titolo: "Menu", nota: "\(g.totale.kcalTesto) kcal") {
            Elenco(rientro: 62) {
                ForEach(g.fasce.filter { $0.stato != .nonPrevisto }) { f in
                    Button { tocco(); apri(f) } label: { riga(f, adesso: f.id == adesso) }
                }
                ForEach(g.extra) { x in
                    HStack(spacing: 12) {
                        Image(systemName: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).frame(width: 34, height: 34).background(Color.primary.opacity(0.08), in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.nome).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(["In più", x.ora].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        Text(x.macro.kcalTesto).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        Button("Togli \(x.nome)", systemImage: "xmark.circle.fill") { tocco(); withAnimation { PonteLife.eliminaExtra(x.id) } }.labelStyle(.iconOnly).foregroundStyle(.tertiary)
                    }
                }
            }
            let fuori = g.fasce.filter { $0.stato == .nonPrevisto }
            if !fuori.isEmpty {
                HStack(spacing: 8) {
                    ForEach(fuori) { f in
                        Button("Aggiungi \(f.nome.lowercased())", systemImage: "plus") { tocco(); apri(f) }.font(.footnote.weight(.medium)).buttonStyle(.glass)
                    }
                }
            }
        }
    }

    /// La fascia di adesso: la prima che non è passata da più di un'ora.
    private var prossima: String? {
        let limite = Formati.ora(Date().addingTimeInterval(-3600))
        guard Calendar.current.isDateInToday(Date().addingTimeInterval(-3600)) else { return g.fasce.first?.id }
        return g.fasce.first { $0.ora >= limite && $0.stato != .nonPrevisto && $0.stato != .saltato }?.id
    }

    private func riga(_ f: PonteLife.Fascia, adesso: Bool) -> some View {
        let vuota = f.stato == .daScegliere || f.stato == .saltato
        return HStack(spacing: 12) {
            Image(systemName: simboloFascia(f.id)).font(.subheadline.weight(.semibold)).foregroundStyle(adesso ? Color.corallo : .secondary)
                .frame(width: 34, height: 34).background(adesso ? Color.corallo.opacity(0.17) : Color.primary.opacity(0.08), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("\(f.nome), \(f.ora)").monospacedDigit().foregroundStyle(.secondary)
                    if adesso { Text("Prossimo").foregroundStyle(Color.corallo) } else if f.stato == .cambiato { Text("Cambiato").foregroundStyle(Color.ambra) }
                }
                .font(.caption.weight(.medium))
                Text(f.cosa).font(.subheadline.weight(.semibold)).foregroundStyle(vuota ? Color.secondary : .primary).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 6)
            if f.macro.kcal > 0 { Text(f.macro.kcalTesto).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary) }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Un pasto toccato: che cosa c'è, e che cosa se ne può fare. Tutto resta dentro lo stesso foglio.
struct FoglioPasto: View {
    let scelto: PastoScelto
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        let f = scelto.fascia, g = scelto.giorno, futuro = g > Formati.iso(Date())
        NavigationStack {
            Pagina(colori: [.corallo]) {
                Vetro(spazio: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(nomeGiorno(g)), \(f.ora)").font(.footnote.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
                        Text(f.cosa).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    }
                    if f.macro.kcal > 0 {
                        HStack {
                            Dato(nome: "Calorie", valore: f.macro.kcalTesto)
                            Dato(nome: "Proteine", valore: Formati.numero(f.macro.p), unita: "g")
                            Dato(nome: "Carboidrati", valore: Formati.numero(f.macro.c), unita: "g")
                            Dato(nome: "Grassi", valore: Formati.numero(f.macro.g), unita: "g")
                        }
                    }
                }
                Elenco(rientro: 62) {
                    if f.stato == .cambiato || f.stato == .saltato {
                        Button { fai { PonteLife.ripristina(g, f.id) } } label: { RigaPorta(simbolo: "arrow.uturn.backward", tinta: .verde, titolo: "Torna al menu", freccia: false) }
                    }
                    if f.aCasa { NavigationLink { FoglioMenu(giorno: g, fascia: f) } label: { RigaPorta(simbolo: "slider.horizontal.3", tinta: .corallo, titolo: "Cambia il menu") } }
                    if !futuro { NavigationLink { FoglioMangiato(giorno: g, fascia: f.id, alPosto: f.stato != .nonPrevisto) } label: { RigaPorta(simbolo: "square.and.pencil", tinta: .ambra, titolo: "Ho mangiato altro") } }
                    NavigationLink { FoglioIdee(giorno: g, fascia: f) } label: { RigaPorta(simbolo: "sparkles", tinta: .corallo, titolo: "Chiedi un'idea a Claude") }
                    if f.stato != .saltato, f.stato != .nonPrevisto {
                        Button { fai { PonteLife.salta(g, f.id) } } label: { RigaPorta(simbolo: "forward.fill", tinta: .secondary, titolo: futuro ? "Lo salto" : "L'ho saltato", freccia: false) }
                    }
                }
            }
            .navigationTitle(f.nome)
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
            .environment(\.chiudiPasto, { chiudi() })
        }
        .presentationDetents([.medium, .large])
    }

    private func fai(_ azione: () -> Void) {
        azione()
        toccoRiuscito()
        chiudi()
    }
}

extension EnvironmentValues {
    /// Chiude tutto il foglio del pasto, anche da una pagina interna.
    @Entry var chiudiPasto: (() -> Void)?
}

/// Il menu di una fascia, componendo il piatto.
struct FoglioMenu: View {
    let giorno: String
    let fascia: PonteLife.Fascia
    @State private var scelti: [String] = []
    @State private var letto = false
    @Environment(\.chiudiPasto) private var chiudiPasto

    var body: some View {
        let totale = scelti.compactMap { PonteLife.cibo($0)?.macro }.reduce(PonteLife.Macro()) { $0 + $1 }
        Pagina(colori: [.corallo]) { SceltaCibi(scelti: $scelti, fascia: fascia.id) }
            .safeAreaInset(edge: .bottom) {
                PulsantePieno(testo: scelti.isEmpty ? "Lascia vuoto" : "Salva, \(totale.kcalTesto) kcal", simbolo: "checkmark") {
                    PonteLife.ripristina(giorno, fascia.id)
                    PonteLife.scegli(giorno, fascia.id, scelti)
                    toccoRiuscito()
                    chiudiPasto?()
                }
                .padding(.horizontal, 16).padding(.bottom, 8)
            }
            .navigationTitle(fascia.nome)
            .navigationSubtitle(totale.kcal > 0 ? totale.breve : "Tocca quello che c'è nel piatto")
            .toolbarTitleDisplayMode(.inline)
            .onAppear {
                guard !letto else { return }
                letto = true
                scelti = PonteLife.menu(giorno, fascia.id)
            }
    }
}

/// Quello che si è mangiato davvero: a parole, da quello che torna spesso, o con i numeri.
struct FoglioMangiato: View {
    let giorno: String
    /// Nil: si sceglie qui, partendo da quella dell'ora di adesso.
    let fascia: String?
    @State var alPosto: Bool
    @State private var attiva = ""
    @State private var testo = ""
    @State private var scelti: [PonteLife.Cibo] = []
    @State private var soliti: [PonteLife.Cibo] = []
    @State private var nota = ""
    @State private var errore: String?
    @State private var lavoro: Task<Void, Never>?
    @FocusState private var scrive: Bool
    @Environment(\.dismiss) private var chiudi
    @Environment(\.chiudiPasto) private var chiudiPasto

    var body: some View {
        let g = PonteLife.pasti(giorno: giorno)
        let totale = scelti.reduce(PonteLife.Macro()) { $0 + $1.macro }
        Pagina(colori: [.corallo]) {
            if fascia == nil, let g {
                Picker("Pasto", selection: $attiva) { ForEach(g.fasce) { Text($0.nome).tag($0.id) } }.pickerStyle(.segmented)
            }
            Picker("Come conta", selection: $alPosto) {
                Text("In più").tag(false)
                Text("Al posto del menu").tag(true)
            }
            .pickerStyle(.segmented)
            campo
            if lavoro != nil { AttesaClaude(testo: "Claude sta stimando") { lavoro?.cancel(); lavoro = nil } }
            if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
            if !scelti.isEmpty {
                Sezione(titolo: "Quello che segno", nota: totale.breve) {
                    Elenco {
                        ForEach(scelti, id: \.nome) { c in
                            Button { tocco(); withAnimation { scelti.removeAll { $0 == c } } } label: { RigaCibo(cibo: c, simbolo: "xmark.circle.fill") }
                        }
                    }
                    if !nota.isEmpty { Text(nota).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4) }
                }
            }
            let altri = soliti.filter { s in !scelti.contains { $0.nome == s.nome } }
            if !altri.isEmpty {
                Sezione(titolo: "Di solito") {
                    Elenco { ForEach(altri.prefix(8), id: \.nome) { c in Button { tocco(); withAnimation { scelti.append(c) } } label: { RigaCibo(cibo: c, simbolo: "plus.circle.fill", tinta: .corallo) } } }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !scelti.isEmpty {
                PulsantePieno(testo: "Segna \(totale.kcalTesto) kcal", simbolo: "checkmark", azione: segna).padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
        .navigationTitle("Ho mangiato")
        .navigationSubtitle(nomeGiorno(giorno))
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if chiudiPasto == nil { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
        }
        .onAppear { if attiva.isEmpty { attiva = fascia ?? vicina(g) } }
        .task(id: attiva) { if !attiva.isEmpty { soliti = PonteLife.proposte(fascia: attiva) } }
        .onDisappear { lavoro?.cancel() }
    }

    private var campo: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Per esempio: un piatto di pasta al pesto e una mela", text: $testo, axis: .vertical).lineLimit(2...5).focused($scrive)
            HStack {
                Button(Lavori.s.disponibile ? "Stima con Claude" : "Aggiungi", systemImage: Lavori.s.disponibile ? "sparkles" : "plus") { stima() }
                    .font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent)
                    .disabled(testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || lavoro != nil)
                Spacer(minLength: 8)
                if !Lavori.s.disponibile { Text("Scrivi anche le calorie: panino 300 kcal 18p").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(16).scheda()
    }

    private func vicina(_ g: PonteLife.GiornoPasti?) -> String {
        func minuti(_ t: String) -> Int { let p = t.split(separator: ":").compactMap { Int($0) }; return p.count == 2 ? p[0] * 60 + p[1] : 0 }
        let ora = minuti(Formati.ora(Date()))
        return g?.fasce.min { abs(minuti($0.ora) - ora) < abs(minuti($1.ora) - ora) }?.id ?? "pranzo"
    }

    private func stima() {
        tocco()
        scrive = false
        errore = nil
        let detto = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        // Se i numeri li ha già scritti lui non serve stimare niente.
        if let c = PonteLife.leggi(detto) { return aggiungi([c], "") }
        guard Lavori.s.disponibile else { return errore = "Mancano le calorie: senza, il conto della giornata sarebbe sbagliato." }
        lavoro = Task {
            let e = await Lavori.s.chiedi(.stima, ["testo": .str(detto), "fascia": .str(attiva)])
            guard !Task.isCancelled else { return }
            lavoro = nil
            switch e {
            case .stima(let cibi, let nota): aggiungi(cibi, nota)
            case .errore(let t): errore = t
            default: errore = "Risposta non riconosciuta."
            }
        }
    }

    private func aggiungi(_ cibi: [PonteLife.Cibo], _ nuova: String) {
        withAnimation { scelti += cibi.filter { c in !scelti.contains { $0.nome == c.nome } } }
        (testo, nota) = ("", nuova)
        toccoRiuscito()
    }

    private func segna() {
        let oggi = Calendar.current.isDateInToday(Formati.daISO(giorno) ?? Date())
        let ora = oggi && fascia == nil ? Formati.ora(Date()) : PonteLife.pasti(giorno: giorno)?.fasce.first { $0.id == attiva }?.ora ?? ""
        PonteLife.segna(scelti, giorno: giorno, fascia: attiva, alPosto: alPosto, ora: ora)
        toccoRiuscito()
        if let chiudiPasto { chiudiPasto() } else { chiudi() }
    }
}

/// Tre idee di Claude per un pasto, sui bersagli che restano oggi.
struct FoglioIdee: View {
    let giorno: String
    let fascia: PonteLife.Fascia?
    @State private var voglia = ""
    @State private var idee: [Lavori.Idea] = []
    @State private var errore: String?
    @State private var lavoro: Task<Void, Never>?
    @FocusState private var scrive: Bool
    @Environment(\.dismiss) private var chiudi
    @Environment(\.chiudiPasto) private var chiudiPasto

    private var pasto: PonteLife.Fascia? {
        if let fascia { return fascia }
        let ora = Formati.ora(Date())
        let fasce = PonteLife.pasti(giorno: giorno)?.fasce ?? []
        return fasce.first { $0.ora >= ora } ?? fasce.last
    }

    var body: some View {
        let p = pasto
        Pagina(colori: [.corallo]) {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Hai voglia di qualcosa? Che cosa c'è in frigo?", text: $voglia, axis: .vertical).lineLimit(1...4).focused($scrive)
                Button(idee.isEmpty ? "Dammi tre idee" : "Altre tre idee", systemImage: "sparkles") { chiedi() }
                    .font(.subheadline.weight(.semibold)).buttonStyle(.glassProminent).disabled(lavoro != nil || !Lavori.s.disponibile)
            }
            .padding(16).scheda()
            if !Lavori.s.disponibile { Text(Rete.s.connesso ? "Il server di Claude è spento." : "Prima collega Life dal profilo.").font(.footnote).foregroundStyle(.secondary) }
            if lavoro != nil { AttesaClaude(testo: "Guardo che cosa ti serve oggi") { lavoro?.cancel(); lavoro = nil } }
            if let errore { Label(errore, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(Color.ambra) }
            ForEach(idee) { i in scheda(i, p) }
        }
        .navigationTitle("Che cosa mangio?")
        .navigationSubtitle(p.map { "\($0.nome), \(nomeGiorno(giorno).lowercased())" } ?? "")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if chiudiPasto == nil { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } }
        }
        .onDisappear { lavoro?.cancel() }
    }

    private func scheda(_ i: Lavori.Idea, _ p: PonteLife.Fascia?) -> some View {
        Vetro {
            HStack(alignment: .firstTextBaseline) {
                Text(i.nome).font(.headline)
                Spacer(minLength: 8)
                Text("\(i.macro.kcalTesto) kcal").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(i.perche).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(i.cibi, id: \.nome) { c in
                HStack {
                    Text(c.nome).font(.subheadline)
                    Spacer(minLength: 8)
                    Text(c.porzione).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let p {
                Button("Mangio questo", systemImage: "checkmark") {
                    PonteLife.segna(i.cibi, giorno: giorno, fascia: p.id, alPosto: true, ora: p.ora)
                    toccoRiuscito()
                    if let chiudiPasto { chiudiPasto() } else { chiudi() }
                }
                .font(.subheadline.weight(.semibold)).buttonStyle(.glass)
            }
        }
    }

    private func chiedi() {
        tocco()
        scrive = false
        errore = nil
        let f = pasto
        lavoro = Task {
            let e = await Lavori.s.chiedi(.idee, ["testo": .str(voglia), "fascia": .str(f?.nome ?? ""), "data": .str(giorno)])
            guard !Task.isCancelled else { return }
            lavoro = nil
            switch e {
            case .idee(let nuove): withAnimation { idee = nuove }
            case .errore(let t): errore = t
            default: errore = "Risposta non riconosciuta."
            }
        }
    }
}
