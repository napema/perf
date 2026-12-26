import SwiftUI
import UIKit

enum GarminConnect {
    /// Apre l'app. Se il telefono non conosce l'indirizzo dell'app, apre la pagina di Garmin.
    @MainActor
    static func apri() {
        Task {
            for indirizzo in ["garminconnect://", "gcm-ciq://", "https://connect.garmin.com/modern/"] {
                if let u = URL(string: indirizzo), await UIApplication.shared.open(u) { return }
            }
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
                if orologio.garmin {
                    Button("Apri Garmin Connect") { tocco(); GarminConnect.apri() }.buttonStyle(.glassProminent)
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

    var body: some View {
        Pagina(colori: [.arancio, .azzurro]) {
            Vetro {
                Intestazione(oggetto: .cuore, titolo: "Se mancano corse o notti")
                passo(1, "Apri Garmin Connect e lascialo aperto finché l'orologio ha finito. A Salute scrive solo quando è aperto.")
                passo(2, "In Garmin Connect cerca nelle impostazioni le app collegate, poi Apple Salute, e controlla che sia attiva. Se lo è già, spegnila e riaccendila.")
                passo(3, "In Impostazioni di iPhone, App, Salute, Accesso dati e dispositivi, Connect: attiva tutto quello che può scrivere.")
                Button("Apri Garmin Connect") { tocco(); GarminConnect.apri() }.buttonStyle(.glassProminent)
                Text("Quando lo riattivi, Garmin può non rimandare tutto quello che è successo mentre era spento.").font(.caption).foregroundStyle(.secondary)
            }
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
            if let sveglia = UserDefaults.standard.object(forKey: Salute.sottofondo) as? Bool {
                Text(sveglia ? "Perf si aggiorna anche da chiusa, quando a Salute arriva un dato." : "iOS non lascia aggiornare Perf da chiusa: i conti si rifanno quando la apri.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            Text("Garmin non passa a Salute HRV, respiro, ossigeno e VO2 max. La HRV della notte puoi scriverla tu da Registra: entra nel recupero.")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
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
