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
            Section {
                SchedaFitbitProfilo()
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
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

/// La scheda del Fitbit Air in cima al Profilo: batteria, stato e azioni rapide.
private struct SchedaFitbitProfilo: View {
    @State private var aggiorna = false

    private var g: Google { .s }
    private var ble: Bracciale { .s }

    var body: some View {
        let d = g.dati.dispositivo
        let batteria = ble.batteria ?? d?.batteria
        let statoRaw = d?.statoBatteria?.lowercased() ?? ""
        let inCarica = statoRaw.contains("charg")
        let bpm = ble.battito
        let tinta = coloreBatteria(batteria, inCarica: inCarica)
        let statoTesto = testoStato(batteria: batteria, statoRaw: statoRaw, inCarica: inCarica)

        Vetro(spazio: 14) {
            NavigationLink { PaginaFonti() } label: {
                HStack(spacing: 16) {
                    IllustrazioneFitbitAir(batteria: batteria, inCarica: inCarica, live: bpm != nil)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(d?.nome ?? "Fitbit Air").font(.headline).lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(batteria.map { "\($0)%" } ?? "-")
                                .font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                                .foregroundStyle(batteria == nil ? Color.secondary : tinta)
                            if let statoTesto {
                                HStack(spacing: 4) {
                                    if inCarica { Image(systemName: "bolt.fill").font(.caption2) }
                                    Text(statoTesto).font(.caption.weight(.medium))
                                }
                                .foregroundStyle(tinta)
                            }
                        }
                        if let batteria {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.primary.opacity(0.10))
                                    Capsule().fill(tinta).frame(width: max(6, geo.size.width * min(1, max(0, Double(batteria) / 100))))
                                }
                            }
                            .frame(height: 6)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            if let bpm {
                                Label("\(bpm) bpm live", systemImage: "heart.fill")
                                    .font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(Color.verde)
                            }
                            if let u = d?.ultimaSync {
                                Text("Ultima sync: \(Formati.breve(u)), \(Formati.ora(u))")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            } else if let q = g.dati.quando {
                                Text("Controllato: \(Formati.breve(q)), \(Formati.ora(q))")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            } else if g.collegato {
                                Text("In attesa della prima sync").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text("Collega Google per batteria e HRV").font(.caption).foregroundStyle(.secondary)
                            }
                            if let fw = ble.firmware ?? d?.firmware {
                                Text("FW \(fw)").font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                if !g.collegato {
                    NavigationLink { PaginaFonti() } label: {
                        Label("Collega Fitbit", systemImage: "link")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                } else if g.daRifare {
                    NavigationLink { PaginaFonti() } label: {
                        Label("Rifai accesso", systemImage: "exclamationmark.triangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                } else if g.daAmpliare {
                    NavigationLink { PaginaFonti() } label: {
                        Label("Aggiorna permessi", systemImage: "checkmark.shield")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                } else {
                    Button {
                        tocco()
                        aggiorna = true
                        Task {
                            defer { aggiorna = false }
                            await g.aggiorna(subito: true)
                            await Motore.s.aggiorna(subito: true)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if aggiorna {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text("Aggiorna")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .disabled(aggiorna)

                    Button {
                        tocco()
                        AppOrologio.google.apri()
                    } label: {
                        Label("Google Health", systemImage: "arrow.up.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func coloreBatteria(_ b: Int?, inCarica: Bool) -> Color {
        if inCarica { return .verde }
        guard let b else { return .secondary }
        if b <= 20 { return .corallo }
        if b <= 44 { return .ambra }
        return .verde
    }

    private func testoStato(batteria: Int?, statoRaw: String, inCarica: Bool) -> String? {
        if inCarica { return "In carica" }
        if let batteria {
            if batteria <= 20 { return "Batteria bassa" }
            if batteria <= 44 { return "Carica media" }
            return "Carica alta"
        }
        if statoRaw == "low" || statoRaw == "empty" { return "Batteria bassa" }
        if statoRaw == "medium" { return "Carica media" }
        if statoRaw == "high" || statoRaw == "full" { return "Carica alta" }
        return nil
    }
}

/// Silhouette vettoriale del bracciale Fitbit Air senza schermo.
private struct IllustrazioneFitbitAir: View {
    let batteria: Int?
    let inCarica: Bool
    let live: Bool
    @Environment(\.accessibilityReduceMotion) private var riduciMovimento
    @State private var pulsa = false

    private var luce: Color {
        if inCarica || live { return .verde }
        guard let batteria else { return .azzurro }
        if batteria <= 20 { return .corallo }
        if batteria <= 44 { return .ambra }
        return .verde
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [luce.opacity(0.32), .clear], center: .center, startRadius: 6, endRadius: 42))
                .frame(width: 82, height: 82)
            VStack(spacing: -2) {
                cinturino(inAlto: true)
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(esadecimale: 0x353942), Color(esadecimale: 0x181B21), Color(esadecimale: 0x262A33)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 30, height: 48)
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.42), Color.white.opacity(0.08), Color.white.opacity(0.20)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.1
                            )
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.black.opacity(0.36))
                            .frame(width: 18, height: 34)
                    }
                    .overlay(alignment: .top) {
                        Circle()
                            .fill(luce)
                            .frame(width: 4.5, height: 4.5)
                            .shadow(color: luce.opacity(0.9), radius: 3)
                            .scaleEffect((live || inCarica) && pulsa && !riduciMovimento ? 1.35 : 1.0)
                            .opacity((live || inCarica) && pulsa && !riduciMovimento ? 1.0 : 0.85)
                            .padding(.top, 9)
                    }
                    .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                    .zIndex(1)
                cinturino(inAlto: false)
            }
        }
        .frame(width: 72, height: 108)
        .accessibilityHidden(true)
        .task(id: live || inCarica) {
            guard (live || inCarica), !riduciMovimento else { pulsa = false; return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulsa = true }
        }
    }

    private func cinturino(inAlto: Bool) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: inAlto ? 6 : 2,
            bottomLeadingRadius: inAlto ? 2 : 6,
            bottomTrailingRadius: inAlto ? 2 : 6,
            topTrailingRadius: inAlto ? 6 : 2
        )
        .fill(
            LinearGradient(
                colors: [Color(esadecimale: 0x20242C), Color(esadecimale: 0x13161B)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .frame(width: 24, height: 28)
        .overlay {
            VStack(spacing: 3.5) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule().fill(Color.white.opacity(0.06)).frame(width: 18, height: 1)
                }
            }
        }
        .overlay {
            UnevenRoundedRectangle(
                topLeadingRadius: inAlto ? 6 : 2,
                bottomLeadingRadius: inAlto ? 2 : 6,
                bottomTrailingRadius: inAlto ? 2 : 6,
                topTrailingRadius: inAlto ? 6 : 2
            )
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
        }
    }
}
