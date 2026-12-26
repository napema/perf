import SwiftUI

/// Il tasto più: quello che si segna in due tocchi.
struct VistaRegistra: View {
    @Environment(\.dismiss) private var chiudi
    @State private var peso = 70.0
    @State private var mostraPeso = false
    @State private var mostraPisolino = false
    @State private var mostraHRV = false
    @State private var hrv = 60.0
    @State private var minuti = 20.0
    @State private var mangiato = false
    @State private var fatto: String?
    @State private var errore: String?
    private var d: Diario { .s }
    private let oggi = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let fatto { Label(fatto, systemImage: "checkmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(Color.verde) }
                    if let errore { Label(errore, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Color.arancio) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        tasto("Espresso", "cup.and.saucer.fill", .arancio, sotto: totale("caffeina", "mg")) { caffeina(65, "Espresso segnato") }
                        tasto("Caffè lungo", "mug.fill", .arancio, sotto: "120 mg") { caffeina(120, "Caffè segnato") }
                        tasto("Ho mangiato", "fork.knife", .corallo, sotto: Moduli.s.pasti.map { "\($0.oggi.totale.kcalTesto) kcal" }) { mangiato = true }
                        tasto("Acqua", "drop.fill", .azzurro, sotto: totale("acqua", "ml")) { acqua() }
                        tasto("Peso", "scalemass.fill", .lilla, sotto: Motore.s.storico.ultimo(.peso).map { "\(Metrica.peso.testo($0.valore)) kg" }) { withAnimation { mostraPeso.toggle(); mostraPisolino = false; mostraHRV = false } }
                        tasto("Pisolino", "powersleep", .lilla, sotto: nil) { withAnimation { mostraPisolino.toggle(); mostraPeso = false; mostraHRV = false } }
                        tasto("Alcol", "wineglass.fill", .corallo, sotto: totale("alcol", "")) { d.aggiungi("alcol", 1, oggi); ok("Bicchiere segnato") }
                        // Con il Fitbit collegato arriva da sola.
                        if !Google.s.collegato { tasto("HRV della notte", "waveform.path.ecg", .verde, sotto: d.valore(Diario.hrv, oggi).map { "\(Formati.numero($0)) ms" }) { withAnimation { mostraHRV.toggle(); mostraPeso = false; mostraPisolino = false } } }
                    }
                    if mostraHRV {
                        Vetro {
                            Stepper(value: $hrv, in: 10...250, step: 1) { Text("\(Formati.numero(hrv)) ms").font(.title2.weight(.bold)).monospacedDigit() }
                            Text("La trovi nell'app dell'orologio, media della notte. Usa sempre lo stesso orologio: da uno all'altro il numero cambia. Dopo cinque notti entra nel recupero.").font(.caption).foregroundStyle(.secondary)
                            PulsantePieno(testo: "Salva la HRV") {
                                d.segna(Diario.hrv, hrv, oggi)
                                ok("HRV salvata")
                                mostraHRV = false
                                Task { await Motore.s.aggiorna(subito: true) }
                            }
                        }
                    }
                    if mostraPeso {
                        Vetro {
                            Stepper(value: $peso, in: 30...250, step: 0.1) { Text("\(Formati.numero(peso, decimali: 1)) kg").font(.title2.weight(.bold)).monospacedDigit() }
                            PulsantePieno(testo: "Salva il peso") { salvaPeso() }
                        }
                    }
                    if mostraPisolino {
                        Vetro {
                            Stepper(value: $minuti, in: 5...180, step: 5) { Text("\(Int(minuti)) minuti, finito adesso").font(.headline).monospacedDigit() }
                            PulsantePieno(testo: "Salva il pisolino") { salvaPisolino() }
                        }
                    }
                    Vetro {
                        if let u = d.voci.first(where: { $0.id == "umore" }) { RigaVoce(voce: u, giorno: oggi) }
                        if let t = d.voci.first(where: { $0.id == "tensione" }) { RigaVoce(voce: t, giorno: oggi) }
                    }
                    Button("Apri tutto il diario", systemImage: "book") {
                        chiudi()
                        Task {
                            // Un foglio alla volta: prima si chiude questo.
                            try? await Task.sleep(for: .seconds(0.6))
                            Giro.s.diario = true
                        }
                    }
                    .buttonStyle(.glass)
                }
                .padding(16)
            }
            .background { SfondoVivo(colori: [.corallo]) }
            .navigationTitle("Registra")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto", systemImage: "checkmark") { chiudi() } } }
        }
        .sheet(isPresented: $mangiato) { NavigationStack { FoglioMangiato(giorno: Formati.iso(oggi), fascia: nil, alPosto: false) } }
        .onAppear {
            if let h = Motore.s.storico.ultimo(.hrv)?.valore { hrv = h.rounded() }
            if let p = Motore.s.storico.ultimo(.peso)?.valore { peso = (p * 10).rounded() / 10 }
        }
    }

    private func totale(_ voce: String, _ unita: String) -> String? {
        d.valore(voce, oggi).map { "oggi \(Formati.numero($0)) \(unita)" }
    }

    private func ok(_ testo: String) {
        toccoRiuscito()
        withAnimation { fatto = testo; errore = nil }
    }

    private func tasto(_ nome: String, _ simbolo: String, _ colore: Color, sotto: String?, _ azione: @escaping () -> Void) -> some View {
        Button {
            tocco()
            azione()
        } label: {
            VStack(spacing: 7) {
                Image(systemName: simbolo).font(.title2).foregroundStyle(colore).frame(height: 28)
                Text(nome).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(sotto ?? " ").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .contentShape(Rectangle())
            .scheda(22)
        }
        .buttonStyle(.plain)
    }

    /// Il diario tiene il conto anche se Salute non dà il permesso di scrivere.
    private func inSalute(_ m: Metrica, _ v: Double) {
        Task {
            do { try await Salute.salva(m, v) } catch { errore = "Segnato nel diario. In Salute no: attiva la scrittura in Impostazioni, Salute, Perf." }
        }
    }

    private func caffeina(_ mg: Double, _ testo: String) {
        d.aggiungi("caffeina", mg, oggi)
        ok(testo)
        inSalute(.caffeina, mg)
    }

    private func acqua() {
        d.aggiungi("acqua", 250, oggi)
        ok("Un bicchiere d'acqua, 250 ml")
        inSalute(.acqua, 250)
    }

    private func salvaPeso() {
        Task {
            do {
                try await Salute.salva(.peso, peso)
                ok("Peso salvato")
                mostraPeso = false
                await Motore.s.aggiorna(subito: true)
            } catch { errore = "Salute non ha salvato il peso: attiva la scrittura in Impostazioni, Salute, Perf." }
        }
    }

    private func salvaPisolino() {
        Task {
            d.segna("pisolino", 1, oggi)
            do {
                let fine = Date()
                try await Salute.salvaPisolino(da: fine.addingTimeInterval(-minuti * 60), a: fine)
                ok("Pisolino salvato")
                mostraPisolino = false
                await Motore.s.aggiorna(subito: true)
            } catch { errore = "Segnato nel diario, ma Salute non l'ha salvato: attiva la scrittura in Impostazioni, Salute, Perf." }
        }
    }
}
