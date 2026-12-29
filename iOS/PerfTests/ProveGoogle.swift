import CryptoKit
import Foundation
import HealthScoring
import Testing
@testable import Perf

@Suite("Fitbit da Google")
struct ProveGoogle {
    let adesso = Finti.giorno("2026-12-10", 12)

    func hrv(_ giorno: Int, _ v: J, _ da: String = "FITBIT") -> J {
        ["dataSource": ["platform": .str(da)], "dailyHeartRateVariability": ["date": ["year": 2026, "month": 12, "day": .num(Double(giorno))], "averageHeartRateVariabilityMilliseconds": v]]
    }

    func fase(_ tipo: String, _ a: String, _ b: String) -> J { ["type": .str(tipo), "startTime": .str(a), "endTime": .str(b)] }

    @Test("La HRV del Fitbit prende il suo giorno, quella di altri no")
    func misure() {
        var d = Google.Dati()
        d.metti(.hrv, [hrv(8, 61.5), hrv(9, "63"), hrv(10, 999, "HEALTH_KIT"), hrv(7, 0), ["dataSource": ["platform": "FITBIT"]]], da: Finti.giorno("2026-12-01"))
        #expect(d.giorni["hrv"] == ["2026-12-08": 61.5, "2026-12-09": 63])
        // Una lettura nuova sostituisce i giorni che ha chiesto e tiene quelli più vecchi.
        d.metti(.hrv, [hrv(9, 64)], da: Finti.giorno("2026-12-09"))
        #expect(d.giorni["hrv"] == ["2026-12-08": 61.5, "2026-12-09": 64])
    }

    @Test("Quando Google dice di no si capisce che cosa fare")
    func rifiuti() {
        let spenta: J = ["error": ["code": 403, "details": [["@type": "type.googleapis.com/google.rpc.ErrorInfo", "reason": "SERVICE_DISABLED"]]]]
        #expect(Google.spiega(403, spenta).contains("è spenta"))
        #expect(Google.spiega(403, .null).contains("Google Health API"))
        #expect(Google.spiega(500, .null) == "Google ha risposto 500.")
    }

    @Test("La notte arriva con le sue fasi, nell'ora giusta")
    func notte() async throws {
        var d = Google.Dati()
        let s: J = ["dataSource": ["platform": "FITBIT"], "sleep": ["type": "STAGES", "stages": [
            fase("AWAKE", "2026-12-09T22:00:00Z", "2026-12-09T22:10:00Z"), fase("LIGHT", "2026-12-09T22:10:00Z", "2026-12-10T01:00:00Z"),
            fase("DEEP", "2026-12-10T01:00:00Z", "2026-12-10T02:30:00.500Z"), fase("REM", "2026-12-10T02:30:00Z", "2026-12-10T04:00:00Z"),
            fase("LIGHT", "2026-12-10T04:00:00Z", "2026-12-10T06:00:00Z"), fase("DEEP", "rotto", "2026-12-10T06:00:00Z"),
        ]]]
        d.metti(.sonno, [s], da: Finti.giorno("2026-12-01"))
        #expect(d.sonno.map(\.s) == ["awake", "core", "deep", "rem", "core"])
        let vuota = Finti.base(adesso: adesso, senzaUltimaNotte: true), piena = d.sopra(vuota)
        let g = try #require(await Motore.calcola(piena, giorno: Finti.c.startOfDay(for: adesso), adesso: adesso)).0
        #expect(g.recupero != nil && g.sonno != nil)
        let n = try #require(g.notte)
        #expect(n.dormite > 7 && n.dormite <= 8)
        // Rileggere non raddoppia.
        d.metti(.sonno, [s], da: Finti.giorno("2026-12-01"))
        #expect(d.sonno.count == 5)
    }

    @Test("La notte già scritta in Salute da Google Health non conta due volte")
    func nonDoppia() {
        var b = Finti.base(adesso: adesso, senzaUltimaNotte: true)
        let oggi = b.giorni[b.giorni.count - 1]
        b.sonno += Finti.notte(oggi, fonte: "com.fitbit.FitbitMobile")
        var d = Google.Dati()
        d.sonno = Finti.notte(oggi, da: -0.7, a: 7.1).map { .init(s: $0.stage, a: $0.start, b: $0.end, f: Google.fonte) }
        #expect(d.sopra(b).sonno.count == b.sonno.count)
    }

    @Test("La HRV è di un orologio solo; le altre misure aspettano tre notti, poi vale il bracciale")
    func senzaMescolare() {
        var b = Finti.base(adesso: adesso)
        b.metriche[.riposo]?[99] = nil
        #expect(Google.Dati().sopra(b).serie(.hrv) == b.serie(.hrv), "senza Google non cambia niente")
        var d = Google.Dati()
        d.giorni = ["hrv": ["2026-12-10": 40], "riposo": ["2026-12-10": 48, "2026-12-09": 90]]
        let u = d.sopra(b)
        #expect(u.serie(.hrv).compactMap { $0 } == [40])
        #expect(u.serie(.riposo)[99] == 48 && u.serie(.riposo)[98] == b.serie(.riposo)[98])
        // Quattro notti con tutti e due: il numero è del Fitbit e il passato si sposta di quanto sono diversi.
        b = Finti.base(adesso: adesso)
        for (i, g) in ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10"].enumerated() { d.giorni["riposo"]?[g] = (b.serie(.riposo)[96 + i] ?? 0) + 4 }
        let v = d.sopra(b).serie(.riposo)
        #expect(v[99] == d.giorni["riposo"]?["2026-12-10"])
        #expect(abs((v[50] ?? 0) - (b.serie(.riposo)[50] ?? 0) - 4) < 0.01)
    }

    @Test("Il codice cliente e il ritorno da Google")
    func accesso() throws {
        #expect(Google.cliente(" 123-Abc.apps.googleusercontent.com\n") == "123-abc.apps.googleusercontent.com")
        for x in ["", "123", "abc.apps.googleusercontent.com", "123-abc.apps.googleusercontent.com.altro.it"] { #expect(Google.cliente(x) == nil) }
        let r = Google.Richiesta(cliente: "123-abc.apps.googleusercontent.com")
        #expect(r.rimando == "com.googleusercontent.apps.123-abc:/oauth2redirect")
        let u = try #require(r.indirizzo?.absoluteString)
        #expect(!u.contains(r.segreto) && u.contains("code_challenge_method=S256") && (43...128).contains(r.segreto.count))
        let buono = try r.codice(try #require(URL(string: "\(r.rimando)?state=\(r.stato)&code=4%2Fx")))
        #expect(buono == "4/x")
        for x in ["state=altro&code=1", "state=\(r.stato)&error=access_denied", "code=1"] {
            let u = try #require(URL(string: "\(r.rimando)?\(x)"))
            #expect(throws: (any Error).self) { try r.codice(u) }
        }
    }

    @Test("I filtri sono scritti come li vuole Google")
    func filtri() {
        let da = Finti.giorno("2026-12-01"), a = Finti.giorno("2026-12-11")
        #expect(Google.Tipo.hrv.filtro(da: da, a: a) == "daily_heart_rate_variability.date >= \"2026-12-01\" AND daily_heart_rate_variability.date < \"2026-12-11\"")
        #expect(Google.Tipo.sonno.filtro(da: da, a: a) == "sleep.interval.civil_end_time >= \"2026-12-01\" AND sleep.interval.civil_end_time < \"2026-12-11\"")
    }

    @Test("Dispositivo, batteria, roll-up attività, VO2 e campioni intraday del Fitbit")
    func estesi() {
        let d = Google.dispositivo(da: [
            ["displayName": "Altro", "batteryLevel": 10],
            ["displayName": "Fitbit Air", "batteryLevel": 84, "batteryStatus": "High", "firmwareVersion": "67.20001.253.2", "lastSyncTime": "2026-12-10T08:00:00Z"],
        ])
        #expect(d?.nome == "Fitbit Air" && d?.batteria == 84 && d?.statoBatteria == "High" && d?.firmware == "67.20001.253.2" && d?.ultimaSync != nil)

        var gd = Google.Dati()
        let da = Finti.giorno("2026-12-01")
        let oggiObj: J = ["year": 2026, "month": 12, "day": 10]
        gd.mettiSomma(.passi, [["date": oggiObj, "steps": ["countSum": 9100]]], da: da)
        gd.mettiSomma(.energia, [["date": oggiObj, "activeEnergyBurned": ["kcalSum": 610]]], da: da)
        gd.mettiSomma(.distanza, [["date": oggiObj, "distance": ["millimetersSum": 7500000]]], da: da)
        gd.mettiSomma(.minutiAttivi, [["date": oggiObj, "activeZoneMinutes": ["sumInFatBurnHeartZone": 18, "sumInCardioHeartZone": 12]]], da: da)
        gd.metti(.vo2, [["dataSource": ["platform": "FITBIT"], "dailyVo2Max": ["date": oggiObj, "vo2Max": 51.4]]], da: da)
        #expect(gd.giorni["passi"]?["2026-12-10"] == 9100)
        #expect(gd.giorni["energia"]?["2026-12-10"] == 610)
        #expect(abs((gd.giorni["distanza"]?["2026-12-10"] ?? 0) - 7.5) < 0.01)
        #expect(gd.giorni["esercizio"]?["2026-12-10"] == 30)
        #expect(gd.giorni["vo2"]?["2026-12-10"] == 51.4)

        let adessoISO = Date().addingTimeInterval(-300).formatted(.iso8601)
        gd.mettiBattito([
            ["dataSource": ["platform": "FITBIT"], "heartRate": ["sampleTime": ["physicalTime": .str(adessoISO)], "beatsPerMinute": 66]],
            ["dataSource": ["platform": "HEALTH_KIT"], "heartRate": ["sampleTime": ["physicalTime": .str(adessoISO)], "beatsPerMinute": 199]],
        ], da: Date().addingTimeInterval(-3600))
        gd.mettiHrvNotte([
            ["dataSource": ["platform": "FITBIT"], "heartRateVariability": ["sampleTime": ["physicalTime": .str(adessoISO)], "rootMeanSquareOfSuccessiveDifferencesMilliseconds": 64.2]],
            ["dataSource": ["platform": "HEALTH_KIT"], "heartRateVariability": ["sampleTime": ["physicalTime": .str(adessoISO)], "rootMeanSquareOfSuccessiveDifferencesMilliseconds": 200]],
        ], da: Date().addingTimeInterval(-3600))
        #expect(gd.battito.map(\.valore) == [66])
        #expect(gd.hrvNotte.map(\.valore) == [64.2])

        var b = Finti.base(adesso: adesso)
        b.metriche[.passi]?[99] = 4000
        b.metriche[.vo2]?[99] = nil
        let unito = gd.sopra(b)
        #expect(unito.serie(.passi)[99] == 9100)
        #expect(unito.serie(.vo2)[99] == 51.4)
        #expect(unito.battitoGoogle.count == 1 && unito.hrvGoogle.count == 1)

        #if canImport(CoreBluetooth)
        #expect(Bracciale.parsaBattito(Data([0x06, 72]))?.bpm == 72)
        #expect(Bracciale.parsaBattito(Data([0x06, 72]))?.contatto == true)
        #expect(Bracciale.parsaBattito(Data([0x01, 0x04, 0x01])) == nil)
        #expect(Bracciale.parsaBattito(Data([0x01, 0xA0, 0x00]))?.bpm == 160)
        #expect(Bracciale.parsaBattito(Data([0x00])) == nil)
        #endif
    }
}
