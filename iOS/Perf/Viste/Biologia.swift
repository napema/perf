import SwiftUI

struct VistaBiologia: View {
    @State private var esami = ArchivioEsami.leggi()
    @State private var scrivi = false
    private var s: Storico { Motore.s.storico }

    var body: some View {
        let e = EtaBiologica.calcola(s, esami: ArchivioEsami.valori)
        Pagina(colori: [.lilla, .corallo, .verde]) {
            testa(e)
            if let e {
                Sezione(titolo: "Che cosa la muove", nota: "in anni") {
                    Vetro(spazio: 14) {
                        ForEach(e.pezzi) { p in
                            HStack(spacing: 12) {
                                Icona3D(oggetto: p.oggetto, misura: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.nome).font(.subheadline.weight(.medium))
                                    Text(p.valore).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(p.anni > 0 ? "+" : "")\(Formati.numero(p.anni, decimali: 1))").font(.body.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(abs(p.anni) < 0.15 ? Color.secondary : p.anni < 0 ? .verde : .arancio)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            Sezione(titolo: "Cuore e respiro") { griglia([.hrv, .riposo, .vo2, .respiro, .ossigeno, .polso]) }
            Sezione(titolo: "Corpo") { griglia([.peso, .grasso, .temperatura, .sistolica, .diastolica]) }
            Sezione(titolo: "Esami del sangue", nota: esami.valori.isEmpty ? nil : Formati.breve(esami.data)) {
                Vetro {
                    if esami.valori.isEmpty {
                        Text("Con almeno tre di questi nove valori l'età biologica tiene conto anche del sangue: \(Esame.allCases.map { $0.nome.lowercased() }.joined(separator: ", ")).").font(.subheadline)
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
        .sheet(isPresented: $scrivi, onDismiss: { esami = ArchivioEsami.leggi() }) { FoglioEsami() }
    }

    @ViewBuilder private func testa(_ e: EtaBiologica.Esito?) -> some View {
        Vetro(tinta: .lilla) {
            if let e {
                HStack(spacing: 16) {
                    Icona3D(oggetto: .cuore, misura: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Età biologica").font(.subheadline).foregroundStyle(.secondary)
                        Text(Formati.numero(e.eta, decimali: 1)).font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(abs(e.scarto) < 0.3 ? "Come la tua età" : "\(Formati.numero(abs(e.scarto), decimali: 1)) anni \(e.scarto < 0 ? "in meno" : "in più") della tua età")
                            .font(.subheadline.weight(.medium)).foregroundStyle(e.scarto <= 0.3 ? Color.verde : .arancio)
                    }
                }
                Text("Stima su \(e.giorni) giorni, più o meno \(Formati.numero(e.margine)) anni. Non è una diagnosi.").font(.caption).foregroundStyle(.secondary)
            } else {
                Intestazione(oggetto: .cuore, titolo: "Età biologica")
                if s.eta == nil {
                    Text("Serve la tua data di nascita: scrivila in Salute, oppure metti l'età nelle impostazioni di Perf.").font(.subheadline)
                } else if (s.eta ?? 0) < 18 {
                    Text("Le formule valgono dai 18 anni in su. Qui sotto trovi comunque tutte le tue misure.").font(.subheadline)
                } else {
                    let notti = s.dormite.compactMap { $0 }.count
                    Text("Arriva dopo venti giorni di dati. Finora ho \(notti) notti e \(s.serie(.riposo).compactMap { $0 }.count) giorni di battito a riposo.").font(.subheadline)
                    Barra(quota: Double(notti) / 20, colore: .lilla)
                }
            }
        }
    }

    private func griglia(_ m: [Metrica]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(m) { x in
                let ultimo = s.ultimo(x)
                NavigationLink(value: x) {
                    Vetro(spazio: 6) {
                        Intestazione(oggetto: x.oggetto, titolo: x.nome).lineLimit(1).minimumScaleFactor(0.75)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(x.testo(ultimo?.valore)).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                            Text(ultimo == nil ? "" : x.unita).font(.caption).foregroundStyle(.secondary)
                        }
                        let punti = s.punti(s.serie(x), ultimi: 30)
                        if punti.count > 2, let a = punti.map(\.valore).min(), let b = punti.map(\.valore).max() {
                            Lineetta(punti: punti, colore: .corallo, scala: (a - x.margine)...(b + x.margine))
                        } else {
                            Text(ultimo.map { Formati.giorno($0.giorno) } ?? "Nessuna misura").font(.caption).foregroundStyle(.secondary).frame(height: 44, alignment: .top)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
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
