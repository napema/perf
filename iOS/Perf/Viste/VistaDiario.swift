import SwiftUI

struct VistaDiario: View {
    @Environment(\.dismiss) private var chiudi
    @State private var giorno = Calendar.current.startOfDay(for: Date())
    @State private var pagina: Int
    @State private var nuova = false
    private var d: Diario { .s }

    init(iniziale: Int = 0) {
        _pagina = State(initialValue: iniziale)
    }

    var body: some View {
        Pagina(colori: [.verde, .lilla, .azzurro]) {
            Picker("Vista", selection: $pagina) {
                Text("Oggi").tag(0)
                Text("Effetti").tag(1)
            }
            .pickerStyle(.segmented)
            SchedaClaude(pagina: .diario)
            if pagina == 0 { compila } else { Effetti() }
        }
        .navigationTitle("Diario")
        .navigationSubtitle(pagina == 0 ? Formati.giorno(giorno) : "Che cosa cambia il giorno dopo")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if pagina == 0 {
                    Button("Giorno prima", systemImage: "chevron.left") { sposta(-1) }
                    Button("Giorno dopo", systemImage: "chevron.right") { sposta(1) }.disabled(Calendar.current.isDateInToday(giorno))
                }
                Menu("Altro", systemImage: "ellipsis") {
                    Button("Copia da ieri", systemImage: "doc.on.doc") { d.copiaIeri(giorno) }
                    Button("Nuova abitudine", systemImage: "plus") { nuova = true }
                    Button("Rimetti le voci di partenza", systemImage: "arrow.counterclockwise") { d.ripristina() }
                }
            }
        }
        .refreshable { await LifeDati.s.aggiorna(subito: true) }
        .task { await LifeDati.s.aggiorna(subito: true) }
        .sheet(isPresented: $nuova) { NuovaVoce().presentationDetents([.large]) }
    }

    private func sposta(_ n: Int) {
        tocco()
        if let x = Calendar.current.date(byAdding: .day, value: n, to: giorno), x <= Date() { withAnimation { giorno = x } }
    }

    @ViewBuilder private var compila: some View {
        SchedaNoTelefono(giorno: giorno)
        ForEach(Voce.Momento.allCases, id: \.self) { mom in
            let voci = d.visibili.filter { $0.momento == mom }
            if !voci.isEmpty {
                Sezione(titolo: mom.nome) {
                    Vetro(spazio: 14) {
                        ForEach(voci) { v in
                            RigaVoce(voce: v, giorno: giorno)
                                .contextMenu { Button("Togli dal diario", systemImage: "trash", role: .destructive) { withAnimation { d.togli(v.id) } } }
                        }
                    }
                }
            }
        }
        let fatte = LifeDati.s.abitudini[Formati.iso(giorno)] ?? []
        if !LifeDati.s.elencoAbitudini.isEmpty {
            Sezione(titolo: "Da Life", nota: "sincronizzate") {
                Elenco(rientro: 56) {
                    ForEach(LifeDati.s.elencoAbitudini) { a in
                        let ok = fatte.contains(a.id)
                        HStack(spacing: 12) {
                            Group {
                                if let em = a.emoji, !em.isEmpty {
                                    Text(em).font(.footnote)
                                } else {
                                    Image(systemName: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(ok ? Color.verde : .lilla)
                                }
                            }
                            .frame(width: 28, height: 28)
                            .background((ok ? Color.verde : Color.lilla).opacity(0.14), in: .circle)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.nome).font(.subheadline.weight(.medium))
                                if let g = a.gruppo { Text(g).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(ok ? Color.verde : .secondary.opacity(0.5))
                        }
                    }
                }
            }
        }
        Button {
            tocco()
            nuova = true
        } label: {
            HStack {
                Label("Nuova abitudine", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.verde)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .contentShape(Rectangle())
            .scheda(viva: true)
        }
        .buttonStyle(.plain)
    }
}

struct RigaVoce: View {
    let voce: Voce
    let giorno: Date
    private var d: Diario { .s }

    var body: some View {
        let v = d.valore(voce.id, giorno)
        HStack(spacing: 12) {
            Image(systemName: voce.simbolo).font(.footnote.weight(.semibold)).foregroundStyle(v == nil ? Color.secondary : .verde)
                .frame(width: 32, height: 32).background((v == nil ? Color.secondary : .verde).opacity(0.14), in: .circle)
            Text(voce.nome).font(.subheadline).lineLimit(2)
            Spacer(minLength: 6)
            switch voce.tipo {
            case .siNo:
                HStack(spacing: 6) {
                    scelta("No", attiva: v == 0, colore: .arancio) { d.segna(voce.id, v == 0 ? nil : 0, giorno) }
                    scelta("Sì", attiva: (v ?? 0) > 0, colore: .verde) { d.segna(voce.id, (v ?? 0) > 0 ? nil : 1, giorno) }
                }
            case .quantita:
                HStack(spacing: 8) {
                    tondo("minus", "Meno") {
                        let n = (v ?? 0) - voce.passo
                        d.segna(voce.id, n < 0 ? nil : n, giorno)
                    }
                    Text(v.map { "\(Formati.numero($0)) \(voce.unita)" } ?? "-").font(.subheadline.weight(.semibold)).monospacedDigit().frame(minWidth: 62).lineLimit(1).minimumScaleFactor(0.7)
                    tondo("plus", "Più") { d.aggiungi(voce.id, voce.passo, giorno) }
                }
            case .scala:
                HStack(spacing: 5) {
                    ForEach(1...5, id: \.self) { n in
                        Button {
                            tocco()
                            d.segna(voce.id, v == Double(n) ? nil : Double(n), giorno)
                        } label: {
                            Circle().fill(Double(n) <= (v ?? 0) ? Color.verde : Color.primary.opacity(0.10)).frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(voce.nome) \(n) su 5")
                    }
                }
            }
        }
    }

    private func scelta(_ testo: String, attiva: Bool, colore: Color, _ azione: @escaping () -> Void) -> some View {
        Button {
            tocco()
            azione()
        } label: {
            Text(testo).font(.footnote.weight(.semibold)).frame(width: 44, height: 32)
                .foregroundStyle(attiva ? Color.white : .primary)
                .background(attiva ? colore : Color.primary.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(attiva ? .isSelected : [])
    }

    private func tondo(_ simbolo: String, _ nome: String, _ azione: @escaping () -> Void) -> some View {
        Button {
            tocco()
            azione()
        } label: {
            Image(systemName: simbolo).font(.footnote.weight(.bold)).frame(width: 32, height: 32).background(Color.primary.opacity(0.08), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(nome) \(voce.nome)")
    }
}

private struct NuovaVoce: View {
    @Environment(\.dismiss) private var chiudi
    @State private var nome = ""
    @State private var momento = Voce.Momento.giorno
    @State private var simbolo = "pills.fill"
    @State private var tipo = Voce.Tipo.siNo
    @State private var unita = ""
    @State private var passo = 1.0
    @State private var soglia = 1.0

    private static let icone = [
        "pills.fill", "snowflake", "flame.fill", "figure.mind.and.body",
        "figure.cooldown", "cup.and.saucer.fill", "drop.fill", "leaf.fill",
        "sun.max.fill", "moon.fill", "bed.double.fill", "heart.fill",
        "brain.head.profile", "bolt.fill", "wind", "fork.knife",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Nome e momento") {
                    TextField("Per esempio Sauna, Magnesio, Doccia fredda", text: $nome)
                    Picker("Quando", selection: $momento) {
                        ForEach(Voce.Momento.allCases, id: \.self) { Text($0.nome).tag($0) }
                    }
                }
                Section("Icona") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(Self.icone, id: \.self) { icona in
                            let scelta = simbolo == icona
                            Button {
                                tocco()
                                simbolo = icona
                            } label: {
                                Image(systemName: icona)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(scelta ? Color.white : .primary)
                                    .frame(width: 48, height: 48)
                                    .background(scelta ? Color.verde : Color.primary.opacity(0.08), in: .circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(scelta ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section("Come la segni") {
                    Picker("Tipo", selection: $tipo) {
                        Text("Sì / No").tag(Voce.Tipo.siNo)
                        Text("Quantità").tag(Voce.Tipo.quantita)
                        Text("Scala").tag(Voce.Tipo.scala)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: tipo) { _, nuovo in
                        if nuovo == .scala { soglia = 4 } else { soglia = 1 }
                    }
                    if tipo == .quantita {
                        TextField("Unità (es. mg, min, capsule)", text: $unita)
                        Stepper("Passo: \(Formati.numero(passo, decimali: passo.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))", value: $passo, in: 0.5...500, step: 0.5)
                        Stepper("Conta come sì da: \(Formati.numero(soglia, decimali: soglia.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1))", value: $soglia, in: 0.5...5000, step: 0.5)
                    } else if tipo == .scala {
                        Stepper("Conta come sì da: \(Int(soglia)) su 5", value: $soglia, in: 2...5)
                    }
                }
            }
            .navigationTitle("Nuova abitudine")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") {
                        Diario.s.crea(
                            nome.trimmingCharacters(in: .whitespaces),
                            momento: momento,
                            simbolo: simbolo,
                            tipo: tipo,
                            unita: unita.trimmingCharacters(in: .whitespaces),
                            passo: passo,
                            soglia: soglia
                        )
                        chiudi()
                    }
                    .disabled(nome.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// La sera letta da sola: com'è andata, le ultime sette, e la correzione a mano.
private struct SchedaNoTelefono: View {
    let giorno: Date
    @State private var guida = false

    private var u: UsoTelefono { .s }
    private var d: Diario { .s }

    var body: some View {
        let esito = u.esito(giornoSera: giorno, storico: Motore.s.storico)
        let manuale = d.valore(UsoTelefono.chiaveAuto, giorno)
        let tinta = Self.tinta(esito?.rispettata)
        Sezione(titolo: "Telefono prima di dormire") {
            Vetro(spazio: 14) {
                HStack(spacing: 12) {
                    Image(systemName: esito?.rispettata == false ? "iphone" : "iphone.slash").font(.footnote.weight(.semibold)).foregroundStyle(tinta)
                        .frame(width: 32, height: 32).background(tinta.opacity(0.14), in: .circle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(titolo(esito)).font(.subheadline.weight(.semibold)).lineLimit(2)
                        if let s = sotto(esito) { Text(s).font(.caption).foregroundStyle(.secondary).monospacedDigit().fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 6)
                    scelta("Usato", attiva: manuale == 0, colore: .arancio) { d.segna(UsoTelefono.chiaveAuto, manuale == 0 ? nil : 0, giorno) }
                    scelta("No", attiva: (manuale ?? 0) >= 1, colore: .verde) { d.segna(UsoTelefono.chiaveAuto, (manuale ?? 0) >= 1 ? nil : 1, giorno) }
                }
                let sere = u.ultime(7)
                if sere.count > 1 { ultime(sere) }
                Button {
                    tocco()
                    guida = true
                } label: {
                    HStack(spacing: 6) {
                        Circle().fill(coloreStato).frame(width: 7, height: 7)
                        Text(testoStato).font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $guida) { GuidaAutoTelefono().presentationDetents([.large]) }
    }

    static func tinta(_ rispettata: Bool?) -> Color { rispettata.map { $0 ? .verde : .arancio } ?? .secondary }

    private var coloreStato: Color {
        switch u.automazione {
        case .attiva: .verde
        case .ferma: .arancio
        case .mancante: .secondary
        }
    }

    private var testoStato: String {
        switch u.automazione {
        case .attiva: "Lo leggo da solo, \(u.finestraMinuti) minuti prima di dormire"
        case .ferma: "L'automazione è ferma da più di due giorni"
        case .mancante: "Fallo leggere da solo"
        }
    }

    private func titolo(_ e: UsoTelefono.Esito?) -> String {
        guard let e else { return Calendar.current.isDateInToday(giorno) ? "Si sa domattina" : "Non si sa" }
        guard let r = e.rispettata else { return "Non sono sicuro" }
        return r ? "Telefono lasciato in tempo" : "Telefono usato fino a tardi"
    }

    private func sotto(_ e: UsoTelefono.Esito?) -> String? {
        guard let e else { return nil }
        if e.manuale { return "L'hai segnato tu" }
        guard let uso = e.ultimoUso, let m = e.minutiPrima else { return nil }
        let quanto = m == 0 ? "a letto" : "\(m) min prima di dormire"
        return e.rispettata == nil ? "Ultimo segnale \(Formati.ora(uso)), poi non so" : "Ultimo uso \(Formati.ora(uso)), \(quanto)"
    }

    /// Le ultime sere in fila: quanti minuti fra l'ultimo uso e il sonno.
    private func ultime(_ sere: [UsoTelefono.Nota]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(sere) { x in
                    let manuale = Formati.daISO(x.giorno).flatMap { d.valore(UsoTelefono.chiaveAuto, $0) }
                    let r = u.rispettata(x.giorno, manuale: manuale), t = Self.tinta(r)
                    VStack(spacing: 4) {
                        Text(x.sera.minuti.map { $0 >= 120 ? "2h+" : "\($0)" } ?? "-").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(t)
                            .frame(width: 34, height: 34).background(t.opacity(0.14), in: .circle)
                        Text(Formati.daISO(x.giorno)?.formatted(.dateTime.weekday(.narrow).locale(Formati.it)) ?? "").font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(x.giorno): \(x.sera.minuti.map { "\($0) minuti" } ?? "non si sa")")
                }
            }
            Text("Minuti fra l'ultimo uso e il sonno").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func scelta(_ testo: String, attiva: Bool, colore: Color, _ azione: @escaping () -> Void) -> some View {
        Button {
            tocco()
            azione()
        } label: {
            Text(testo).font(.footnote.weight(.semibold)).padding(.horizontal, 11).frame(height: 32)
                .foregroundStyle(attiva ? Color.white : .primary)
                .background(attiva ? colore : Color.primary.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(attiva ? .isSelected : [])
    }
}

private struct GuidaAutoTelefono: View {
    @Environment(\.dismiss) private var chiudi
    @Environment(\.openURL) private var apriURL
    private var u: UsoTelefono { .s }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    switch u.automazione {
                    case .attiva: Label("Funziona: non devi fare altro", systemImage: "checkmark.circle.fill").foregroundStyle(Color.verde)
                    case .ferma: Label("Ferma: controlla che sia ancora accesa", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.arancio)
                    case .mancante: Label("Nessun segnale ancora", systemImage: "clock").foregroundStyle(.secondary)
                    }
                    if let q = u.ultimoSegnaleApp { LabeledContent("Ultimo segnale", value: "\(Formati.breve(q)), \(Formati.ora(q))") }
                }
                Section {
                    Picker("Minuti prima di dormire", selection: Binding(get: { u.finestraMinuti }, set: { u.finestraMinuti = $0 })) {
                        ForEach([20, 30, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: { Text("Quanto prima lo lasci") }
                Section {
                    if u.automazione == .attiva { DisclosureGroup("Come si crea") { passi } } else { passi }
                } header: { Text("Una sola automazione") }
                Section {
                    Text("iOS non dà il tempo di utilizzo alle app installate così. Perf mette insieme le tue app aperte e chiuse, quando apri Perf, e se il telefono era bloccato quando Salute l'ha svegliata. Se non basta, quella sera non conta.")
                        .font(.footnote).foregroundStyle(.secondary)
                } header: { Text("Come fa a saperlo") }
            }
            .navigationTitle("Telefono prima di dormire")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto") { chiudi() } } }
        }
    }

    @ViewBuilder private var passi: some View {
        passo(1, "In Comandi rapidi crea un'automazione di tipo App e scegli le app che usi la sera.")
        passo(2, "Spunta sia Viene aperta sia Viene chiusa, poi Esegui immediatamente.")
        passo(3, "Aggiungi l'azione Segna uso telefono di Perf. Momento lascialo vuoto.")
        Button("Apri Comandi rapidi", systemImage: "arrow.up.right.square") {
            tocco()
            if let url = URL(string: "shortcuts://") { apriURL(url) }
        }
    }

    private func passo(_ n: Int, _ testo: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.subheadline.weight(.bold)).foregroundStyle(Color.verde)
            Text(testo).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// L'icona di un'abitudine, uguale in Oggi e nel diario.
struct IconaAbitudine: View {
    let e: Effetto
    let tinta: Color
    var misura: CGFloat = 32

    var body: some View {
        Group {
            if let em = e.emoji, !em.isEmpty { Text(em) } else { Image(systemName: e.simbolo).fontWeight(.semibold).foregroundStyle(tinta) }
        }
        .font(.system(size: misura * 0.42))
        .frame(width: misura, height: misura).background(tinta.opacity(0.14), in: .circle)
        .accessibilityHidden(true)
    }
}

extension Effetto {
    var tinta: Color { positivo.map { $0 ? .verde : .corallo } ?? .secondary }
}

extension Effetto.Segnale {
    var tinta: Color { rilevante ? (benefico ? .verde : .corallo) : .secondary }
}

/// La barra che parte dal centro: a destra ti aiuta, a sinistra ti frena. Più va lontano, più conta.
struct BarraEffetto: View {
    /// Da -1 a 1.
    let quota: Double
    let tinta: Color
    var altezza: CGFloat = 8
    @State private var cresciuta = false
    @Environment(\.accessibilityReduceMotion) private var fermo

    var body: some View {
        GeometryReader { g in
            let meta = g.size.width / 2, sinistra = quota < 0
            let lunga = max(altezza, meta * min(1, abs(quota))) * (cresciuta || fermo ? 1 : 0)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08)).frame(height: altezza)
                Capsule()
                    .fill(LinearGradient(colors: [tinta.opacity(0.35), tinta], startPoint: sinistra ? .trailing : .leading, endPoint: sinistra ? .leading : .trailing))
                    .frame(width: lunga, height: altezza)
                    .offset(x: sinistra ? meta - lunga : meta)
                Capsule().fill(Color.primary.opacity(0.55)).frame(width: 2, height: altezza + 6).offset(x: meta - 1)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: altezza + 6)
        .onAppear { withAnimation(.spring(duration: 0.7)) { cresciuta = true } }
        .accessibilityHidden(true)
    }
}

/// Da che parte sta il bene, scritto una volta sola sopra le barre.
struct VersoBarre: View {
    var body: some View {
        HStack {
            HStack(spacing: 4) { Image(systemName: "arrow.left"); Text("Ti frena") }.foregroundStyle(Color.corallo)
            Spacer()
            HStack(spacing: 4) { Text("Ti aiuta"); Image(systemName: "arrow.right") }.foregroundStyle(Color.verde)
        }
        .font(.caption.weight(.semibold))
        .accessibilityHidden(true)
    }
}

/// Un'abitudine: nome, quanto sposta la misura più importante, e la barra.
struct RigaEffetto: View {
    let e: Effetto

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 11) {
                IconaAbitudine(e: e, tinta: e.tinta)
                Text(e.nome).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if e.chiaro, let p = e.principale {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(p.testoScarto).font(.headline).fontDesign(.rounded).monospacedDigit().foregroundStyle(e.tinta)
                        Text(p.minuscolo).font(.caption2).foregroundStyle(.secondary)
                    }
                    .lineLimit(1).fixedSize()
                } else {
                    Text("\(e.si) sì, \(e.no) no").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            BarraEffetto(quota: e.quota, tinta: e.tinta)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(e.nome)
        .accessibilityValue(e.chiaro ? "\(e.positivo == true ? "Ti aiuta" : "Ti frena"). \(e.principale.map { "\($0.nome) \($0.testoScarto)" } ?? "")" : "Può essere un caso")
    }
}

/// Che cosa cambia il giorno dopo: tutte le abitudini sullo stesso asse, da quella che aiuta di più a quella che frena di più.
private struct Effetti: View {
    @State private var scelto: Effetto?

    var body: some View {
        let tutti = Diario.s.effetti(Motore.s.storico)
        let pronti = tutti.filter(\.pronto).sorted { $0.quota > $1.quota }
        let chiari = pronti.filter(\.chiaro), dubbi = pronti.filter { !$0.chiaro }
        let altri = tutti.filter { !$0.pronto && ($0.si + $0.no > 0 || $0.id == UsoTelefono.chiaveAuto) }
        if !chiari.isEmpty {
            Sezione(titolo: "Il giorno dopo", nota: "ultimi 90 giorni") {
                Vetro(spazio: 20) {
                    VersoBarre()
                    ForEach(chiari) { tasto($0) }
                }
            }
        }
        if !dubbi.isEmpty {
            Sezione(titolo: "Può essere un caso") { Vetro(spazio: 20) { ForEach(dubbi) { tasto($0) } } }
        }
        if !altri.isEmpty {
            Sezione(titolo: "Mancano giorni", nota: "servono 5 sì e 5 no") {
                Elenco(rientro: 59) { ForEach(altri) { raccolta($0) } }
            }
        }
        if pronti.isEmpty && altri.isEmpty {
            Vetro { Text("Segna le abitudini in Oggi: con 5 sì e 5 no vedi che cosa cambiano il giorno dopo.").font(.subheadline).foregroundStyle(.secondary) }
        }
        Spiega(titolo: "Come si leggono", testo: "Confronto il giorno dopo un sì con il giorno dopo un no. Verde a destra: quella misura migliora. Rosso a sinistra: peggiora. Grigio: la differenza è troppo piccola per esserne sicuri. Resta un legame, non una prova: magari quei giorni avevano altro in comune.")
            .sheet(item: $scelto) { FoglioEffetto(e: $0).presentationDetents([.medium, .large]) }
    }

    private func tasto(_ e: Effetto) -> some View {
        Button { tocco(); scelto = e } label: { RigaEffetto(e: e) }.buttonStyle(.plain)
    }

    private func raccolta(_ e: Effetto) -> some View {
        HStack(spacing: 11) {
            IconaAbitudine(e: e, tinta: .secondary)
            Text(e.nome).font(.subheadline.weight(.medium)).lineLimit(2)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                pallini("Sì", e.si, .verde)
                pallini("No", e.no, .arancio)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(e.nome): \(min(e.si, Effetto.minimo)) sì e \(min(e.no, Effetto.minimo)) no su \(Effetto.minimo)")
    }

    private func pallini(_ nome: String, _ n: Int, _ colore: Color) -> some View {
        HStack(spacing: 4) {
            Text(nome).font(.caption2).foregroundStyle(.secondary)
            ForEach(0..<Effetto.minimo, id: \.self) { i in Circle().fill(i < n ? colore : Color.primary.opacity(0.12)).frame(width: 7, height: 7) }
        }
    }
}

/// Un'abitudine da vicino: il perché di Claude e ogni misura, con e senza.
private struct FoglioEffetto: View {
    let e: Effetto
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Pagina(colori: [e.chiaro ? e.tinta : .azzurro]) {
                HStack(spacing: 14) {
                    IconaAbitudine(e: e, tinta: e.tinta, misura: 50)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.nome).font(.title3.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                        Text(e.chiaro ? e.sintesi : "Può essere un caso").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let t = Letture.s.abitudine(e.id) {
                    Vetro {
                        HStack(alignment: .top, spacing: 11) {
                            SegnoClaude(misura: 24)
                            Text(t).font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                        }
                    }
                }
                Vetro(spazio: 18) {
                    VersoBarre()
                    ForEach(e.segnali) { misura($0) }
                }
                Text("\(e.si) giorni sì, \(e.no) no. In grigio quello che può essere un caso.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            .navigationTitle("Il giorno dopo")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } } }
        }
    }

    private func misura(_ s: Effetto.Segnale) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.nome).font(.subheadline.weight(.medium))
                    Text("Con \(Formati.numero(s.scarto.mediaSi, decimali: s.decimali)), senza \(Formati.numero(s.scarto.mediaNo, decimali: s.decimali))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(s.testoScarto).font(.headline).fontDesign(.rounded).foregroundStyle(s.tinta)
            }
            .monospacedDigit().lineLimit(1)
            BarraEffetto(quota: s.quota, tinta: s.tinta, altezza: 7)
        }
        .accessibilityElement(children: .combine)
    }
}
