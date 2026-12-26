import Foundation

/// La giornata in piccolo, che l'app scrive e il widget legge.
struct FotoWidget: Codable, Equatable {
    /// Una misura pronta da mostrare: i testi li prepara l'app.
    struct Misura: Codable, Equatable {
        var valore: String
        var unita = ""
        var nota = ""
        /// Da 0 a 1, per le misure che si riempiono.
        var quota: Double?
        /// Gli ultimi sette giorni, il più vecchio prima.
        var giorni: [Double?] = []
    }

    /// La riserva di energia dall'ultima volta che sei andato a letto.
    struct Carica: Codable, Equatable {
        /// Quanto era piena quando ha smesso di caricarsi.
        var ultima: Int
        var ricaricato: Int
        var consumato: Int
    }

    /// Che cosa dire da una certa ora in poi. Il widget cambia da solo anche se Perf dorme.
    struct Adesso: Codable, Equatable {
        var da: Int
        var a: Int
        var titolo: String
        var testo: String
        var apri: String
        var diClaude: Bool
    }

    var giorno: Date
    var quando: Date
    var recupero: Int?
    var sonno: Int?
    var sforzo: Int?
    var energia: Int?
    var obiettivoDa: Int?
    var obiettivoA: Int?
    var titolo: String
    var seduta: String?
    var sedutaOra: String?
    var aLetto: String?
    var momenti: [Adesso]?
    var carica: Carica?
    /// Per chiave: recupero, sonno, sforzo, stress, carico, riposo, hrv, passi, seduta, letto.
    var misure: [String: Misura]?

    /// Il gruppo si ricava dall'id: chi firma ci aggiunge il team e chiama così anche il gruppo.
    private static var file: URL? {
        let id = Bundle.main.bundleIdentifier ?? "it.life.app.perf"
        let app = Bundle.main.bundleURL.pathExtension == "appex" ? id.split(separator: ".").dropLast().joined(separator: ".") : id
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.\(app)")?.appending(path: "widget.json")
    }

    func adesso(_ d: Date) -> Adesso? {
        let h = Calendar.current.component(.hour, from: d)
        return momenti?.first { $0.da <= h && h < $0.a } ?? momenti?.last
    }

    static func leggi() -> FotoWidget? {
        guard let file, let d = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(FotoWidget.self, from: d)
    }

    /// Vero se è cambiato qualcosa e i widget vanno ridisegnati.
    func scrivi() -> Bool {
        guard let file = Self.file else { return false }
        if var prima = Self.leggi() {
            prima.quando = quando
            if prima == self { return false }
        }
        guard let d = try? JSONEncoder().encode(self) else { return false }
        return (try? d.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    private static let misureEsempio: [String: Misura] = [
        "recupero": Misura(valore: "72", unita: "%", nota: "Oggi puoi spingere", quota: 0.72),
        "sonno": Misura(valore: "7 h 24", nota: "Punteggio 81", quota: 0.81),
        "sforzo": Misura(valore: "34", unita: "%", nota: "Obiettivo da 40 a 60", quota: 0.34),
        "stress": Misura(valore: "28", nota: "Basso", quota: 0.28),
        "carico": Misura(valore: "Produttivo", nota: "1,12 volte il solito", giorni: [31, 33, 34, 38, 37, 40, 42]),
        "riposo": Misura(valore: "51", unita: "bpm", nota: "Di solito da 49 a 54", giorni: [52, 53, 51, 50, 54, 52, 51]),
        "hrv": Misura(valore: "68", unita: "ms", nota: "Di solito da 58 a 76", giorni: [61, 66, 70, 58, 64, 72, 68]),
        "passi": Misura(valore: "8.420", nota: "Media 9.100", giorni: [9200, 7100, 11800, 8800, 9900, 10300, 8420]),
        "seduta": Misura(valore: "17:30", unita: "oggi", nota: "Soglia 3x8 min"),
        "letto": Misura(valore: "23:10", nota: "Ti servono 8 h 05 di sonno"),
    ]

    static let esempio = FotoWidget(giorno: Date(), quando: Date(), recupero: 72, sonno: 81, sforzo: 34, energia: 64, obiettivoDa: 40, obiettivoA: 60,
                                    titolo: "Oggi puoi spingere", seduta: "Soglia 3x8 min", sedutaOra: "17:30", aLetto: "23:10", momenti: [Adesso(da: 0, a: 24, titolo: "Oggi puoi spingere", testo: "Notte buona: fai la soglia come da piano, e pranza entro l'una.", apri: "perf://oggi", diClaude: true)],
                                    carica: Carica(ultima: 92, ricaricato: 58, consumato: 28), misure: misureEsempio)
}
