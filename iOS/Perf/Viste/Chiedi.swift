import SwiftUI

/// Claude con i dati di Perf: si apre l'app Claude con la domanda pronta, e i
/// numeri li legge dal connettore di Life. Nella domanda non c'è nessun dato.
enum Claude {
    /// Una richiesta così com'è, senza chiedere prima di leggere i dati.
    static func apri(diretta: String) {
        guard var c = URLComponents(string: "https://claude.ai/new") else { return }
        c.queryItems = [URLQueryItem(name: "q", value: diretta)]
        if let u = c.url { UIApplication.shared.open(u) }
    }

    static func apri(_ domanda: String) {
        guard var c = URLComponents(string: "https://claude.ai/new") else { return }
        let testo = domanda.isEmpty ? "Come sto oggi e che cosa mi conviene fare?" : domanda
        c.queryItems = [URLQueryItem(name: "q", value: "Usa il connettore Life: chiama lo strumento moduli senza parametri e guarda la voce perf, sono i miei dati di salute e prestazione. Rispondi in italiano: \(testo)")]
        let codificata = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        c.percentEncodedQuery = codificata
        if let u = c.url { UIApplication.shared.open(u) }
    }
}

struct VistaChiedi: View {
    @Environment(\.dismiss) private var chiudi
    @State private var testo = ""
    @FocusState private var attivo: Bool
    private static let fondo = "fondo"
    @AppStorage("perf.chi") private var scelta = ""
    private var ai: Intelligenza { .s }
    private var coach: Coach { .s }

    /// Chi risponde: Claude dal server di casa, o il modello sul telefono.
    private enum Chi: String { case claude, telefono }
    private var chi: Chi { ai.attiva ? Chi(rawValue: scelta) ?? .claude : .claude }

    private struct Riga: Identifiable, Equatable {
        var id: String
        var mio: Bool
        var testo: String
        var errore = false
        var finita = true
        var scelte: [String] = []
    }

    private var righe: [Riga] {
        switch chi {
        case .telefono:
            ai.messaggi.map { m in Riga(id: m.id.uuidString, mio: m.mio, testo: m.testo, errore: m.errore, finita: !(ai.scrive && m.id == ai.messaggi.last?.id)) }
        case .claude:
            coach.scambi.flatMap { x in [Riga(id: x.id, mio: true, testo: x.domanda), Riga(id: x.id + "r", mio: false, testo: x.risposta, errore: x.errore, finita: x.fatto, scelte: x.scelte ?? [])] }
        }
    }

    private var scrive: Bool { chi == .claude ? coach.scrive : ai.scrive }

    private func chiedi(_ t: String) { if chi == .claude { coach.chiedi(t) } else { ai.chiedi(t) } }
    private func ferma() { if chi == .claude { coach.ferma() } else { ai.ferma() } }
    private func ricomincia() { if chi == .claude { coach.ricomincia() } else { ai.ricomincia() } }

    private var sottotitolo: String {
        switch chi {
        case .claude: coach.collegato ? "Claude, dal server di casa" : coach.maiVisto ? "Claude, da installare" : "Claude, server spento"
        case .telefono: ai.ostacolo == nil ? "Apple Intelligence, sul telefono" : "Apple Intelligence non pronta"
        }
    }

    private var idee: [String] {
        if chi == .claude, !Letture.s.domande.isEmpty { return Letture.s.domande }
        return switch Motore.s.oggi?.livello {
        case .recupera: ["Perché il recupero è basso?", "Che cosa faccio oggi per riprendermi?", "Come sono andate le ultime notti?"]
        case .misura: ["Che allenamento va bene oggi?", "Com'è andata la notte?", "Come sta andando la settimana?"]
        case .spingi: ["Come sfrutto al meglio questa giornata?", "Posso fare una seduta dura?", "Come sta andando la settimana?"]
        default: ["Che cosa puoi già dirmi dei miei dati?", "Com'è andata la notte?", "Quanto mi sono mosso questa settimana?"]
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { lettore in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if ai.attiva {
                            Picker("Chi risponde", selection: Binding(get: { chi }, set: { scelta = $0.rawValue })) {
                                Text("Claude").tag(Chi.claude)
                                Text("Sul telefono").tag(Chi.telefono)
                            }
                            .pickerStyle(.segmented)
                        }
                        if righe.isEmpty { inizio }
                        ForEach(righe) { m in bolla(m).id(m.id) }
                        Color.clear.frame(height: 1).id(Self.fondo)
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                // Si apre sull'ultimo messaggio, non sul primo.
                .defaultScrollAnchor(righe.isEmpty ? .top : .bottom, for: .initialOffset)
                .task(id: chi) {
                    guard !righe.isEmpty else { return }
                    lettore.scrollTo(Self.fondo, anchor: .bottom)
                    // Il foglio finisce di salire e la barra in basso prende posto un attimo dopo.
                    try? await Task.sleep(for: .milliseconds(350))
                    if !Task.isCancelled { lettore.scrollTo(Self.fondo, anchor: .bottom) }
                }
                .onChange(of: righe.last) { _, _ in
                    if !righe.isEmpty { withAnimation { lettore.scrollTo(Self.fondo, anchor: .bottom) } }
                }
                .onChange(of: attivo) { _, scrivo in
                    if scrivo, !righe.isEmpty { withAnimation { lettore.scrollTo(Self.fondo, anchor: .bottom) } }
                }
            }
            .background { SfondoVivo(colori: [.corallo]) }
            .safeAreaInset(edge: .bottom) { campo }
            .navigationTitle("Chiedi")
            .navigationSubtitle(sottotitolo)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } }
                if !righe.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { Button("Nuova conversazione", systemImage: "square.and.pencil") { ricomincia() } }
                }
            }
        }
        .onAppear {
            if let b = Giro.s.bozza {
                Giro.s.bozza = nil
                testo = b
                attivo = true
            }
            if let d = Giro.s.domanda {
                Giro.s.domanda = nil
                chiedi(d)
            }
        }
    }

    @ViewBuilder private var inizio: some View {
        if chi == .claude {
            if !Rete.s.connesso {
                Vetro { Label("Prima collega Life dal profilo: è da lì che passano domande e risposte.", systemImage: "link").font(.subheadline) }
            } else if !coach.collegato {
                Vetro {
                    Label(coach.maiVisto ? "Il server di Claude non è ancora installato." : "Il server di Claude non dà segni di vita.", systemImage: "exclamationmark.circle").font(.subheadline)
                    Text("Controlla il servizio coach in Portainer. Intanto puoi aprire l'app Claude.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        } else if let o = ai.ostacolo {
            Vetro {
                Label(o, systemImage: "exclamationmark.circle").font(.subheadline)
                Text("Intanto puoi chiedere a Claude, che legge gli stessi dati.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        Text("Da dove partiamo?").font(.title2.weight(.bold)).padding(.top, 8)
        ForEach(idee, id: \.self) { i in
            Button {
                tocco()
                chiedi(i)
            } label: {
                HStack {
                    Text(i).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "arrow.up").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(16)
                .contentShape(Rectangle())
                .scheda(22, viva: true)
            }
            .buttonStyle(.plain)
        }
        Button {
            tocco()
            Claude.apri("")
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label("Continua con Claude", systemImage: "arrow.up.right.square").font(.subheadline.weight(.semibold))
                Text(Rete.s.connesso ? "Apre la chat di Claude, che legge i dati di Perf dal connettore Life." : "Prima collega Life dal profilo: è da lì che Claude legge i dati.").font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .contentShape(Rectangle())
            .scheda(22, viva: true)
        }
        .buttonStyle(.plain)
        .disabled(!Rete.s.connesso)
    }

    private static func ricco(_ testo: String) -> AttributedString {
        let t = Formati.scritto(testo)
        return (try? AttributedString(markdown: t, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(t)
    }

    @ViewBuilder private func bolla(_ m: Riga) -> some View {
        if m.mio {
            Text(m.testo).font(.body)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(Color.corallo.opacity(0.28), in: .rect(cornerRadius: 22))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 40)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if m.testo.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        if chi == .claude { Text("Claude guarda i tuoi dati").font(.footnote).foregroundStyle(.secondary) }
                    }
                } else {
                    Text(Self.ricco(m.testo)).font(.body).textSelection(.enabled).foregroundStyle(m.errore ? Color.secondary : .primary)
                }
                // Solo sotto l'ultima risposta: quelle di prima sono già state decise.
                if m.finita, !m.scelte.isEmpty, m.id == righe.last?.id { scelte(m.scelte) }
                if !m.testo.isEmpty, m.finita, Rete.s.connesso, chi == .telefono || m.errore {
                    Button("Apri in Claude", systemImage: "arrow.up.right") { Claude.apri(domanda(prima: m)) }.font(.footnote.weight(.medium)).buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 20)
        }
    }

    private func scelte(_ voci: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(voci, id: \.self) { v in
                Button {
                    tocco()
                    chiedi(v)
                } label: {
                    HStack(spacing: 10) {
                        Text(v).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        Image(systemName: "arrow.up").font(.caption.weight(.bold)).foregroundStyle(Color.corallo)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .contentShape(Rectangle())
                    .scheda(20, viva: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
        .transition(.opacity)
    }

    private func domanda(prima m: Riga) -> String {
        guard let i = righe.firstIndex(of: m) else { return "" }
        return righe[..<i].last { $0.mio }?.testo ?? ""
    }

    private var campo: some View {
        HStack(spacing: 10) {
            TextField(chi == .claude ? "Scrivi a Claude" : "Chiedi ai tuoi dati", text: $testo, axis: .vertical)
                .lineLimit(1...4).focused($attivo).submitLabel(.send)
                .onSubmit(manda)
                // In un campo che cresce il tasto della tastiera va a capo e basta: qui deve mandare.
                .onChange(of: testo) { prima, ora in
                    guard ora == prima + "\n" else { return }
                    testo = prima
                    if !prima.isEmpty { manda() }
                }
            Button {
                if scrive { ferma() } else { manda() }
            } label: {
                Image(systemName: scrive ? "stop.fill" : "arrow.up").font(.body.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(Color.corallo, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(!scrive && testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(scrive ? "Ferma" : "Manda")
        }
        .padding(.leading, 18).padding(.trailing, 7).padding(.vertical, 7)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
        .padding(.horizontal, 16).padding(.bottom, 8)
    }

    private func manda() {
        guard !scrive else { return }
        let t = testo
        testo = ""
        tocco()
        chiedi(t)
    }
}
