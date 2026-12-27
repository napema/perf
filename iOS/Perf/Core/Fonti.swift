import Foundation
import HealthKit

/// Da dove arrivano i dati e quando è arrivato l'ultimo. Garmin Connect passa le cose a Salute quando è aperto,
/// Google Health quando si sincronizza: se si fermano, Perf deve accorgersene.
enum Fonti {
    struct Arrivo: Identifiable, Sendable {
        var id: String
        var nome: String
        var oggetto: Oggetto
        var fonte: String?
        var quando: Date?
    }

    /// L'orologio (o il bracciale) visto in Salute, con l'ultimo dato arrivato.
    struct Orologio: Codable, Equatable, Sendable {
        var app: String
        var ultimo: Date

        /// Più di venti ore senza battito né sonno: non è una pausa, è fermo.
        var fermo: Bool { Date().timeIntervalSince(ultimo) > 20 * 3600 }
        var garmin: Bool { app.lowercased().contains("garmin") }
    }

    private static let tipi: [(String, Oggetto, HKSampleType)] = [
        ("Allenamenti", .attivita, HKObjectType.workoutType()),
        ("Sonno", .sonno, HKCategoryType(.sleepAnalysis)),
        ("Battito", .cuore, HKQuantityType(.heartRate)),
        ("Battito a riposo", .cuore, HKQuantityType(.restingHeartRate)),
        ("HRV", .mente, HKQuantityType(.heartRateVariabilitySDNN)),
        ("Passi", .attivita, HKQuantityType(.stepCount)),
        ("Calorie attive", .energia, HKQuantityType(.activeEnergyBurned)),
        ("Respiro", .ambiente, HKQuantityType(.respiratoryRate)),
        ("Ossigeno", .cuore, HKQuantityType(.oxygenSaturation)),
        ("VO2 max", .corpo, HKQuantityType(.vo2Max)),
        ("Peso", .corpo, HKQuantityType(.bodyMass)),
    ]

    static func nome(_ t: HKSampleType) -> String { tipi.first { $0.2 == t }?.0.lowercased() ?? "dato nuovo" }

    private static func fonti(_ tipo: HKSampleType) async -> Set<HKSource> {
        await withCheckedContinuation { c in
            Salute.negozio.execute(HKSourceQuery(sampleType: tipo, samplePredicate: nil) { _, trovate, _ in
                c.resume(returning: trovate ?? [])
            })
        }
    }

    private static func ultimo(_ tipo: HKSampleType, da fonte: HKSource? = nil) async -> HKSample? {
        let filtro = fonte.map { HKQuery.predicateForObjects(from: [$0]) }
        let q = HKSampleQueryDescriptor(predicates: [HKSamplePredicate.sample(type: tipo, predicate: filtro)],
                                        sortDescriptors: [SortDescriptor(\HKSample.endDate, order: .reverse)], limit: 1)
        return (try? await q.result(for: Salute.negozio))?.first
    }

    /// Per ogni misura: chi l'ha scritta per ultimo, e quando.
    static func elenco() async -> [Arrivo] {
        #if DEBUG
        if Prova.inMemoria { let d = await Prova.Memoria.s.ultimi(); return tipi.map { Arrivo(id: $0.0, nome: $0.0, oggetto: $0.1, fonte: d[$0.0] == nil ? nil : "Garmin Connect", quando: d[$0.0]) } }
        #endif
        var esito: [Arrivo] = []
        for (nome, oggetto, tipo) in tipi {
            let s = await ultimo(tipo)
            esito.append(Arrivo(id: nome, nome: nome, oggetto: oggetto, fonte: s?.sourceRevision.source.name, quando: s?.endDate))
        }
        return esito
    }

    static func orologio() async -> Orologio? {
        #if DEBUG
        if Prova.inMemoria { return await Prova.Memoria.s.orologio() }
        #endif
        var trovato: Orologio?
        for tipo in [HKQuantityType(.heartRate), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()] as [HKSampleType] {
            for f in await fonti(tipo) {
                let polso = Polso(f.bundleIdentifier)
                guard polso != .altro else { continue }
                guard let quando = await ultimo(tipo, da: f)?.endDate else { continue }
                if quando > trovato?.ultimo ?? .distantPast { trovato = Orologio(app: polso == .garmin ? "Garmin Connect" : "Google Health", ultimo: quando) }
            }
        }
        return trovato
    }
}
