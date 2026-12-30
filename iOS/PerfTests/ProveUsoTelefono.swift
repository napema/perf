import Foundation
import Testing
@testable import Perf

@Suite("Auto-habit no telefono prima di dormire")
struct ProveUsoTelefono {
    @Test("Calcola l'ora di coricamento sia prima sia dopo mezzanotte")
    func conversioneOraLetto() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 3600))
        let sera = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 29)))

        let prima = try #require(UsoTelefono.dataLetto(giornoSera: sera, oraLetto: 23.5, calendario: cal))
        #expect(cal.component(.day, from: prima) == 29)
        #expect(cal.component(.hour, from: prima) == 23)
        #expect(cal.component(.minute, from: prima) == 30)

        let dopo = try #require(UsoTelefono.dataLetto(giornoSera: sera, oraLetto: 24.75, calendario: cal))
        #expect(cal.component(.day, from: dopo) == 30)
        #expect(cal.component(.hour, from: dopo) == 0)
        #expect(cal.component(.minute, from: dopo) == 45)
    }

    @Test("Valuta la finestra di 30 minuti evitando falsi positivi senza automazione")
    func valutazioneFinestra() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(secondsFromGMT: 3600))
        let letto = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 23, minute: 30)))

        // Senza eventi dall'automazione (solo Perf aperto prima): non dice sì a vuoto.
        let soloPerf = [UsoTelefono.Evento(ora: letto.addingTimeInterval(-3600), origine: "perf")]
        #expect(UsoTelefono.valuta(eventi: soloPerf, oraLetto: letto, finestraMinuti: 30) == nil)

        // Evento dell'automazione 50 minuti prima e silenzio negli ultimi 30: rispettata.
        let pulito = [UsoTelefono.Evento(ora: letto.addingTimeInterval(-50 * 60), origine: "app")]
        let esitoSi = try #require(UsoTelefono.valuta(eventi: pulito, oraLetto: letto, finestraMinuti: 30))
        #expect(esitoSi.rispettata == true)
        #expect(esitoSi.minutiPrima == 50)

        // Evento 12 minuti prima di dormire: violata.
        let sporco = [
            UsoTelefono.Evento(ora: letto.addingTimeInterval(-90 * 60), origine: "app"),
            UsoTelefono.Evento(ora: letto.addingTimeInterval(-12 * 60), origine: "app"),
        ]
        let esitoNo = try #require(UsoTelefono.valuta(eventi: sporco, oraLetto: letto, finestraMinuti: 30))
        #expect(esitoNo.rispettata == false)
        #expect(esitoNo.minutiPrima == 12)

        // Con finestra più larga (60 min) lo stesso evento di 50 min prima diventa un no.
        let esitoLargo = try #require(UsoTelefono.valuta(eventi: pulito, oraLetto: letto, finestraMinuti: 60))
        #expect(esitoLargo.rispettata == false)
    }

    @Test("Sintesi causa ed effetto distingue miglioramenti e peggioramenti")
    func sintesiEffetto() {
        let miglioraRec = Effetto.Scarto(valore: 8, margine: 3, mediaSi: 74, mediaNo: 66)
        let peggioraRhr = Effetto.Scarto(valore: 2.5, margine: 1, mediaSi: 52.5, mediaNo: 50)
        let incerto = Effetto.Scarto(valore: 1, margine: 4, mediaSi: 70, mediaNo: 69)

        let buono = Effetto(id: "a", nome: "No telefono", simbolo: "iphone.slash", recupero: miglioraRec, sonno: incerto, si: 8, no: 8)
        #expect(buono.positivo == true)
        #expect(buono.migliorati.map(\.nome) == ["Recupero"])
        #expect(buono.peggiorati.isEmpty)
        #expect(buono.sintesi == "Migliora Recupero")

        let cattivo = Effetto(id: "b", nome: "Alcol", simbolo: "wineglass.fill", recupero: nil, sonno: nil, hrv: nil, riposo: peggioraRhr, si: 6, no: 7)
        #expect(cattivo.positivo == false)
        #expect(cattivo.peggiorati.map(\.nome) == ["A riposo"])
        #expect(cattivo.sintesi == "Peggiora A riposo")
    }

    @Test("Diario calcola auto.noTelefono rispettando le scelte manuali")
    @MainActor
    func diarioAutoNoTelefono() {
        var s = Storico()
        let cal = Calendar.current
        let oggi = cal.startOfDay(for: Date())
        let giorni = (0..<12).compactMap { cal.date(byAdding: .day, value: $0 - 11, to: oggi) }
        s.giorni = giorni
        s.letto = Array(repeating: 23.5, count: 12)
        s.punteggi = [
            Punteggio.recupero.rawValue: (0..<12).map { $0 % 2 == 0 ? 60.0 : 80.0 },
            Punteggio.sonno.rawValue: Array(repeating: 75.0, count: 12),
        ]
        for i in 0..<11 {
            Diario.s.segna(UsoTelefono.chiaveAuto, i % 2 == 0 ? 1 : 0, giorni[i])
        }
        let trovato = Diario.s.effetti(s).first { $0.id == UsoTelefono.chiaveAuto }
        for i in 0..<11 {
            Diario.s.segna(UsoTelefono.chiaveAuto, nil, giorni[i])
        }
        #expect(trovato != nil)
        #expect(trovato?.pronto == true)
    }
}
