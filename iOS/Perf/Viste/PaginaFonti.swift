import AuthenticationServices
import SwiftUI
import UIKit

/// L'app che porta i dati dell'orologio in Salute.
enum AppOrologio: String, CaseIterable, Identifiable {
    case garmin = "Garmin Connect", google = "Google Health"

    var id: String { rawValue }
    static var tua: AppOrologio { AppOrologio(rawValue: Preferenze.appOrologio) ?? .garmin }

    private var indirizzi: [String] {
        switch self {
        case .garmin: ["garminconnect://", "gcm-ciq://", "https://connect.garmin.com/modern/"]
        case .google: ["fitbit://", "https://health.google.com/"]
        }
    }

    /// Che cosa controllare quando a Salute non arriva più niente.
    var passi: [String] {
        switch self {
        case .garmin: [
            "Apri Garmin Connect e lascialo aperto finché l'orologio ha finito.",
            "In Garmin Connect cerca nelle impostazioni le app collegate, poi Apple Salute, e controlla che sia attiva. Se lo è già, spegnila e riaccendila.",
            "In Impostazioni di iPhone, App, Salute, Accesso dati e dispositivi, Connect: attiva tutto quello che può scrivere.",
        ]
        case .google: [
            "Apri Google Health e aspetta che il bracciale finisca di sincronizzare.",
            "In Google Health tocca l'icona dei dispositivi in alto a sinistra, poi le app partner, poi Apple Salute, e accendila: di norma è spenta.",
            "In Impostazioni di iPhone, App, Salute, Accesso dati e dispositivi, Google Health: attiva tutto quello che può scrivere.",
            "Vieni dal Garmin? Per tre notti portali tutti e due: Perf allinea il passato e il recupero non fa salti.",
        ]
        }
    }

    var manca: String {
        switch self {
        case .garmin: "Garmin non passa a Salute HRV, respiro, ossigeno e VO2 max."
        case .google: "Google Health passa a Salute sonno, battito, passi, allenamenti e parametri della notte, ma non la HRV: quella arriva con il collegamento diretto qui sotto."
        }
    }

    /// Apre l'app. Se il telefono non conosce l'indirizzo dell'app, apre la pagina web.
    @MainActor
    func apri() {
        Task {
            for indirizzo in indirizzi {
                if let u = URL(string: indirizzo), await UIApplication.shared.open(u) { return }
            }
        }
    }
}

/// Life non accetta più l'accesso: finché non si rifà, Claude non vede i numeri nuovi.
struct AvvisoAccesso: View {
    var body: some View {
        Vetro {
            Label("Rifai l'accesso a Life", systemImage: "person.crop.circle.badge.exclamationmark").font(.headline).foregroundStyle(Color.arancio)
            Text("È scaduto: finché non rientri Claude non vede i numeri nuovi.").font(.subheadline)
            NavigationLink("Accedi") { Accesso() }.buttonStyle(.glassProminent).font(.subheadline.weight(.medium))
        }
    }
}

/// L'avviso in cima a Oggi quando l'orologio non manda più niente.
struct AvvisoOrologio: View {
    let orologio: Fonti.Orologio

    var body: some View {
        Vetro {
            Label("\(orologio.app) è fermo dal \(Formati.breve(orologio.ultimo))", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                .font(.headline).foregroundStyle(Color.arancio)
            Text("Da allora a Salute non arrivano notte, battito e corse. Apri \(orologio.app), aspetta che finisca di sincronizzare e torna qui.")
                .font(.subheadline)
            HStack(spacing: 10) {
                if let app = AppOrologio(rawValue: orologio.app) {
                    Button("Apri \(app.rawValue)") { tocco(); app.apri() }.buttonStyle(.glassProminent)
                }
                NavigationLink("Non basta?") { PaginaFonti() }.buttonStyle(.glass)
            }
            .font(.subheadline.weight(.medium))
        }
    }
}

/// Una corsa che ha visto solo il Fitbit: lo sport è del Garmin, quindi non conta finché non arriva la sua.
struct AvvisoAtteso: View {
    let a: Allenamento
    @Binding var visto: String

    var body: some View {
        Vetro {
            HStack(alignment: .firstTextBaseline) {
                Label("\(a.nome): manca quella del Garmin", systemImage: a.simbolo).font(.headline).foregroundStyle(Color.arancio)
                Spacer(minLength: 8)
                Button("Nascondi", systemImage: "xmark") { tocco(); withAnimation(.snappy) { visto = a.id } }
                    .labelStyle(.iconOnly).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).buttonStyle(.plain)
            }
            Text("\(Formati.giorno(a.inizio)), \(Formati.ora(a.inizio)). L'ha vista solo il Fitbit, quindi non conta ancora.").font(.subheadline)
            Button("Apri Garmin Connect") { tocco(); AppOrologio.garmin.apri() }.buttonStyle(.glassProminent).font(.subheadline.weight(.medium))
        }
    }
}

/// Chi scrive ogni misura in Salute, e quando l'ha fatto l'ultima volta.
struct PaginaFonti: View {
    @State private var elenco: [Fonti.Arrivo] = []
    @State private var letto = false
    @State private var app = AppOrologio.tua

    var body: some View {
        Pagina(colori: [.arancio, .azzurro]) {
            Vetro {
                Intestazione(oggetto: .cuore, titolo: "Se mancano corse o notti")
                Picker("App", selection: $app) { ForEach(AppOrologio.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                ForEach(Array(app.passi.enumerated()), id: \.offset) { passo($0.offset + 1, $0.element) }
                Button("Apri \(app.rawValue)") { tocco(); app.apri() }.buttonStyle(.glassProminent)
                Text(app == .garmin ? "\(app.manca) La HRV della notte puoi scriverla tu da Registra." : app.manca).font(.caption).foregroundStyle(.secondary)
            }
            if app == .google || Google.s.collegato { CollegaFitbit() }
            if app == .google || Google.s.collegato || Bracciale.s.connesso { SchedaBracciale() }
            DaChiusa()
            Sezione(titolo: "Ultimo dato in Salute") {
                Vetro(spazio: 14) {
                    if !letto { ProgressView() }
                    ForEach(elenco) { a in
                        HStack(spacing: 12) {
                            Icona3D(oggetto: a.oggetto, misura: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.nome).font(.subheadline.weight(.medium))
                                Text(a.fonte ?? "Nessuna app lo scrive").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Text(a.quando.map { "\(Formati.breve($0)), \(Formati.ora($0))" } ?? "-")
                                .font(.footnote.weight(.medium)).monospacedDigit()
                                .foregroundStyle(a.quando.map { Date().timeIntervalSince($0) < 36 * 3600 } == true ? Color.verde : .secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .refreshable { await leggi() }
        .navigationTitle("Fonti dei dati")
        .toolbarTitleDisplayMode(.inline)
        .task { await leggi() }
    }

    private func leggi() async {
        elenco = await Fonti.elenco()
        letto = true
    }

    private func passo(_ n: Int, _ testo: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.subheadline.weight(.bold)).foregroundStyle(Color.arancio)
            Text(testo).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Il Fitbit senza passare da Salute: la HRV, e la notte quando Salute è in ritardo.
private struct CollegaFitbit: View {
    @Environment(\.webAuthenticationSession) private var accesso
    @State private var codice = ""
    @State private var occupato = false
    @State private var errore: String?
    @State private var toglie = false

    private var g: Google { .s }

    var body: some View {
        Sezione(titolo: "Fitbit, collegamento diretto") {
            Vetro(spazio: 12) {
                if g.collegato {
                    HStack {
                        Label(g.daRifare ? "Accesso scaduto" : "Collegato", systemImage: g.daRifare ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.headline).foregroundStyle(g.daRifare ? Color.arancio : .verde)
                        Spacer(minLength: 4)
                        if let q = g.dati.quando { Text("\(Formati.breve(q)), \(Formati.ora(q))").font(.footnote).monospacedDigit().foregroundStyle(.secondary) }
                    }
                    if let d = g.dati.dispositivo {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: iconaBatteria(d.batteria, stato: d.statoBatteria))
                                    .foregroundStyle(coloreBatteria(d.batteria, stato: d.statoBatteria))
                                Text(d.nome).font(.subheadline.weight(.semibold))
                                Spacer(minLength: 4)
                                if let b = d.batteria {
                                    Text("\(b)%").font(.subheadline.weight(.semibold)).monospacedDigit()
                                        .foregroundStyle(coloreBatteria(b, stato: d.statoBatteria))
                                } else if let s = d.statoBatteria {
                                    Text(["high": "Carica", "medium": "A metà", "low": "Quasi scarica", "empty": "Scarica"][s.lowercased()] ?? s).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            HStack(spacing: 12) {
                                if let u = d.ultimaSync {
                                    Text("Sincronizzato \(Formati.breve(u)), \(Formati.ora(u))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                }
                                if let fw = d.firmware {
                                    Text("Versione \(fw)").font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    if g.daAmpliare && !g.daRifare {
                        Text("Mancano dei permessi: batteria, passi e VO2 max.").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let e = errore ?? g.errore { Text(e).font(.subheadline) }
                    HStack(spacing: 10) {
                        if g.daRifare {
                            Button("Rifai l'accesso") { collega(g.accesso?.cliente ?? "") }.buttonStyle(.glassProminent)
                        } else if g.daAmpliare {
                            Button("Aggiorna permessi Google") { collega(g.accesso?.cliente ?? "") }.buttonStyle(.glassProminent)
                        } else {
                            Button("Aggiorna ora") {
                                tocco()
                                occupato = true
                                Task {
                                    defer { occupato = false }
                                    await g.aggiorna(subito: true)
                                    await Motore.s.aggiorna(subito: true, google: false)
                                }
                            }.buttonStyle(.glass)
                        }
                        Button("Scollega", role: .destructive) { toglie = true }.buttonStyle(.glass)
                    }
                    .font(.subheadline.weight(.medium)).disabled(occupato)
                } else {
                    Text("Per avere HRV, sonno, battito e batteria direttamente da Google.").font(.subheadline)
                    TextField("Codice cliente di Google", text: $codice, axis: .vertical)
                        .font(.footnote.monospaced()).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .padding(14).background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 14))
                    if let errore { Text(errore).font(.footnote).foregroundStyle(Color.arancio) }
                    PulsantePieno(testo: "Collega Google", simbolo: "link", occupato: occupato) {
                        if let c = Google.cliente(codice) { collega(c) } else { errore = "Il codice finisce con .apps.googleusercontent.com: copialo intero." }
                    }
                }
            }
            Spiega(titolo: "Dove trovo il codice", testo: "Una volta sola, da console.cloud.google.com con l'account del Fitbit:\n1. Crea un progetto e abilita Google Health API.\n2. In Google Auth Platform crea l'app, tipo Esterno.\n3. In Pubblico tocca Pubblica app: se resta in prova l'accesso scade ogni sette giorni.\n4. In Client crea un client iOS, con ID pacchetto it.life.app.perf, e copia il suo ID.\nGoogle dirà che l'app non è verificata: è la tua, vai avanti e spunta tutte le voci.")
        }
        .confirmationDialog("Scollegare il Fitbit?", isPresented: $toglie, titleVisibility: .visible) {
            Button("Scollega", role: .destructive) { g.scollega() }
        } message: { Text("La HRV smette di arrivare. Il resto continua da Salute.") }
    }

    private func collega(_ cliente: String) {
        let r = Google.Richiesta(cliente: cliente)
        guard !occupato, let u = r.indirizzo else { return }
        (occupato, errore) = (true, nil)
        Task {
            defer { occupato = false }
            do {
                let ritorno = try await accesso.authenticate(using: u, callback: .customScheme(Google.schema(cliente)), additionalHeaderFields: [:])
                try await g.concludi(r, ritorno)
            } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            } catch { errore = error.localizedDescription }
        }
    }
    private func iconaBatteria(_ b: Int?, stato: String?) -> String {
        if let b {
            if b >= 75 { return "battery.100percent" }
            if b >= 50 { return "battery.75percent" }
            if b >= 25 { return "battery.50percent" }
            return "battery.25percent"
        }
        return stato?.lowercased() == "low" || stato?.lowercased() == "empty" ? "battery.25percent" : "battery.75percent"
    }

    private func coloreBatteria(_ b: Int?, stato: String?) -> Color {
        if let b { return b <= 20 ? .arancio : b <= 40 ? .ambra : .verde }
        return stato?.lowercased() == "low" || stato?.lowercased() == "empty" ? .arancio : .verde
    }
}

/// Lettura Bluetooth diretta e facoltativa del Fitbit Air (battito live 1 Hz, batteria e firmware).
private struct SchedaBracciale: View {
    private var b: Bracciale { .s }

    var body: some View {
        Sezione(titolo: "Bracciale via Bluetooth") {
            Vetro(spazio: 12) {
                HStack {
                    Label(b.stato.testo, systemImage: b.connesso ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                        .font(.headline)
                        .foregroundStyle(b.connesso ? Color.verde : .secondary)
                    Spacer(minLength: 4)
                    if let seg = b.segnale { Text(seg).font(.caption).foregroundStyle(.secondary) }
                }
                if b.connesso || b.battito != nil || b.batteria != nil {
                    HStack(spacing: 16) {
                        if let bpm = b.battito {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Image(systemName: "heart.fill").foregroundStyle(Color.corallo)
                                Text("\(bpm)").font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                                Text("bpm").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if let bat = b.batteria {
                            HStack(spacing: 5) {
                                Image(systemName: bat <= 20 ? "battery.25percent" : "battery.100percent")
                                    .foregroundStyle(bat <= 20 ? Color.arancio : .verde)
                                Text("\(bat)%").font(.subheadline.weight(.semibold)).monospacedDigit()
                            }
                        }
                        Spacer(minLength: 0)
                        if let fw = b.firmware { Text("Versione \(fw)").font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                    }
                }
                HStack(spacing: 10) {
                    if b.stato == .spento || b.stato == .nonPronto {
                        Button("Collega via Bluetooth") { tocco(); b.avvia() }.buttonStyle(.glassProminent)
                    } else if case .errore = b.stato {
                        Button("Riprova") { tocco(); b.avvia() }.buttonStyle(.glassProminent)
                    } else {
                        Button("Disconnetti", role: .destructive) { tocco(); b.ferma() }.buttonStyle(.glass)
                    }
                }
                .font(.subheadline.weight(.medium))
            }
            Spiega(titolo: "Come funziona il Bluetooth diretto", testo: "Per vedere il battito in diretta ogni secondo, attiva Condividi battito nelle impostazioni del Fitbit Air dentro Google Health. Quando Perf va in sottofondo si scollega subito così Google Health continua a sincronizzare. Gli aggiornamenti firmware restano nell'app Google Health.")
        }
    }
}
struct InvitoFitbit: View {
    @Binding var rimandata: Bool

    var body: some View {
        Vetro(spazio: 10) {
            Label("Il Fitbit c'è. Manca la HRV", systemImage: "waveform.path.ecg").font(.subheadline.weight(.semibold))
            HStack {
                NavigationLink("Collega") { PaginaFonti() }.buttonStyle(.glassProminent)
                Button("Non mi serve") { tocco(); withAnimation { rimandata = true } }.buttonStyle(.glass)
            }
            .font(.subheadline)
        }
    }
}

/// Google non accetta più l'accesso: la HRV si è fermata.
struct AvvisoGoogle: View {
    var body: some View {
        Vetro {
            Label("Rifai l'accesso a Google", systemImage: "person.crop.circle.badge.exclamationmark").font(.headline).foregroundStyle(Color.arancio)
            Text("È scaduto: finché non rientri la HRV del Fitbit non arriva.").font(.subheadline)
            NavigationLink("Sistema") { PaginaFonti() }.buttonStyle(.glassProminent).font(.subheadline.weight(.medium))
        }
    }
}

/// Se Perf si aggiorna da sola, con le prove: le ultime volte che è successo.
private struct DaChiusa: View {
    @State private var tutte = false

    private var stato: (String, Color) {
        if let u = Registro.s.ultimaDaChiusa { return ("Funziona: l'ultima volta \(Formati.giorno(u.quando).lowercased()) alle \(Formati.ora(u.quando)).", .verde) }
        if UserDefaults.standard.object(forKey: Salute.sottofondo) as? Bool == false { return ("iOS non lo permette con questa firma: usa Aggiorna Perf in Comandi rapidi.", .arancio) }
        return ("Accesa. Non è ancora successo: iOS decide quando, e a telefono bloccato Salute non risponde.", .secondary)
    }

    var body: some View {
        let voci = Registro.s.voci
        Sezione(titolo: "Aggiornamento da chiusa") {
            Vetro(spazio: 12) {
                Text(stato.0).font(.subheadline).foregroundStyle(stato.1 == .secondary ? Color.primary : stato.1)
                ForEach(voci.prefix(tutte ? 40 : 4)) { v in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: v.riuscita ? (v.daChiusa ? "moon.zzz.fill" : "iphone") : "lock.fill").font(.caption).foregroundStyle(.secondary).frame(width: 18)
                        Text(v.riuscita ? v.perche.primaMaiuscola : "Telefono bloccato").font(.footnote).lineLimit(1)
                        Spacer(minLength: 4)
                        Text("\(Formati.breve(v.quando)), \(Formati.ora(v.quando))").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if voci.count > 4 { Button(tutte ? "Mostra meno" : "Mostra tutte") { withAnimation { tutte.toggle() } }.font(.footnote) }
            }
            Spiega(titolo: "Che cosa la tiene sveglia", testo: "Perf si aggiorna quando in Salute arriva un dato nuovo, e quando usi il telefono se hai l'automazione Segna uso telefono. Non serve altro.\n\nLa fermano tre cose:\n1. Chiudere Perf o l'app dell'orologio scorrendole via.\n2. Il risparmio energetico.\n3. Aggiornamento app in background spento, in Impostazioni, Generali.\n\nA telefono bloccato Salute non si legge: i dati entrano appena lo sblocchi.")
        }
    }
}
