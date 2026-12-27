import CoreLocation
import Foundation
import HealthKit
import HealthScoring

/// La strada fatta in un allenamento, un punto dopo l'altro.
struct Percorso: Codable, Sendable {
    struct Tappa: Codable, Hashable, Identifiable, Sendable {
        var id: Int
        var lat: Double
        var lon: Double
        var quota: Double?
        var ora: Date
        /// I metri fatti fin qui.
        var metri: Double
        var kmh: Double?
        var fc: Double?
        var luogo: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    }

    /// Un punto com'è stato registrato.
    struct Grezzo: Sendable {
        var lat: Double
        var lon: Double
        var quota: Double?
        var ora: Date
        var fc: Double?
    }

    var tappe: [Tappa]
    /// I metri di dislivello, senza il tremolio del GPS.
    var salita: Double?
    var discesa: Double?

    var quote: (minima: Double, massima: Double)? {
        let q = tappe.compactMap(\.quota)
        guard let a = q.min(), let b = q.max() else { return nil }
        return (a, b)
    }

    /// La tappa in cui comincia ogni chilometro intero.
    var chilometri: [Tappa] {
        guard let totale = tappe.last?.metri, totale >= 1000 else { return [] }
        // Troppi cartelli coprono la strada.
        let passo = totale > 24_000 ? 5 : totale > 12_000 ? 2 : 1
        return stride(from: passo, through: Int(totale / 1000), by: passo).compactMap { n in
            tappe.first { $0.metri >= Double(n) * 1000 }
        }
    }

    init?(_ tutti: [Grezzo], battito: [ScoringTimedValue] = []) {
        let v = tutti.filter { abs($0.lat) <= 90 && abs($0.lon) <= 180 && ($0.lat != 0 || $0.lon != 0) }.sorted { $0.ora < $1.ora }
        guard v.count >= 10 else { return nil }
        // Le distanze si sommano su tutti i punti, poi se ne tiene uno ogni tanto: bastano per disegnare.
        var metri: [Double] = [0]
        metri.reserveCapacity(v.count)
        for (a, b) in zip(v, v.dropFirst()) { metri.append((metri.last ?? 0) + Self.distanza(a, b)) }
        let totale = metri.last ?? 0
        guard totale > 100 else { return nil }
        let quote = Self.lisce(v.map(\.quota))
        let passo = max(8, totale / 700)
        var esito: [Tappa] = []
        var ultimo = -passo, cuore = 0, dietro = 0
        for i in v.indices where metri[i] - ultimo >= passo || i == v.count - 1 {
            ultimo = metri[i]
            // La velocità è quella degli ultimi venti secondi: punto per punto ballerebbe.
            while dietro < i, v[i].ora.timeIntervalSince(v[dietro].ora) > 20 { dietro += 1 }
            let da = max(0, min(dietro, i - 1)), secondi = v[i].ora.timeIntervalSince(v[da].ora)
            let kmh = secondi > 2 ? (metri[i] - metri[da]) / secondi * 3.6 : nil
            while cuore + 1 < battito.count, battito[cuore + 1].start <= v[i].ora { cuore += 1 }
            let vicino = battito.indices.contains(cuore) && abs(battito[cuore].start.timeIntervalSince(v[i].ora)) < 90 ? battito[cuore].value : nil
            esito.append(Tappa(id: esito.count, lat: v[i].lat, lon: v[i].lon, quota: quote[i], ora: v[i].ora, metri: metri[i], kmh: kmh.flatMap { $0 < 90 ? $0 : nil }, fc: v[i].fc ?? vicino))
        }
        tappe = esito
        (salita, discesa) = Self.dislivello(quote.compactMap { $0 })
    }

    /// In metri, sulla sfera: per tratti così corti basta.
    private static func distanza(_ a: Grezzo, _ b: Grezzo) -> Double {
        let r = Double.pi / 180
        let x = (b.lon - a.lon) * r * cos((a.lat + b.lat) / 2 * r), y = (b.lat - a.lat) * r
        return (x * x + y * y).squareRoot() * 6_371_000
    }

    /// Media di qualche punto prima e dopo.
    private static func lisce(_ q: [Double?]) -> [Double?] {
        q.indices.map { i in
            guard q[i] != nil else { return nil }
            let vicini = q[max(0, i - 4)...min(q.count - 1, i + 4)].compactMap { $0 }
            return vicini.isEmpty ? nil : vicini.reduce(0, +) / Double(vicini.count)
        }
    }

    /// Un dislivello conta quando supera i tre metri: sotto è rumore.
    private static func dislivello(_ q: [Double]) -> (Double?, Double?) {
        guard q.count >= 10, var fermo = q.first else { return (nil, nil) }
        var su = 0.0, giu = 0.0
        for x in q where abs(x - fermo) >= 3 {
            if x > fermo { su += x - fermo } else { giu += fermo - x }
            fermo = x
        }
        return (su, giu)
    }

    // MARK: Da dove arriva

    /// Prima Salute, poi il file aggiunto a mano.
    static func leggi(_ a: Allenamento, battito: [ScoringTimedValue]) async -> Percorso? {
        if let p = Percorso(await daSalute(a), battito: battito) { return p }
        return Archivio.leggi(Percorso.self, nome(a))
    }

    private static func nome(_ a: Allenamento) -> String { "percorso-\(Int(a.inizio.timeIntervalSince1970))" }

    private static func daSalute(_ a: Allenamento) async -> [Grezzo] {
        #if DEBUG
        if Prova.inMemoria { return Prova.strada(a).map { Grezzo(lat: $0.lat, lon: $0.lon, quota: $0.quota, ora: $0.ora) } }
        #endif
        guard let uuid = UUID(uuidString: a.id) else { return [] }
        let chi = HKSampleQueryDescriptor(predicates: [HKSamplePredicate.workout(HKQuery.predicateForObject(with: uuid))], sortDescriptors: [SortDescriptor(\HKWorkout.startDate)], limit: 1)
        guard let w = try? await chi.result(for: Salute.negozio).first else { return [] }
        let strade = HKSampleQueryDescriptor(predicates: [HKSamplePredicate.workoutRoute(HKQuery.predicateForObjects(from: w))], sortDescriptors: [SortDescriptor(\HKWorkoutRoute.startDate)])
        var punti: [Grezzo] = []
        for r in (try? await strade.result(for: Salute.negozio)) ?? [] {
            do {
                for try await l in HKWorkoutRouteQueryDescriptor(r).results(for: Salute.negozio) where l.horizontalAccuracy >= 0 && l.horizontalAccuracy < 60 {
                    punti.append(Grezzo(lat: l.coordinate.latitude, lon: l.coordinate.longitude, quota: l.verticalAccuracy >= 0 ? l.altitude : nil, ora: l.timestamp))
                }
            } catch { continue }
        }
        return punti
    }

    /// Un file GPX o TCX, come li esporta il sito di Garmin Connect. Si lega da solo all'allenamento di quell'ora.
    @MainActor
    static func importa(_ file: URL) throws -> Allenamento {
        let aperto = file.startAccessingSecurityScopedResource()
        defer { if aperto { file.stopAccessingSecurityScopedResource() } }
        guard let dati = try? Data(contentsOf: file) else { throw ErroreRete(messaggio: "Non riesco ad aprire il file.") }
        let punti = LettoreTraccia.leggi(dati)
        guard let p = Percorso(punti), let da = p.tappe.first?.ora, let a = p.tappe.last?.ora else { throw ErroreRete(messaggio: "In questo file non c'è una traccia GPS. Serve un GPX o un TCX.") }
        let vicini = Motore.s.storico.allenamenti.filter { min($0.fine, a).timeIntervalSince(max($0.inizio, da)) > 120 }
        guard let suo = vicini.max(by: { min($0.fine, a).timeIntervalSince(max($0.inizio, da)) < min($1.fine, a).timeIntervalSince(max($1.inizio, da)) }) else {
            throw ErroreRete(messaggio: "In Salute non c'è un allenamento a quell'ora: \(Formati.giorno(da).lowercased()), \(Formati.ora(da)).")
        }
        Archivio.scrivi(p, nome(suo))
        return suo
    }
}

/// Legge i punti di un GPX o di un TCX.
private final class LettoreTraccia: NSObject, XMLParserDelegate {
    private var punti: [Percorso.Grezzo] = []
    private var lat: Double?, lon: Double?, quota: Double?, fc: Double?
    private var ora: Date?
    private var testo = ""
    private var nelBattito = false

    static func leggi(_ dati: Data) -> [Percorso.Grezzo] {
        let l = LettoreTraccia(), x = XMLParser(data: dati)
        x.delegate = l
        x.parse()
        return l.punti
    }

    private static func data(_ t: String) -> Date? {
        (try? Date(t, strategy: .iso8601)) ?? (try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    /// Senza il prefisso: "gpxtpx:hr" diventa "hr".
    private func corto(_ n: String) -> String { (n.split(separator: ":").last.map(String.init) ?? n).lowercased() }

    func parser(_ parser: XMLParser, didStartElement nome: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        testo = ""
        switch corto(nome) {
        case "trkpt", "trackpoint":
            (lat, lon, quota, fc, ora) = (a["lat"].flatMap(Double.init), a["lon"].flatMap(Double.init), nil, nil, nil)
        case "heartratebpm": nelBattito = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { testo += s }

    func parser(_ parser: XMLParser, didEndElement nome: String, namespaceURI: String?, qualifiedName: String?) {
        let t = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        switch corto(nome) {
        case "ele", "altitudemeters": quota = Double(t)
        case "time": ora = Self.data(t)
        case "hr": fc = Double(t)
        case "latitudedegrees": lat = Double(t)
        case "longitudedegrees": lon = Double(t)
        case "value" where nelBattito: fc = Double(t)
        case "heartratebpm": nelBattito = false
        case "trkpt", "trackpoint":
            if let lat, let lon, let ora { punti.append(Percorso.Grezzo(lat: lat, lon: lon, quota: quota, ora: ora, fc: fc)) }
        default: break
        }
        testo = ""
    }
}
