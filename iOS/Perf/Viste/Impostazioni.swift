import SwiftUI

/// La prima apertura: due passi e si parte.
struct Benvenuto: View {
    @State private var occupato = false
    @State private var errore: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            HStack(spacing: 6) {
                Icona3D(oggetto: .attivita, misura: 62)
                Icona3D(oggetto: .cuore, misura: 74)
                Icona3D(oggetto: .sonno, misura: 62)
            }
            Text("Il tuo corpo,\nin tre numeri").font(.system(.largeTitle, design: .rounded, weight: .bold))
            Text("Perf legge Salute e ti dice quanto hai recuperato, come hai dormito e quanto puoi spingere.").font(.title3).foregroundStyle(.secondary)
            Spacer()
            if let errore { Text(errore).font(.footnote).foregroundStyle(Color.arancio) }
            PulsantePieno(testo: "Collega Salute", simbolo: "heart.fill", occupato: occupato) {
                occupato = true
                Task {
                    do { try await Motore.s.collega() } catch { errore = error.localizedDescription }
                    occupato = false
                }
            }
            Text("Nel foglio che si apre tocca \u{201C}Attiva tutte\u{201D}.").font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
        .padding(24)
        .background { SfondoVivo(colori: [.corallo]) }
    }
}

struct VistaImpostazioni: View {
    @State private var fc = Preferenze.fcMassima.map { Formati.numero($0) } ?? ""
    @State private var eta = Preferenze.eta.map { Formati.numero($0) } ?? ""
    @FocusState private var scrive: Bool

    var body: some View {
        Form {
            Group {
            Section("Claude e Life") {
                if Rete.s.connesso {
                    LabeledContent("Life", value: Rete.s.daRifare ? "Accesso scaduto" : "Collegata")
                    if Rete.s.daRifare { NavigationLink { Accesso() } label: { Label("Rifai l'accesso", systemImage: "link") } }
                    Toggle("Manda i dati a Claude", isOn: Binding(get: { Invio.s.attivo }, set: { Invio.s.attivo = $0 }))
                    LabeledContent("Ultimo invio", value: statoInvio)
                    Button("Manda adesso", systemImage: "arrow.up.circle") { Task { await Invio.s.manda(subito: true) } }
                    Button("Apri Claude", systemImage: "arrow.up.right.square") { Claude.apri("") }
                    Button("Scollega", role: .destructive) { Rete.s.esci() }
                } else {
                    NavigationLink { Accesso() } label: { Label("Collega Life", systemImage: "link") }
                    Text("Serve perché Claude legga i tuoi dati dalla chat e per vedere qui impegni e allenamenti.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            SezioneAvvisi()
            SezioneCoach()
            Section {
                Toggle("Apple Intelligence", isOn: Binding(get: { Intelligenza.s.attiva }, set: { Intelligenza.s.attiva = $0 }))
                if Intelligenza.s.attiva, let o = Intelligenza.s.ostacolo { Text(o).font(.subheadline) }
            } header: { Text("Di riserva") } footer: {
                Text("Spenta parla solo Claude. Accesa scrive sul telefono, e solo dove Claude non ha ancora scritto.")
            }
            Section {
                HStack {
                    Text("Battito massimo")
                    Spacer()
                    TextField(Formati.numero(Preferenze.fcMassima(eta: Motore.s.storico.eta)), text: $fc).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 70).focused($scrive)
                    Text("bpm").foregroundStyle(.secondary)
                }
                HStack {
                    Text("Età")
                    Spacer()
                    TextField(Motore.s.storico.eta.map { "\(Int($0))" } ?? "-", text: $eta).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 70).focused($scrive)
                    Text("anni").foregroundStyle(.secondary)
                }
            } header: { Text("Tu") } footer: {
                Text("Il battito massimo decide zone e carico. Se lo lasci vuoto uso quello di Life, o lo stimo dall'età. L'età conta solo se in Salute manca la data di nascita.")
            }
            Section("Salute") {
                NavigationLink { PaginaFonti() } label: { Label("Fonti dei dati", systemImage: "antenna.radiowaves.left.and.right") }
                Button("Rivedi i permessi", systemImage: "heart.text.square") { Task { try? await Salute.chiediPermesso(); await Motore.s.aggiorna(subito: true, tutto: true) } }
                Button("Rileggi tutto", systemImage: "arrow.clockwise") { Task { await Motore.s.aggiorna(subito: true, tutto: true) } }
            }
            Section {
                Link("Codice e licenza", destination: URL(string: "https://github.com/napema/perf")!)
            } footer: {
                Text("Punteggi e icone vengono da Gaal Health di Soma Labs, licenza AGPL 3.0. Perf è un'app personale e non è un dispositivo medico.")
            }
            }
            .listRowBackground(Color("Scheda").opacity(0.7))
        }
        .scrollContentBackground(.hidden)
        .background { SfondoVivo(colori: [.lilla]) }
        .navigationTitle("Profilo")
        .toolbarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Fatto") { scrive = false } } }
        .onDisappear { salva() }
    }

    private var statoInvio: String {
        switch Invio.s.stato {
        case .mai: "Non ancora"
        case .manda: "In corso"
        case .fatto(let d): "Alle \(Formati.ora(d))"
        case .errore(let e): e
        }
    }

    private func salva() {
        let prima = (Preferenze.fcMassima, Preferenze.eta)
        Preferenze.fcMassima = Double(fc)
        Preferenze.eta = Double(eta)
        if prima != (Preferenze.fcMassima, Preferenze.eta) { Task { await Motore.s.aggiorna(subito: true) } }
    }
}

private struct SezioneAvvisi: View {
    @State private var accesi = Avvisi.accesi
    @State private var singoli = Dictionary(uniqueKeysWithValues: Avvisi.Tipo.allCases.map { ($0, UserDefaults.standard.object(forKey: "perf.avvisi.\($0.rawValue)") as? Bool ?? true) })
    @State private var negati = false

    var body: some View {
        Section {
            Toggle("Avvisi", isOn: Binding(get: { accesi }, set: { si in
                accesi = si
                Task {
                    let ok = await Avvisi.accendi(si)
                    negati = si && !ok
                    accesi = Avvisi.accesi
                }
            }))
            if accesi {
                ForEach(Avvisi.Tipo.allCases) { t in
                    Toggle(t.nome, isOn: Binding(get: { singoli[t] ?? true }, set: { singoli[t] = $0; Avvisi.imposta(t, $0) }))
                }
            }
            if negati, let u = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link("Attivali nelle Impostazioni di iPhone", destination: u)
            }
        } header: { Text("Avvisi") } footer: {
            Text("Al massimo tre o quattro al giorno, lontani fra loro e dai promemoria di Life. Task e impegni li manda Life. Toccandone uno si apre la sua pagina.")
        }
    }
}

private struct SezioneCoach: View {
    private var c: Coach { .s }

    var body: some View {
        Section {
            LabeledContent("Server di casa", value: c.collegato ? "Acceso" : c.maiVisto ? "Da installare" : "Spento")
            if let v = c.vivo { LabeledContent("Ultimo segnale", value: "\(Formati.giorno(v)) \(Formati.ora(v))") }
            NavigationLink { VistaMemoria() } label: { Label("Cosa sa di te", systemImage: "brain.head.profile") }
            Button("Rifai tutte le analisi", systemImage: "sparkles") { Task { await Letture.s.rianalizza() } }.disabled(!c.collegato || Letture.s.analizza)
            if let e = Letture.s.errore { Text(e).font(.footnote).foregroundStyle(Color.arancio) }
            Button("Controlla adesso", systemImage: "arrow.clockwise") { Task { await c.leggi(); await Letture.s.leggi() } }
        } header: { Text("Claude nell'app") } footer: {
            Text("Claude gira sul tuo server con il tuo abbonamento. Le istruzioni per installarlo sono nella cartella umbrel del codice.")
        }
    }
}

/// Lo stesso account di Life: codice via email, link o password.
struct Accesso: View {
    @Environment(\.dismiss) private var chiudi
    @State private var email = ""
    @State private var codice = ""
    @State private var password = ""
    @State private var modo = Modo.email
    @State private var occupato = false
    @State private var errore: String?

    private enum Modo { case email, codice, password }
    private var pulita: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Pagina(colori: [.azzurro, .lilla]) {
            Vetro {
                Text("Entra con lo stesso account di Life.").font(.subheadline)
                switch modo {
                case .email:
                    campoEmail
                    PulsantePieno(testo: "Inviami il codice", occupato: occupato) {
                        esegui {
                            try await Rete.s.inviaCodice(email: pulita)
                            modo = .codice
                        }
                    }
                    Button("Ho già un codice o un link") { modo = .codice }.font(.subheadline)
                    Button("Uso la password") { modo = .password }.font(.subheadline)
                case .codice:
                    if !email.isEmpty { Text("Ti ho scritto a \(pulita). Scrivi il codice o incolla il link dell'email.").font(.subheadline).foregroundStyle(.secondary) } else { campoEmail }
                    TextField("Codice o link", text: $codice).textContentType(.oneTimeCode).textInputAutocapitalization(.never).autocorrectionDisabled().modifier(Casella())
                    PulsantePieno(testo: "Entra", occupato: occupato) { verifica() }
                    Button("Cambia email") { modo = .email }.font(.subheadline)
                case .password:
                    campoEmail
                    SecureField("Password", text: $password).textContentType(.password).modifier(Casella())
                    PulsantePieno(testo: "Entra", occupato: occupato) { esegui { try await Rete.s.accedi(email: pulita, password: password); await dentro() } }
                    Button("Uso il codice via email") { modo = .email }.font(.subheadline)
                }
                if let errore { Text(errore).font(.footnote).foregroundStyle(Color.arancio) }
            }
        }
        .navigationTitle("Collega Life")
        .toolbarTitleDisplayMode(.inline)
    }

    private var campoEmail: some View {
        TextField("Email", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().modifier(Casella())
    }

    private func verifica() {
        let v = codice.trimmingCharacters(in: .whitespacesAndNewlines)
        esegui {
            if v.lowercased().hasPrefix("http") || v.contains("#") {
                try await Rete.s.verificaLink(v)
            } else {
                try await Rete.s.verificaCodice(email: pulita, codice: v.filter(\.isNumber))
            }
            await dentro()
        }
    }

    private func dentro() async {
        await Diario.s.riprendi()
        await LifeDati.s.aggiorna(subito: true)
        await Invio.s.manda(subito: true)
        toccoRiuscito()
        chiudi()
    }

    private func esegui(_ fai: @escaping () async throws -> Void) {
        occupato = true
        errore = nil
        Task {
            do { try await fai() } catch { errore = error.localizedDescription }
            occupato = false
        }
    }
}

private struct Casella: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.horizontal, 14).frame(height: 48).background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 14))
    }
}
