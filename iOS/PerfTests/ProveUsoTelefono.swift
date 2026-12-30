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

    @Test("Una sera si giudica solo con prove che bastano")
    func giudizioSera() throws {
        let letto = Date(timeIntervalSince1970: 1_798_000_000)
        func e(_ minutiPrima: Double, _ origine: String) -> UsoTelefono.Evento { .init(ora: letto.addingTimeInterval(-minutiPrima * 60), origine: origine) }
        func sera(_ eventi: UsoTelefono.Evento...) -> UsoTelefono.Sera? { UsoTelefono.sera(eventi, letto: letto) }

        // Senza segnali, o con Perf aperta molto prima e basta, non si dice niente.
        #expect(sera() == nil && sera(e(70, "perf")) == nil)
        // Perf aperta dieci minuti prima invece è un uso visto.
        #expect(sera(e(10, "perf"))?.rispettata(30) == false)
        // App chiusa cinquanta minuti prima e poi più niente: lasciato in tempo, ma non con la finestra di un'ora.
        let chiusa = try #require(sera(e(80, "aperta"), e(50, "chiusa")))
        #expect(chiusa.minuti == 50 && chiusa.rispettata(30) == true && chiusa.rispettata(60) == false)
        // App aperta e mai chiusa: può essere un film a letto.
        #expect(sera(e(50, "aperta"))?.rispettata(30) == nil && sera(e(50, "app"))?.rispettata(30) == nil)
        // Se però poi il telefono risulta bloccato, è stato lasciato davvero.
        #expect(sera(e(50, "app"), e(20, "bloccato"))?.rispettata(30) == true)
        // Passando da un'app all'altra la chiusura non è una fine.
        #expect(sera(e(50, "chiusa"), e(50, "aperta"))?.rispettata(30) == nil)
        // Un uso poco dopo l'inizio del sonno conta, quello delle tre di notte no.
        let dopo = try #require(sera(e(60, "chiusa"), e(-20, "aperta")))
        #expect(dopo.minuti == 0 && dopo.rispettata(30) == false)
        #expect(sera(e(60, "chiusa"), e(-180, "aperta"))?.rispettata(30) == true)
        #expect(sera(e(55, "app"), e(12, "app"))?.ultimaOra == 2)
    }

    @Test("La barra va a destra quando aiuta, anche se il numero scende")
    func versoBarra() {
        func e(_ riposo: Double) -> Effetto {
            Effetto(id: "x", nome: "X", simbolo: "star", riposo: .init(valore: riposo, margine: 0.5, mediaSi: 54 + riposo, mediaNo: 54), si: 9, no: 9)
        }
        #expect(e(-3).quota == 0.5 && e(3).quota == -0.5)
        #expect(e(-40).quota == 1 && e(40).quota == -1)
        #expect(e(-3).positivo == true && e(3).positivo == false)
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
        #expect(buono.sintesi == "Migliora: recupero")

        let cattivo = Effetto(id: "b", nome: "Alcol", simbolo: "wineglass.fill", recupero: nil, sonno: nil, hrv: nil, riposo: peggioraRhr, si: 6, no: 7)
        #expect(cattivo.positivo == false)
        #expect(cattivo.peggiorati.map(\.nome) == ["Battito a riposo"])
        #expect(cattivo.sintesi == "Peggiora: battito a riposo")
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

    @Test("Estrae da Life solo abitudini vive, snocciola le parti e ignora log saltati")
    func estrazioneAbitudiniLife() {
        let abitudini: [J] = [
            ["id": "h_arch", "dati": ["name": "Vecchia archiviata", "archived": true, "order": 1]],
            ["id": "h_del", "dati": ["name": "Cancellata", "del": true, "order": 2]],
            ["id": "h_p50", "dati": ["name": "Regola P50", "blocco": "p50", "order": 3]],
            ["id": "h_sup", "dati": [
                "name": "Supplements", "emoji": "💊", "order": 10,
                "parti": [
                    ["id": "pt_d", "nome": "Vitamina D", "emoji": "☀️"],
                    ["id": "pt_m", "nome": "Magnesio"],
                    ["id": "pt_old", "nome": "Vecchia", "archived": true],
                ],
            ]],
            ["id": "h_ok", "dati": ["name": "Camminata", "emoji": "🚶", "order": 20]],
        ]
        let logs: [J] = [
            ["id": "1", "dati": ["h": "h_sup#pt_d", "d": "2026-12-29"]],
            ["id": "2", "dati": ["h": "h_sup#pt_m", "d": "2026-12-29", "x": true]],
            ["id": "3", "dati": ["h": "h_sup#pt_m", "d": "2026-12-28", "del": true]],
            ["id": "4", "dati": ["h": "h_ok", "d": "2026-12-29"]],
            ["id": "5", "dati": ["h": "h_arch", "d": "2026-12-29"]],
            ["id": "6", "dati": ["h": "h_p50", "d": "2026-12-29"]],
        ]
        let esito = LifeDati.estraiAbitudini(abitudini: abitudini, log: logs)
        #expect(esito.elenco.map(\.id) == ["h_sup#pt_d", "h_sup#pt_m", "h_ok"])
        #expect(esito.elenco[0].nome == "Vitamina D" && esito.elenco[0].gruppo == "Supplements" && esito.elenco[0].emoji == "☀️")
        #expect(esito.elenco[1].nome == "Magnesio" && esito.elenco[1].gruppo == "Supplements" && esito.elenco[1].emoji == "💊")
        #expect(esito.elenco[2].nome == "Camminata" && esito.elenco[2].gruppo == nil)
        #expect(esito.fatte["2026-12-29"] == ["h_sup#pt_d", "h_ok"])
        #expect(esito.fatte["2026-12-28"] == nil)
    }
}
