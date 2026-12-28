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
        .sheet(isPresented: $nuova) { NuovaVoce().presentationDetents([.large]) }
    }

    private func sposta(_ n: Int) {
        tocco()
        if let x = Calendar.current.date(byAdding: .day, value: n, to: giorno), x <= Date() { withAnimation { giorno = x } }
    }

    @ViewBuilder private var compila: some View {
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
        if !LifeDati.s.nomiAbitudini.isEmpty {
            Sezione(titolo: "Abitudini di Life", nota: "si spuntano in Life") {
                Vetro {
                    ForEach(LifeDati.s.nomiAbitudini.sorted { $0.value < $1.value }, id: \.key) { id, nome in
                        HStack {
                            Text(nome).font(.subheadline)
                            Spacer()
                            Image(systemName: fatte.contains(id) ? "checkmark.circle.fill" : "circle").foregroundStyle(fatte.contains(id) ? Color.verde : .secondary)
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

private struct Effetti: View {
    @State private var aperto: String?

    var body: some View {
        let tutti = Diario.s.effetti(Motore.s.storico)
        let pronti = tutti.filter(\.pronto), altri = tutti.filter { !$0.pronto && $0.si + $0.no > 0 }
        let chiari = pronti.filter(\.chiaro), incerti = pronti.filter { !$0.chiaro }
        if pronti.isEmpty {
            Vetro {
                Intestazione(oggetto: .natura, titolo: "Servono ancora un po' di giorni")
                Text("Quando una voce ha almeno cinque sì e cinque no, qui vedi come sposta recupero, sonno, HRV e battito a riposo del giorno dopo.").font(.subheadline)
            }
        } else {
            if !chiari.isEmpty {
                Sezione(titolo: "Il giorno dopo", nota: "ultimi 90 giorni") {
                    Vetro(spazio: 16) { ForEach(chiari) { riga($0) } }
                }
            }
            if !incerti.isEmpty {
                Sezione(titolo: "Effetto non chiaro", nota: chiari.isEmpty ? "ultimi 90 giorni" : "può essere un caso") {
                    Vetro(spazio: 16) { ForEach(incerti) { riga($0) } }
                }
            }
            Text("Tocca una voce per vedere le medie dei giorni sì e no. È un confronto tra i tuoi giorni, non una prova che una cosa causi l'altra.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
        if !altri.isEmpty {
            Sezione(titolo: "In arrivo") {
                Vetro {
                    ForEach(altri) { e in
                        HStack {
                            Label(e.nome, systemImage: e.simbolo).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text("\(min(e.si, 5))/5 sì, \(min(e.no, 5))/5 no").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func riga(_ e: Effetto) -> some View {
        let aperta = aperto == e.id
        let segnali = e.segnali
        let primaRiga = segnali.filter { $0.nome == "Recupero" || $0.nome == "Sonno" }
        let secondaRiga = segnali.filter { $0.nome == "HRV" || $0.nome == "A riposo" }
        let incertiNomi = segnali.filter { !$0.scarto.chiaro }.map(\.nome)
        let tintaIcona: Color = e.chiaro ? .verde : .secondary

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                tocco()
                withAnimation(.snappy) { aperto = aperta ? nil : e.id }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: e.simbolo).font(.caption.weight(.semibold)).foregroundStyle(tintaIcona)
                            .frame(width: 30, height: 30).background(tintaIcona.opacity(0.14), in: .circle)
                        Text(e.nome).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                        Spacer(minLength: 6)
                        Text("\(e.si) sì, \(e.no) no").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(aperta ? 180 : 0))
                    }
                    if !primaRiga.isEmpty {
                        HStack(spacing: 8) { ForEach(primaRiga) { scarto($0) } }
                    }
                    if !secondaRiga.isEmpty {
                        HStack(spacing: 8) { ForEach(secondaRiga) { scarto($0) } }
                    }
                    if !e.chiaro {
                        Text("Nessun effetto chiaro").font(.caption).foregroundStyle(.secondary)
                    } else if incertiNomi.count == 1 {
                        Text("\(incertiNomi[0]): effetto non chiaro").font(.caption).foregroundStyle(.secondary)
                    } else if incertiNomi.count > 1 {
                        Text("Non chiari: \(incertiNomi.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if aperta {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(segnali) { seg in
                        let tinta = colore(seg)
                        HStack(spacing: 8) {
                            Text(seg.nome).font(.caption.weight(.semibold))
                            Text(seg.scarto.chiaro ? "chiaro" : "non chiaro")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(seg.scarto.chiaro ? tinta : .secondary)
                            Spacer(minLength: 6)
                            Text("Sì \(Formati.numero(seg.scarto.mediaSi, decimali: 1)) · No \(Formati.numero(seg.scarto.mediaNo, decimali: 1))\(seg.unita)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    Text("Intervallo al 95%: conta solo quando non tocca lo zero.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func colore(_ s: Effetto.Segnale) -> Color {
        let v = s.scarto.valore
        guard s.scarto.chiaro, abs(v) >= s.sogliaPiccolo else { return .secondary }
        let buono = s.meglioSu ? (v > 0) : (v < 0)
        return buono ? .verde : .arancio
    }

    private func scarto(_ seg: Effetto.Segnale) -> some View {
        let v = seg.scarto.valore
        let tinta = colore(seg)
        let icona = !seg.scarto.chiaro ? "plusminus" : abs(v) < seg.sogliaPiccolo ? "equal" : v > 0 ? "arrow.up.right" : "arrow.down.right"
        let testo = "\(seg.nome) \(v > 0 ? "+" : "")\(Formati.numero(v, decimali: 1))\(seg.unita)"
        return HStack(spacing: 6) {
            Image(systemName: icona).font(.caption.weight(.bold))
            Text(testo).font(.footnote.weight(.semibold)).monospacedDigit()
        }
        .foregroundStyle(tinta)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tinta.opacity(0.14), in: .capsule)
        .lineLimit(1)
        .accessibilityLabel("\(testo)\(seg.scarto.chiaro ? "" : ", effetto non chiaro")")
    }
}
