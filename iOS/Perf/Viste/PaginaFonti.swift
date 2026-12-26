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
            "In Google Health vai in Collegamenti, App e servizi, Apple Salute, e accendila: di norma è spenta.",
            "In Impostazioni di iPhone, App, Salute, Accesso dati e dispositivi, Google Health: attiva tutto quello che può scrivere.",
        ]
        }
    }

    var manca: String {
        switch self {
        case .garmin: "Garmin non passa a Salute HRV, respiro, ossigeno e VO2 max."
        case .google: "Google Health passa a Salute sonno, battito, passi, allenamenti e parametri della notte, ma non la HRV."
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
                Text("\(app.manca) La HRV della notte puoi scriverla tu da Registra.").font(.caption).foregroundStyle(.secondary)
            }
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

/// Se Perf si aggiorna da sola, con le prove: le ultime volte che è successo.
private struct DaChiusa: View {
    @State private var tutte = false

    private var stato: (String, Color) {
        if let u = Registro.s.ultimaDaChiusa { return ("Funziona: l'ultima volta \(Formati.giorno(u.quando).lowercased()) alle \(Formati.ora(u.quando)).", .verde) }
        if UserDefaults.standard.object(forKey: Salute.sottofondo) as? Bool == false { return ("iOS non lo permette con questa firma: usa l'automazione qui sotto.", .arancio) }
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
            Spiega(titolo: "Per avere la notte pronta appena sveglio", testo: "Una volta sola, in Comandi rapidi:\n1. Automazione, Nuova, Sveglia, quando la fermi, Esegui subito.\n2. Aggiungi Apri app, con l'app dell'orologio.\n3. Aggiungi Attendi, 30 secondi.\n4. Aggiungi Aggiorna Perf.\nFunziona se la sveglia la fermi dal telefono. Se la fermi dal polso scegli App, quando chiudi l'app dell'orologio, e solo Aggiorna Perf.")
        }
    }
}
