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
        .navigationSubtitle(pagina == 0 ? Formati.giorno(giorno) : "Come le abitudini spostano i tuoi dati")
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
            let voci = d.voci.filter { $0.momento == mom }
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

private struct SchedaNoTelefono: View {
    let giorno: Date
    @State private var guida = false

    private var u: UsoTelefono { .s }
    private var d: Diario { .s }

    var body: some View {
        let esito = u.esito(giornoSera: giorno, storico: Motore.s.storico)
        let manuale = d.valore(UsoTelefono.chiaveAuto, giorno)
        let attiva = u.automazioneAttiva
        let tintaStato: Color = attiva ? .verde : .ambra

        Sezione(titolo: "Abitudine automatica") {
            Vetro(spazio: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "iphone.slash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tintaStato)
                        .frame(width: 34, height: 34)
                        .background(tintaStato.opacity(0.16), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No telefono prima di dormire")
                            .font(.subheadline.weight(.semibold))
                        Text("Finestra: \(u.finestraMinuti) min prima di coricarsi")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Text(attiva ? "Auto" : "Da attivare")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(tintaStato)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(tintaStato.opacity(0.14), in: .capsule)
                }

                if let esito {
                    let tintaEsito: Color = esito.rispettata ? .verde : .corallo
                    HStack(spacing: 8) {
                        Image(systemName: esito.rispettata ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(tintaEsito)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(esito.rispettata ? "Obiettivo rispettato" : "Telefono usato prima del sonno")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(tintaEsito)
                            if let uso = esito.ultimoUso, let m = esito.minutiPrima {
                                Text("Ultimo uso alle \(Formati.ora(uso)) (\(m) min prima delle \(Formati.ora(esito.oraLetto)))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } else {
                                Text("Letto alle \(Formati.ora(esito.oraLetto))\(esito.manuale ? " (scelto a mano)" : "")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(tintaEsito.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Text(attiva
                        ? "Appena arriva la notte da Salute, controllo in automatico gli ultimi \(u.finestraMinuti) min prima di dormire."
                        : "Attiva un'automazione silenziosa in Comandi rapidi: il mattino dopo Perf controlla da solo gli ultimi \(u.finestraMinuti) min prima del sonno.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    Button {
                        tocco()
                        guida = true
                    } label: {
                        Label(attiva ? "Impostazioni" : "Configura in 30s", systemImage: attiva ? "slider.horizontal.3" : "bolt.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    Spacer(minLength: 4)
                    tastoManuale("No", attivo: manuale == 0, colore: .corallo) {
                        d.segna(UsoTelefono.chiaveAuto, manuale == 0 ? nil : 0, giorno)
                    }
                    tastoManuale("Sì", attivo: (manuale ?? 0) >= 1, colore: .verde) {
                        d.segna(UsoTelefono.chiaveAuto, (manuale ?? 0) >= 1 ? nil : 1, giorno)
                    }
                }
            }
        }
        .sheet(isPresented: $guida) { GuidaAutoTelefono().presentationDetents([.large]) }
    }

    private func tastoManuale(_ testo: String, attivo: Bool, colore: Color, _ azione: @escaping () -> Void) -> some View {
        Button {
            tocco()
            azione()
        } label: {
            Text(testo)
                .font(.caption.weight(.semibold))
                .frame(width: 42, height: 30)
                .foregroundStyle(attivo ? Color.white : .primary)
                .background(attivo ? colore : Color.primary.opacity(0.08), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(attivo ? .isSelected : [])
    }
}

private struct GuidaAutoTelefono: View {
    @Environment(\.dismiss) private var chiudi
    @Environment(\.openURL) private var apriURL
    private var u: UsoTelefono { .s }

    var body: some View {
        NavigationStack {
            Form {
                Section("Stato sensore") {
                    if let ultimo = u.ultimoSegnaleApp {
                        Label("Automazione attiva", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Color.verde)
                        LabeledContent("Ultimo segnale", value: "\(Formati.breve(ultimo)), \(Formati.ora(ultimo))")
                    } else {
                        Label("In attesa del primo segnale", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(Color.ambra)
                        Text("Dopo aver creato l'automazione, apri una delle app scelte per vedere qui la conferma.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Picker("Minuti prima di dormire", selection: Binding(
                        get: { u.finestraMinuti },
                        set: { u.finestraMinuti = $0 }
                    )) {
                        Text("20 min").tag(20)
                        Text("30 min").tag(30)
                        Text("45 min").tag(45)
                        Text("60 min").tag(60)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Finestra di controllo")
                } footer: {
                    Text("Il mattino dopo, Perf legge l'ora reale in cui ti sei coricato e controlla se hai usato il telefono in questa finestra.")
                }
                Section("Configurazione in 30 secondi") {
                    passo(1, "Apri Comandi rapidi e vai nella scheda Automazione.")
                    passo(2, "Tocca +, scegli App e seleziona le app che usi la sera (social, video, browser, chat).")
                    passo(3, "Spunta sia Viene aperta che Viene chiusa, imposta Esegui immediatamente e togli Notifica all'esecuzione.")
                    passo(4, "Aggiungi l'azione Segna uso telefono di Perf: gira in silenzio e senza aprire l'app.")
                    Button {
                        tocco()
                        if let url = URL(string: "shortcuts://") { apriURL(url) }
                    } label: {
                        Label("Apri Comandi rapidi", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .navigationTitle("No telefono prima di dormire")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") { chiudi() }
                }
            }
        }
    }

    private func passo(_ n: Int, _ testo: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 22, height: 22)
                .background(Color.verde, in: .circle)
            Text(testo)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct Effetti: View {
    @State private var aperto: String?

    var body: some View {
        let tutti = Diario.s.effetti(Motore.s.storico)
        let pronti = tutti.filter(\.pronto)
        let altri = tutti.filter { !$0.pronto && ($0.si + $0.no > 0 || $0.daLife || $0.id == UsoTelefono.chiaveAuto) }
        let aiuta = pronti.filter { $0.chiaro && $0.positivo == true }
        let frena = pronti.filter { $0.chiaro && $0.positivo == false }
        let incerti = pronti.filter { !$0.chiaro }

        if pronti.isEmpty {
            Vetro(spazio: 10) {
                Intestazione(oggetto: .natura, titolo: "Servono ancora un po' di giorni")
                Text("Quando un'abitudine ha almeno 5 sì e 5 no, vedi con barre verdi e rosse come sposta recupero, sonno, HRV e battito del giorno dopo.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            if !aiuta.isEmpty || !frena.isEmpty {
                HStack(spacing: 10) {
                    riepilogoBadge(numero: aiuta.count, titolo: "ti aiutano", tinta: .verde, icona: "arrow.up.right")
                    riepilogoBadge(numero: frena.count, titolo: "ti frenano", tinta: .corallo, icona: "arrow.down.right")
                }
            }
            if !aiuta.isEmpty {
                Sezione(titolo: "Ti aiuta", nota: "ultimi 90 giorni") {
                    sezioneRighe(aiuta)
                }
            }
            if !frena.isEmpty {
                Sezione(titolo: "Ti frena", nota: aiuta.isEmpty ? "ultimi 90 giorni" : "impatto negativo") {
                    sezioneRighe(frena)
                }
            }
            if !incerti.isEmpty {
                Sezione(titolo: "Effetti ancora incerti", nota: "può essere un caso") {
                    sezioneRighe(incerti)
                }
            }
            Text("Tocca una riga per confrontare le medie con e senza. Barra a destra verde = migliora, a sinistra rossa = peggiora. È una correlazione tra i tuoi giorni, non una prova di causa.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        if !altri.isEmpty {
            Sezione(titolo: "In raccolta", nota: "abitudini attive") {
                VStack(spacing: 0) {
                    ForEach(Array(altri.enumerated()), id: \.element.id) { idx, e in
                        if idx > 0 { Divider().opacity(0.35).padding(.leading, 56) }
                        rigaRaccolta(e)
                    }
                }
                .padding(.vertical, 4)
                .scheda()
            }
        }
    }

    private func sezioneRighe(_ lista: [Effetto]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(lista.enumerated()), id: \.element.id) { idx, e in
                if idx > 0 { Divider().opacity(0.35).padding(.leading, 16) }
                riga(e)
            }
        }
        .padding(.vertical, 4)
        .scheda()
    }

    private func rigaRaccolta(_ e: Effetto) -> some View {
        let si = min(e.si, Effetto.minimo), no = min(e.no, Effetto.minimo)
        let frazione = Double(si + no) / Double(Effetto.minimo * 2)
        let tinta: Color = e.daLife ? .lilla : e.id == UsoTelefono.chiaveAuto ? .ambra : .verde
        return HStack(spacing: 12) {
            badgeIcona(e, tinta: tinta)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(e.nome).font(.subheadline.weight(.medium)).lineLimit(1)
                    if let g = e.gruppo {
                        Text(g)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: .capsule)
                    }
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(tinta.opacity(0.85)).frame(width: max(si + no == 0 ? 0 : 4, g.size.width * frazione))
                    }
                }
                .frame(height: 5)
            }
            Spacer(minLength: 6)
            Text("\(si)/5 sì · \(no)/5 no")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder private func badgeIcona(_ e: Effetto, tinta: Color) -> some View {
        if let em = e.emoji, !em.isEmpty {
            Text(em)
                .font(.subheadline)
                .frame(width: 32, height: 32)
                .background(tinta.opacity(0.14), in: .circle)
        } else {
            Image(systemName: e.simbolo)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tinta)
                .frame(width: 32, height: 32)
                .background(tinta.opacity(0.14), in: .circle)
        }
    }

    private func riepilogoBadge(numero: Int, titolo: String, tinta: Color, icona: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icona)
                .font(.caption.weight(.bold))
                .foregroundStyle(tinta)
                .frame(width: 28, height: 28)
                .background(tinta.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(numero)")
                    .font(.title3.weight(.bold))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                Text(titolo)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .scheda(18)
    }

    private func riga(_ e: Effetto) -> some View {
        let aperta = aperto == e.id
        let tintaIcona: Color = e.chiaro ? ((e.positivo ?? true) ? .verde : .corallo) : .secondary

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                tocco()
                withAnimation(.snappy) { aperto = aperta ? nil : e.id }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        badgeIcona(e, tinta: tintaIcona)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(e.nome)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let g = e.gruppo {
                                    Text(g)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: .capsule)
                                }
                            }
                            Text(e.sintesi)
                                .font(.caption)
                                .foregroundStyle(tintaIcona)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(e.si) sì, \(e.no) no")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .rotationEffect(.degrees(aperta ? 180 : 0))
                        }
                    }
                    VStack(spacing: 7) {
                        ForEach(e.segnali) { barraSegnale($0) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if aperta {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(e.segnali) { seg in
                        let tinta = colore(seg)
                        HStack(spacing: 8) {
                            Text(seg.nome).font(.caption.weight(.semibold))
                            Text(seg.verdetto)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(seg.scarto.chiaro ? tinta : .secondary)
                            Spacer(minLength: 6)
                            Text("Con \(Formati.numero(seg.scarto.mediaSi, decimali: 1))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(seg.scarto.chiaro ? tinta : .primary)
                                .monospacedDigit()
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background((seg.scarto.chiaro ? tinta : Color.primary).opacity(0.10), in: .capsule)
                            Text("Senza \(Formati.numero(seg.scarto.mediaNo, decimali: 1))\(seg.unita)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.06), in: .capsule)
                        }
                    }
                    Text("Intervallo di Welch al 95%: il risultato conta solo quando non tocca lo zero.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .accessibilityElement(children: .contain)
    }

    private func barraSegnale(_ seg: Effetto.Segnale) -> some View {
        let tinta = colore(seg)
        let scalaMax: Double = seg.nome == "A riposo" ? 6 : 18
        let effettoOrientato = seg.meglioSu ? seg.scarto.valore : -seg.scarto.valore
        let quota = min(1, abs(effettoOrientato) / scalaMax)
        let versoDestra = effettoOrientato >= 0
        return HStack(spacing: 8) {
            Text(seg.nome)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .leading)
            GeometryReader { g in
                let meta = g.size.width / 2
                let lungh = max(seg.scarto.chiaro ? 6 : 4, meta * quota)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08)).frame(height: 6)
                    Rectangle().fill(Color.primary.opacity(0.25)).frame(width: 1.5, height: 12).offset(x: meta - 0.75)
                    Capsule()
                        .fill(tinta.opacity(seg.scarto.chiaro ? 0.92 : 0.45))
                        .frame(width: lungh, height: 6)
                        .offset(x: versoDestra ? meta : meta - lungh)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 14)
            Text(seg.testoScarto())
                .font(.caption.weight(.semibold))
                .foregroundStyle(tinta)
                .monospacedDigit()
                .frame(width: 64, alignment: .trailing)
        }
    }

    private func colore(_ s: Effetto.Segnale) -> Color {
        guard s.rilevante else { return .secondary }
        return s.benefico ? .verde : .corallo
    }
}
