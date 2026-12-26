import SwiftUI

struct VistaBiologia: View {
    @State private var esami = ArchivioEsami.leggi()
    @State private var scrivi = false
    private var s: Storico { Motore.s.storico }

    var body: some View {
        let e = Motore.s.eta
        Pagina(colori: [.lilla]) {
            testa(e)
            SchedaClaude(pagina: .biologia)
            if let e {
                RitmoEta(esito: e)
                Sezione(titolo: "Che cosa la muove", nota: "anni, media di 6 mesi") {
                    Vetro(spazio: 16) { ForEach(e.pezzi) { RigaPezzo(p: $0) } }
                    let mancano = EtaBiologica.Voce.allCases.filter { v in !e.pezzi.contains { $0.voce == v } }
                    if !mancano.isEmpty {
                        Text("Non misurate: \(mancano.map { $0 == .vo2 ? $0.nome : $0.nome.lowercased() }.joined(separator: ", ")).").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                }
            }
            biomarcatori
            Sezione(titolo: "Esami del sangue", nota: esami.valori.isEmpty ? nil : Formati.breve(esami.data)) {
                Vetro {
                    if esami.valori.isEmpty {
                        Text("Con almeno sei di questi nove valori calcolo anche l'età che dice il sangue, a parte: \(Esame.allCases.map { $0.nome.lowercased() }.joined(separator: ", ")).").font(.subheadline)
                    }
                    if let x = EtaBiologica.daiEsami(ArchivioEsami.valori, s) {
                        Dato(nome: "Età dal sangue", valore: Formati.numero(x, decimali: 1), unita: "anni", colore: x <= (s.eta ?? x) ? .verde : .arancio)
                    }
                    ForEach(Esame.allCases.filter { esami.valori[$0.rawValue] != nil }) { x in
                        HStack {
                            Text(x.nome).font(.subheadline)
                            Spacer()
                            Text("\(Formati.numero(esami.valori[x.rawValue] ?? 0, decimali: 1)) \(x.unita)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                    }
                    Button(esami.valori.isEmpty ? "Scrivi i valori" : "Modifica", systemImage: "square.and.pencil") { scrivi = true }.buttonStyle(.glass)
                }
            }
            Domanda(testo: "Quale abitudine mi conviene cambiare per abbassare l'età biologica?")
        }
        .refreshable { await Motore.s.aggiorna(subito: true) }
        .navigationTitle("Biologia")
        .toolbarTitleDisplayMode(.inlineLarge)
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0) }
        .navigationDestination(for: Punteggio.self) { VistaPunteggio(punteggio: $0) }
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0) }
        .sheet(isPresented: $scrivi, onDismiss: { esami = ArchivioEsami.leggi() }) { FoglioEsami() }
    }

    @ViewBuilder private func testa(_ e: EtaBiologica.Esito?) -> some View {
        if let e {
            VStack(spacing: 6) {
                ArcoEta(esito: e)
                Text(abs(e.scarto) < 0.3 ? "Come la tua età" : "\(Formati.numero(abs(e.scarto), decimali: 1)) anni \(e.scarto < 0 ? "in meno" : "in più") della tua età")
                    .font(.headline).foregroundStyle(e.scarto <= 0.3 ? Color.verde : .arancio)
                Text(e.provvisoria ? "Provvisoria: \(e.notti) notti su \(EtaBiologica.Esito.nottiPiene) negli ultimi 31 giorni." : "Aggiornata \(Formati.giorno(e.aggiornata).lowercased()). Non è una diagnosi.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else {
            Vetro {
                Intestazione(oggetto: .cuore, titolo: "Età biologica")
                if s.eta == nil {
                    Text("Serve la tua data di nascita: scrivila in Salute, oppure metti l'età nelle impostazioni di Perf.").font(.subheadline)
                } else if (s.eta ?? 0) < 18 {
                    Text("Le formule valgono dai 18 anni in su. Qui sotto trovi comunque tutte le tue misure.").font(.subheadline)
                } else {
                    let notti = (s.lungo?.dormite ?? s.dormite).compactMap { $0 }.count
                    Text("Servono almeno tre voci misurate, con due settimane di dati. Finora ho \(notti) notti.").font(.subheadline)
                    Barra(quota: Double(notti) / 14, colore: .lilla)
                }
            }
        }
    }

    /// Prima quelli che hanno dati; gli altri in una riga sola.
    @ViewBuilder private var biomarcatori: some View {
        let tutti: [Metrica] = [.peso, .hrv, .riposo, .vo2, .grasso, .respiro, .ossigeno, .polso, .temperatura, .sistolica, .diastolica]
        let pieni = tutti.filter { s.ultimo($0) != nil }
        let vuoti = tutti.filter { s.ultimo($0) == nil }
        Sezione(titolo: "Biomarcatori") {
            ForEach(pieni) { m in NavigationLink(value: m) { RigaBiomarcatore(m: m) }.buttonStyle(.plain) }
            if !vuoti.isEmpty {
                Text("In Salute non trovo: \(vuoti.map { $0 == .hrv || $0 == .vo2 ? $0.nome : $0.nome.lowercased() }.joined(separator: ", ")).")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            NavigationLink { TutteLeMisure() } label: { Text("Mostra tutte le misure").font(.subheadline.weight(.medium)).frame(maxWidth: .infinity).frame(height: 30) }
                .buttonStyle(.glass)
        }
    }
}

/// L'arco dell'età: al centro quella anagrafica, cinque anni per parte.
private struct ArcoEta: View {
    let esito: EtaBiologica.Esito

    var body: some View {
        let quota = min(1, max(0, (esito.eta - esito.anagrafica + 5) / 10))
        let colore: Color = esito.scarto <= 0.3 ? .verde : .arancio
        ZStack(alignment: .bottom) {
            Canvas { contesto, spazio in
                let raggio = min(spazio.width / 2 - 16, spazio.height - 34)
                let centro = CGPoint(x: spazio.width / 2, y: raggio + 14)
                func punto(_ q: Double, _ r: Double) -> CGPoint {
                    let angolo = (180 + 180 * q) * .pi / 180
                    return CGPoint(x: centro.x + cos(angolo) * r, y: centro.y + sin(angolo) * r)
                }
                for i in 0...80 {
                    let q = Double(i) / 80
                    let anno = i % 8 == 0
                    var tacca = Path()
                    tacca.move(to: punto(q, raggio - (anno ? 16 : 9)))
                    tacca.addLine(to: punto(q, raggio))
                    let dentro = q >= min(0.5, quota) && q <= max(0.5, quota)
                    contesto.stroke(tacca, with: .color(dentro ? colore : Color.primary.opacity(anno ? 0.4 : 0.18)), style: StrokeStyle(lineWidth: anno ? 2.5 : 1.5, lineCap: .round))
                }
                // Bianco l'età vera, colorato quella del corpo.
                let vera = punto(0.5, raggio - 8), corpo = punto(quota, raggio - 8)
                contesto.fill(Path(ellipseIn: CGRect(x: vera.x - 5, y: vera.y - 5, width: 10, height: 10)), with: .color(.primary))
                contesto.fill(Path(ellipseIn: CGRect(x: corpo.x - 9, y: corpo.y - 9, width: 18, height: 18)), with: .color(colore))
                for (q, eta) in [(0.0, esito.anagrafica - 5), (1.0, esito.anagrafica + 5)] {
                    let p = punto(q, raggio - 6)
                    contesto.draw(Text(Formati.numero(eta)).font(.caption2).foregroundStyle(.secondary), at: CGPoint(x: p.x, y: p.y + 14))
                }
            }
            VStack(spacing: 0) {
                Icona3D(oggetto: .cuore, misura: 44)
                Text("Età biologica").font(.subheadline).foregroundStyle(.secondary)
                Text(esito.testo).font(.system(size: 60, weight: .bold, design: .rounded)).monospacedDigit()
                Text("La tua età: \(Formati.numero(esito.anagrafica, decimali: 1))").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.bottom, 14)
        }
        .frame(height: 214)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Età biologica \(esito.testo), la tua età è \(Formati.numero(esito.anagrafica, decimali: 1))")
    }
}

/// Il ritmo: quanto sei invecchiato nell'ultimo mese rispetto ai sei mesi.
private struct RitmoEta: View {
    let esito: EtaBiologica.Esito

    private var colore: Color { (esito.ritmo ?? 1) <= 1.05 ? .verde : (esito.ritmo ?? 1) < 2 ? .ambra : .arancio }

    private var frase: String {
        guard let r = esito.ritmo else { return "Serve almeno un mese e mezzo di dati per confrontare l'ultimo mese con i precedenti." }
        switch r {
        case ..<0: return "Nell'ultimo mese stai tornando indietro."
        case ..<0.9: return "Nell'ultimo mese invecchi più piano del tempo che passa."
        case ..<1.15: return "Vai al passo del tempo."
        case ..<2: return "Nell'ultimo mese invecchi un po' più in fretta."
        default: return "Nell'ultimo mese le abitudini sono peggiorate parecchio."
        }
    }

    var body: some View {
        Sezione(titolo: "Ritmo di invecchiamento", nota: "ultimi 30 giorni") {
            Vetro(spazio: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(esito.ritmo.map { "\(Formati.numero($0, decimali: 1))x" } ?? "-").font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(esito.ritmo == nil ? Color.secondary : colore)
                    if esito.provvisoria, esito.ritmo != nil { Text("provvisorio").font(.caption).foregroundStyle(.secondary) }
                }
                if let r = esito.ritmo {
                    VStack(spacing: 5) {
                        GeometryReader { g in
                            let q = min(1, max(0, (r + 1) / 4))
                            ZStack(alignment: .leading) {
                                Capsule().fill(LinearGradient(colors: [.verde, .verde, .ambra, .arancio], startPoint: .leading, endPoint: .trailing)).opacity(0.55).frame(height: 8)
                                Circle().fill(.white).overlay(Circle().strokeBorder(colore, lineWidth: 4)).frame(width: 20, height: 20).offset(x: (g.size.width - 20) * q)
                            }
                            .frame(maxHeight: .infinity)
                        }
                        .frame(height: 22)
                        HStack {
                            ForEach(["-1x", "0x", "1x", "2x", "3x"], id: \.self) { t in
                                Text(t)
                                if t != "3x" { Spacer(minLength: 0) }
                            }
                        }
                        .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .accessibilityHidden(true)
                }
                Text(frase).font(.subheadline)
                if let p = esito.daMigliorare {
                    Label("\(p.voce.nome): \(p.valore). Meglio \(p.voce.obiettivo).", systemImage: "arrow.down.right.circle").font(.footnote).foregroundStyle(.secondary)
                }
                if esito.settimane.count > 2 {
                    Divider().opacity(0.5)
                    Text("Età, settimana per settimana").font(.caption).foregroundStyle(.secondary)
                    GraficoLinea(punti: esito.settimane, colore: .lilla, decimali: 1, unita: "anni", altezza: 120)
                }
            }
        }
    }
}

/// Una voce: quanto vale, quanti anni sposta e se nell'ultimo mese va meglio.
private struct RigaPezzo: View {
    let p: EtaBiologica.Pezzo

    var body: some View {
        let colore: Color = abs(p.anni) < 0.15 ? .secondary : p.anni < 0 ? .verde : .arancio
        VStack(spacing: 7) {
            HStack(spacing: 12) {
                Icona3D(oggetto: p.voce.oggetto, misura: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.voce.nome).font(.subheadline.weight(.medium))
                    Text(p.valore).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 6)
                if let r = p.recente, abs(r - p.anni) >= 0.1 {
                    Image(systemName: r < p.anni ? "arrow.down.right" : "arrow.up.right").font(.caption.weight(.bold)).foregroundStyle(r < p.anni ? Color.verde : .arancio)
                        .accessibilityLabel(r < p.anni ? "nell'ultimo mese va meglio" : "nell'ultimo mese va peggio")
                }
                Text("\(p.anni > 0 ? "+" : "")\(Formati.numero(p.anni, decimali: 1))").font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(colore)
            }
            // Dal centro: a sinistra ti ringiovanisce, a destra ti invecchia.
            GeometryReader { g in
                let meta = g.size.width / 2, largo = max(3, meta * min(1, abs(p.anni) / 3))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(colore).frame(width: largo).offset(x: p.anni < 0 ? meta - largo : meta)
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Una misura per riga: come va e quanto vale, con la linea a destra.
private struct RigaBiomarcatore: View {
    let m: Metrica

    /// Le ultime due settimane contro le sei prima.
    private func tendenza(_ punti: [Punto]) -> (String, String, Color) {
        let taglio = Date().addingTimeInterval(-14 * 86_400), inizio = Date().addingTimeInterval(-56 * 86_400)
        let ora = punti.filter { $0.ora >= taglio }.map(\.valore), prima = punti.filter { $0.ora < taglio && $0.ora >= inizio }.map(\.valore)
        guard ora.count >= 2, prima.count >= 3, let a = Motore.media(ora), let b = Motore.media(prima) else {
            return ("Tendenza in arrivo", "clock", .secondary)
        }
        let scarto = a - b
        if abs(scarto) < m.margine { return ("Stabile", "arrow.right.circle.fill", .secondary) }
        let sale = scarto > 0
        let colore: Color = m.megliosu == nil ? .azzurro : m.megliosu == sale ? .verde : .arancio
        return (sale ? "In salita" : "In discesa", sale ? "arrow.up.right.circle.fill" : "arrow.down.right.circle.fill", colore)
    }

    var body: some View {
        let s = Motore.s.storico
        let punti = s.punti(s.serie(m), ultimi: 90)
        let (parola, simbolo, colore) = tendenza(punti)
        Vetro {
            HStack(spacing: 12) {
                Icona3D(oggetto: m.oggetto, misura: 32)
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.nome).font(.subheadline.weight(.semibold))
                    HStack(spacing: 5) {
                        Image(systemName: simbolo).foregroundStyle(colore)
                        Text(parola).foregroundStyle(colore)
                    }
                    .font(.caption.weight(.medium))
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(m.testo(s.ultimo(m)?.valore)).font(.title3.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                        Text(m.unita).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 6)
                if punti.count > 2 {
                    LineaFascia(punti: punti, colore: colore == .secondary ? .azzurro : colore, fascia: Storico.fascia(s.serie(m), margine: m.margine)).frame(width: 118)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct FoglioEsami: View {
    @Environment(\.dismiss) private var chiudi
    @State private var data = ArchivioEsami.leggi().data
    @State private var testi: [String: String] = ArchivioEsami.leggi().valori.mapValues { Formati.numero($0, decimali: 1) }

    private func numero(_ e: Esame) -> Double? {
        guard let t = testi[e.rawValue]?.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "."), !t.isEmpty else { return nil }
        // Chi scrive il punto al posto della virgola.
        let diretto = Double((testi[e.rawValue] ?? "").replacingOccurrences(of: ",", with: "."))
        return diretto ?? Double(t)
    }

    private var sbagliati: [Esame] {
        Esame.allCases.filter { e in
            guard let t = testi[e.rawValue], !t.isEmpty else { return false }
            return numero(e).map { !e.ammessi.contains($0) } ?? true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Data del prelievo", selection: $data, in: ...Date(), displayedComponents: .date)
                Section {
                    ForEach(Esame.allCases) { e in
                        HStack {
                            Text(e.nome)
                            Spacer()
                            TextField("-", text: Binding(get: { testi[e.rawValue] ?? "" }, set: { testi[e.rawValue] = $0 }))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 74)
                                .foregroundStyle(sbagliati.contains(e) ? Color.red : .primary)
                            Text(e.unita).font(.caption).foregroundStyle(.secondary).frame(width: 78, alignment: .leading)
                        }
                    }
                } footer: {
                    Text(sbagliati.isEmpty ? "Restano su questo iPhone. Lascia vuoto quello che non hai." : "Controlla l'unità dei valori in rosso.")
                }
            }
            .navigationTitle("Esami del sangue")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        var d = ArchivioEsami.Dati(data: data)
                        for e in Esame.allCases { d.valori[e.rawValue] = numero(e) }
                        ArchivioEsami.scrivi(d)
                        chiudi()
                    }
                    .disabled(!sbagliati.isEmpty)
                }
            }
        }
    }
}
