import SwiftUI

struct VistaDiario: View {
    @Environment(\.dismiss) private var chiudi
    @State private var giorno = Calendar.current.startOfDay(for: Date())
    @State private var pagina = 0
    @State private var nuova = false
    private var d: Diario { .s }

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
        .navigationSubtitle(pagina == 0 ? Formati.giorno(giorno) : "Che cosa ti fa stare meglio")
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
                    Button("Nuova voce", systemImage: "plus") { nuova = true }
                    Button("Rimetti le voci di partenza", systemImage: "arrow.counterclockwise") { d.ripristina() }
                }
            }
        }
        .sheet(isPresented: $nuova) { NuovaVoce().presentationDetents([.medium]) }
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

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome, per esempio Sauna", text: $nome)
                Picker("Quando", selection: $momento) { ForEach(Voce.Momento.allCases, id: \.self) { Text($0.nome).tag($0) } }
            }
            .navigationTitle("Nuova voce")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") {
                        Diario.s.crea(nome.trimmingCharacters(in: .whitespaces), momento: momento)
                        chiudi()
                    }
                    .disabled(nome.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct Effetti: View {
    var body: some View {
        let tutti = Diario.s.effetti(Motore.s.storico)
        let pronti = tutti.filter(\.pronto), altri = tutti.filter { !$0.pronto && $0.si + $0.no > 0 }
        let chiari = pronti.filter(\.chiaro), incerti = pronti.filter { !$0.chiaro }
        if pronti.isEmpty {
            Vetro {
                Intestazione(oggetto: .natura, titolo: "Servono ancora un po' di giorni")
                Text("Quando una voce ha almeno cinque sì e cinque no, qui vedi di quanto sposta recupero e sonno del giorno dopo.").font(.subheadline)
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
            Text("È un confronto tra i tuoi giorni, non una prova che una cosa causi l'altra.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(e.nome, systemImage: e.simbolo).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(e.si) sì, \(e.no) no").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack(spacing: 12) {
                if let r = e.recupero { scarto("Recupero", r) }
                if let s = e.sonno { scarto("Sonno", s) }
            }
            if !e.chiaro {
                Text("Nessun effetto chiaro").font(.caption).foregroundStyle(.secondary)
            } else if let r = e.recupero, let s = e.sonno, r.chiaro != s.chiaro {
                Text("\(r.chiaro ? "Sonno" : "Recupero"): effetto non chiaro").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func scarto(_ nome: String, _ s: Effetto.Scarto) -> some View {
        let v = s.valore, debole = !s.chiaro || abs(v) < 1
        let tinta: Color = debole ? .secondary : v > 0 ? .verde : .arancio
        let icona = !s.chiaro ? "plusminus" : abs(v) < 1 ? "equal" : v > 0 ? "arrow.up.right" : "arrow.down.right"
        let testo = "\(nome) \(v > 0 ? "+" : "")\(Formati.numero(v, decimali: 1))"
        return HStack(spacing: 6) {
            Image(systemName: icona).font(.caption.weight(.bold))
            Text(testo).font(.footnote.weight(.semibold)).monospacedDigit()
        }
        .foregroundStyle(tinta)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tinta.opacity(0.14), in: .capsule)
        .accessibilityLabel("\(testo)\(s.chiaro ? "" : ", effetto non chiaro")")
    }
}
