import SwiftUI

/// Claude con i dati di Perf: si apre l'app Claude con la domanda pronta, e i
/// numeri li legge dal connettore di Life. Nella domanda non c'è nessun dato.
enum Claude {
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
    private var ai: Intelligenza { .s }

    private var idee: [String] {
        switch Motore.s.oggi?.livello {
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
                        if ai.messaggi.isEmpty { inizio }
                        ForEach(ai.messaggi) { m in bolla(m).id(m.id) }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: ai.messaggi.last?.testo) { _, _ in
                    if let id = ai.messaggi.last?.id { withAnimation { lettore.scrollTo(id, anchor: .bottom) } }
                }
            }
            .background { SfondoVivo(colori: [.corallo, .lilla, .azzurro]) }
            .safeAreaInset(edge: .bottom) { campo }
            .navigationTitle("Chiedi")
            .navigationSubtitle(ai.ostacolo == nil ? "Apple Intelligence, sul telefono" : "Apple Intelligence non pronta")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi", systemImage: "xmark") { chiudi() } }
                if !ai.messaggi.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { Button("Nuova conversazione", systemImage: "square.and.pencil") { ai.ricomincia() } }
                }
            }
        }
        .onAppear {
            if let d = Giro.s.domanda {
                Giro.s.domanda = nil
                ai.chiedi(d)
            }
        }
    }

    @ViewBuilder private var inizio: some View {
        if let o = ai.ostacolo {
            Vetro(tinta: .ambra) {
                Label(o, systemImage: "exclamationmark.circle").font(.subheadline)
                Text("Intanto puoi chiedere a Claude, che legge gli stessi dati.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        Text("Da dove partiamo?").font(.title2.weight(.bold)).padding(.top, 8)
        ForEach(idee, id: \.self) { i in
            Button {
                tocco()
                ai.chiedi(i)
            } label: {
                HStack {
                    Text(i).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "arrow.up").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(16)
                .contentShape(Rectangle())
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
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
            .glassEffect(.regular.tint(Color.corallo.opacity(0.18)).interactive(), in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .disabled(!Rete.s.connesso)
    }

    @ViewBuilder private func bolla(_ m: Intelligenza.Messaggio) -> some View {
        if m.mio {
            Text(m.testo).font(.body)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .glassEffect(.regular.tint(Color.corallo.opacity(0.35)), in: .rect(cornerRadius: 22))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 40)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if m.testo.isEmpty { ProgressView() } else {
                    Text(m.testo).font(.body).textSelection(.enabled).foregroundStyle(m.errore ? Color.secondary : .primary)
                }
                if !m.testo.isEmpty, !ai.scrive || m.id != ai.messaggi.last?.id, Rete.s.connesso {
                    Button("Chiedilo a Claude", systemImage: "arrow.up.right") { Claude.apri(domanda(prima: m)) }.font(.footnote.weight(.medium)).buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 20)
        }
    }

    private func domanda(prima m: Intelligenza.Messaggio) -> String {
        guard let i = ai.messaggi.firstIndex(of: m) else { return "" }
        return ai.messaggi[..<i].last { $0.mio }?.testo ?? ""
    }

    private var campo: some View {
        HStack(spacing: 10) {
            TextField("Chiedi ai tuoi dati", text: $testo, axis: .vertical)
                .lineLimit(1...4).focused($attivo).submitLabel(.send)
                .onSubmit(manda)
            Button {
                if ai.scrive { ai.ferma() } else { manda() }
            } label: {
                Image(systemName: ai.scrive ? "stop.fill" : "arrow.up").font(.body.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(Color.corallo, in: .circle)
            }
            .buttonStyle(.plain)
            .disabled(!ai.scrive && testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel(ai.scrive ? "Ferma" : "Manda")
        }
        .padding(.leading, 18).padding(.trailing, 7).padding(.vertical, 7)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
        .padding(.horizontal, 16).padding(.bottom, 8)
    }

    private func manda() {
        let t = testo
        testo = ""
        tocco()
        ai.chiedi(t)
    }
}
