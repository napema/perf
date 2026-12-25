import Foundation

/// La giornata in piccolo, che l'app scrive e il widget legge.
struct FotoWidget: Codable, Equatable {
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
    var consiglio: String?
    var consiglioDiClaude = false

    /// Il gruppo si ricava dall'id: chi firma ci aggiunge il team e chiama così anche il gruppo.
    private static var file: URL? {
        let id = Bundle.main.bundleIdentifier ?? "it.life.app.perf"
        let app = Bundle.main.bundleURL.pathExtension == "appex" ? id.split(separator: ".").dropLast().joined(separator: ".") : id
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.\(app)")?.appending(path: "widget.json")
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

    static let esempio = FotoWidget(giorno: Date(), quando: Date(), recupero: 72, sonno: 81, sforzo: 34, energia: 64, obiettivoDa: 40, obiettivoA: 60,
                                    titolo: "Oggi puoi spingere", seduta: "Soglia 3x8 min", sedutaOra: "17:30", aLetto: "23:10", consiglio: "Notte buona: fai la seduta come da piano, e stasera a letto presto.", consiglioDiClaude: true)
}
