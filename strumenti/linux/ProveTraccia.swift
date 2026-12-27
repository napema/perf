import Foundation
import HealthKit
import HealthScoring
import Testing
@testable import Perf

/// Un allenamento guardato da vicino: chilometri, passo, cadenza, recupero del battito e strada.
@Suite("Dentro un allenamento", .serialized)
@MainActor
struct ProveTraccia {
    let a = Finti.corsa(Finti.giorno("2026-12-10"), minuti: 40, km: 8)

    /// Un valore ogni tanti secondi, per tutto l'allenamento e oltre.
    nonisolated static func fila(_ da: Date, _ minuti: Double, ogni s: Double, _ v: @escaping (Double) -> Double) -> [ScoringTimedValue] {
        stride(from: 0, to: minuti * 60, by: s).map { ScoringTimedValue(start: da.addingTimeInterval($0), end: da.addingTimeInterval($0 + s), value: v($0)) }
    }

    @Test("Otto chilometri a cinque minuti l'uno: otto righe, passo giusto, cadenza e watt")
    func corsa() async throws {
        let da = a.inizio, fine = a.fine
        let t = await Salute.$minuti.withValue({ m, x, y in
            guard m == .battito else { return [] }
            return Self.fila(da, 43, ogni: 5) { s in s <= 2400 ? 150 : max(110, 150 - (s - 2400) / 2) }.filter { $0.start >= x && $0.start <= y }
        }) {
            await Salute.$tratti.withValue({ n in
                switch n {
                case .distanceWalkingRunning: Self.fila(da, 40, ogni: 10) { _ in 1000.0 / 30 }
                case .stepCount: Self.fila(da, 40, ogni: 60) { _ in 172 }
                case .runningPower: Self.fila(da, 40, ogni: 30) { _ in 240 }
                }
            }) { await Traccia.leggi(a) }
        }
        #expect(t.chilometri.count == 8, "\(t.chilometri)")
        for k in t.chilometri { #expect(abs(k.passo - 300) < 2 && k.fc == 150, "\(k)") }
        #expect(t.velocita.allSatisfy { abs($0.valore - 12) < 0.2 } && !t.velocita.isEmpty)
        #expect(abs((t.cadenzaMedia ?? 0) - 172) < 1 && t.potenzaMedia == 240)
        #expect(abs(t.zone.reduce(0, +) - a.fine.timeIntervalSince(a.inizio)) < 70, "\(t.zone)")
        let r = try #require(t.recupero)
        #expect(r.da == 150 && r.calo > 20 && r.calo < 40, "\(r)")
        #expect(t.battito.allSatisfy { $0.ora >= da.addingTimeInterval(-60) && $0.ora <= fine })
    }

    @Test("L'ultimo pezzo di chilometro si conta per quello che è, e un dato solo non diventa un ritmo")
    func resti() async {
        var corta = a
        corta.km = 2.5
        let da = a.inizio, c = corta
        let t = await Salute.$tratti.withValue({ n in n == .distanceWalkingRunning ? Self.fila(da, 12.5, ogni: 10) { _ in 1000.0 / 30 } : [] }) { await Traccia.leggi(c) }
        #expect(t.chilometri.count == 3 && abs((t.chilometri.last?.km ?? 0) - 0.5) < 0.01 && abs((t.chilometri.last?.passo ?? 0) - 300) < 3, "\(t.chilometri)")
        let uno = await Salute.$tratti.withValue({ n in n == .distanceWalkingRunning ? [ScoringTimedValue(start: da, end: da.addingTimeInterval(750), value: 2500)] : [] }) { await Traccia.leggi(c) }
        #expect(uno.chilometri.isEmpty && uno.velocita.isEmpty && uno.recupero == nil)
        let niente = await Traccia.leggi(c)
        #expect(niente.battito.isEmpty && niente.cadenza.isEmpty && niente.percorso == nil)
    }

    /// Dritto a nord, tre metri al secondo, su e giù per una collina di cinquanta metri.
    static func strada(_ da: Date, _ secondi: Int, tcx: Bool = false) -> String {
        let punti = (0..<secondi).map { s in
            let ora = da.addingTimeInterval(Double(s)).formatted(.iso8601), lat = 45 + Double(s) * 3 / 111_194.93, q = 100 + 50 * sin(Double(s) / Double(secondi) * .pi)
            return tcx ? "<Trackpoint><Time>\(ora)</Time><Position><LatitudeDegrees>\(lat)</LatitudeDegrees><LongitudeDegrees>9.1</LongitudeDegrees></Position><AltitudeMeters>\(q)</AltitudeMeters><HeartRateBpm><Value>151</Value></HeartRateBpm></Trackpoint>"
                : "<trkpt lat=\"\(lat)\" lon=\"9.1\"><ele>\(q)</ele><time>\(ora)</time><extensions><gpxtpx:TrackPointExtension><gpxtpx:hr>151</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions></trkpt>"
        }.joined()
        return tcx ? "<?xml version=\"1.0\"?><TrainingCenterDatabase><Activities><Activity><Lap><Track>\(punti)</Track></Lap></Activity></Activities></TrainingCenterDatabase>"
            : "<?xml version=\"1.0\"?><gpx xmlns:gpxtpx=\"x\"><trk><trkseg>\(punti)</trkseg></trk></gpx>"
    }

    @Test("Un GPX e un TCX danno la stessa strada, legata alla corsa di quell'ora", arguments: [false, true])
    func file(tcx: Bool) async throws {
        Motore.s.storico.allenamenti = [Finti.corsa(Finti.giorno("2026-12-09"), id: "ieri"), a]
        let f = URL.temporaryDirectory.appending(path: "strada.\(tcx ? "tcx" : "gpx")")
        try Data(Self.strada(a.inizio, 2400, tcx: tcx).utf8).write(to: f)
        #expect(try Percorso.importa(f).id == a.id)
        let letto = await Percorso.leggi(a, battito: [])
        let p = try #require(letto)
        #expect(abs((p.tappe.last?.metri ?? 0) - 7197) < 15, "\(p.tappe.last?.metri ?? 0)")
        #expect(p.chilometri.count == 7 && p.tappe.count < 800)
        #expect(p.tappe.allSatisfy { $0.fc == 151 } && p.tappe.dropFirst(3).allSatisfy { abs(($0.kmh ?? 0) - 10.8) < 0.5 })
        #expect(abs((p.salita ?? 0) - 50) < 5 && abs((p.discesa ?? 0) - 50) < 5, "\(p.salita ?? 0) \(p.discesa ?? 0)")
        // Una corsa di un'altra ora non si prende la strada di questa.
        try Data(Self.strada(a.inizio.addingTimeInterval(-6 * 3600), 1200, tcx: tcx).utf8).write(to: f)
        #expect(throws: (any Error).self) { try Percorso.importa(f) }
    }
}
