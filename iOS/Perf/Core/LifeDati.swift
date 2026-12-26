import Foundation
import Observation
import SwiftUI

/// Un impegno, una seduta o una cosa da fare, presi da Life.
struct Impegno: Identifiable, Hashable, Codable {
    enum Tipo: String, Codable { case evento, allenamento, compito }
    var id: String
    var tipo: Tipo
    var titolo: String
    var inizio: Date
    var fine: Date?
    var tuttoIlGiorno: Bool
    var fatto: Bool
    var dettaglio: String?
}

/// Quello che Perf legge da Life. Life resta il proprietario: qui non si
/// scrive niente nel suo calendario.
@MainActor
@Observable
final class LifeDati {
    static let s = LifeDati()

    private(set) var impegni: [Impegno] = []
    /// Le abitudini di Life, giorno per giorno: "AAAA-MM-GG" e gli id fatti.
    private(set) var abitudini: [String: Set<String>] = [:]
    private(set) var nomiAbitudini: [String: String] = [:]
    /// Quando suonano i promemoria di Life, nei prossimi due giorni: gli avvisi di Perf si tengono lontani.
    private(set) var promemoria: [Date] = []
    private(set) var errore: String?
    @ObservationIgnored private var letto: Date?

    func del(_ giorno: Date) -> [Impegno] {
        let c = Calendar.current
        return impegni.filter { c.isDate($0.inizio, inSameDayAs: giorno) }
            .sorted { ($0.tuttoIlGiorno ? 0 : 1, $0.inizio) < ($1.tuttoIlGiorno ? 0 : 1, $1.inizio) }
    }

    /// La seduta da fare oggi secondo il piano di Life.
    func seduta(_ giorno: Date) -> Impegno? { del(giorno).first { $0.tipo == .allenamento } }

    func aggiorna(subito: Bool = false) async {
        guard Rete.s.connesso else { impegni = []; return }
        if !subito, let letto, Date().timeIntervalSince(letto) < 60 { return }
        let c = Calendar.current
        let da = c.date(byAdding: .day, value: -7, to: c.startOfDay(for: Date())) ?? Date()
        let a = c.date(byAdding: .day, value: 15, to: da) ?? Date()
        async let e = prova { try await self.eventi(da, a) }
        async let t = prova { try await self.compiti(da, a) }
        async let s = prova { try await self.sedute(da, a) }
        let pezzi: [(Impegno.Tipo, Result<[Impegno], Error>)] = [(.evento, await e), (.compito, await t), (.allenamento, await s)]
        // Se un pezzo non arriva resta quello di prima, e gli altri si aggiornano lo stesso.
        impegni = Self.uniti(impegni, pezzi)
        errore = pezzi.compactMap { if case .failure(let x) = $0.1 { x.localizedDescription } else { nil } }.first
        if errore == nil { letto = Date() }
        await leggiAbitudini()
        let da2 = Date(), filtro = "remind_at=gte.\(Self.query(da2))&remind_at=lt.\(Self.query(da2.addingTimeInterval(2 * 86_400)))"
        if let r = try? await Rete.s.righe("reminders", "select=remind_at&deleted_at=is.null&\(filtro)", da: 0, a: 199) { promemoria = r.compactMap { Self.data($0.remind_at) } }
    }

    private func prova(_ lettura: @MainActor () async throws -> [Impegno]) async -> Result<[Impegno], Error> {
        do { return .success(try await lettura()) } catch { return .failure(error) }
    }

    nonisolated static func uniti(_ prima: [Impegno], _ pezzi: [(Impegno.Tipo, Result<[Impegno], Error>)]) -> [Impegno] {
        pezzi.flatMap { tipo, esito in (try? esito.get()) ?? prima.filter { $0.tipo == tipo } }
    }

    // MARK: Pezzi

    private nonisolated static func data(_ j: J) -> Date? {
        guard let t = j.str else { return nil }
        let conFrazioni = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return (try? Date(t, strategy: .iso8601)) ?? (try? Date(t, strategy: conFrazioni))
            ?? (try? Date(t.replacingOccurrences(of: "+00:00", with: "Z"), strategy: .iso8601))
    }

    private nonisolated static func query(_ d: Date) -> String { d.formatted(.iso8601) }

    private func eventi(_ da: Date, _ a: Date) async throws -> [Impegno] {
        let calendari = try await Rete.s.righe("calendars", "select=id,hidden", da: 0, a: 199)
        let nascosti = Set(calendari.filter { $0.hidden.vero }.map { $0.id.t })
        let filtro = "or=(rrule.not.is.null,and(start_at.lt.\(Self.query(a)),end_at.gt.\(Self.query(da))))"
        let righe = try await Rete.s.righe("events", "select=id,calendar_id,title,location,start_at,end_at,all_day,rrule&deleted_at=is.null&\(filtro)", da: 0, a: 999)
        var esito: [Impegno] = []
        for r in righe where !nascosti.contains(r.calendar_id.t) {
            guard let i = Self.data(r.start_at), let f = Self.data(r.end_at) else { continue }
            let durata = f.timeIntervalSince(i)
            let inizi = r.rrule.vero ? Ripetizione(r.rrule.t).occorrenze(da: i, fra: da, e: a) : [i]
            for x in inizi {
                esito.append(Impegno(id: "\(r.id.t)|\(Int(x.timeIntervalSince1970))", tipo: .evento, titolo: r.title.str ?? "Impegno",
                                     inizio: x, fine: x.addingTimeInterval(durata), tuttoIlGiorno: r.all_day.vero, fatto: false, dettaglio: r.location.str))
            }
        }
        let iscritti = try await Rete.s.righe("calendar_subscriptions", "select=id,enabled,hidden&deleted_at=is.null", da: 0, a: 99)
        let vivi = Set(iscritti.filter { $0.enabled.vero && !$0.hidden.vero }.map { $0.id.t })
        if !vivi.isEmpty {
            let lezioni = try await Rete.s.righe("calendar_events", "select=id,subscription_id,summary,description,location,start_at,end_at,all_day&start_at=lt.\(Self.query(a))&end_at=gt.\(Self.query(da))", da: 0, a: 999)
            for r in lezioni where vivi.contains(r.subscription_id.t) {
                guard let i = Self.data(r.start_at) else { continue }
                esito.append(Impegno(id: r.id.t, tipo: .evento, titolo: Self.materia(r.description.t) ?? r.summary.str ?? "Impegno", inizio: i,
                                     fine: Self.data(r.end_at), tuttoIlGiorno: r.all_day.vero, fatto: false, dettaglio: r.location.str))
            }
        }
        return esito
    }

    private nonisolated static func materia(_ testo: String) -> String? {
        for riga in testo.split(whereSeparator: \.isNewline) {
            let p = riga.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if p.count == 2, p[0].lowercased() == "materia", !p[1].isEmpty { return p[1] }
        }
        return nil
    }

    private func compiti(_ da: Date, _ a: Date) async throws -> [Impegno] {
        let righe = try await Rete.s.righe("tasks", "select=id,title,due_at,due_has_time,completed_at&deleted_at=is.null&due_has_time=is.true&due_at=gte.\(Self.query(da))&due_at=lt.\(Self.query(a))", da: 0, a: 299)
        return righe.compactMap { r in
            Self.data(r.due_at).map {
                Impegno(id: r.id.t, tipo: .compito, titolo: r.title.t, inizio: $0, fine: nil, tuttoIlGiorno: false, fatto: r.completed_at.vero, dettaglio: nil)
            }
        }
    }

    private func sedute(_ da: Date, _ a: Date) async throws -> [Impegno] {
        let righe = try await Rete.s.righe("atlas_record", "select=id,dati&modulo=eq.allenamenti&tipo=eq.seduteV2&del=is.false&order=updated_at.desc", da: 0, a: 999)
        let c = Calendar.current
        return righe.compactMap { r in
            let x = r.dati
            guard let giorno = Formati.daISO(x.data.t), giorno >= da, giorno < a, x.stato.t != "saltato" else { return nil }
            let festa = c.isDateInWeekend(giorno)
            let ora = (x.ora.str ?? "").split(separator: ":").compactMap { Int($0) }
            let h = ora.count == 2 ? ora : (festa ? [10, 30] : [17, 30])
            let inizio = c.date(bySettingHour: min(23, h[0]), minute: min(59, h[1]), second: 0, of: giorno) ?? giorno
            let minuti = max(15, x.minuti.num ?? 45)
            return Impegno(id: "seduta|\(r.id.t)", tipo: .allenamento, titolo: x.titolo.str ?? "Allenamento", inizio: inizio,
                           fine: inizio.addingTimeInterval(minuti * 60), tuttoIlGiorno: false, fatto: x.stato.t == "fatto", dettaglio: "\(Int(minuti)) min")
        }
    }

    private func leggiAbitudini() async {
        async let nomi = Rete.s.righe("atlas_record", "select=id,dati&modulo=eq.abitudini&tipo=eq.habits&del=is.false", da: 0, a: 199)
        async let fatte = Rete.s.righe("atlas_record", "select=id,dati&modulo=eq.abitudini&tipo=eq.logs&del=is.false&order=updated_at.desc", da: 0, a: 999)
        guard let n = try? await nomi, let f = try? await fatte else { return }
        nomiAbitudini = Dictionary(n.map { ($0.id.t, $0.dati.nome.str ?? $0.dati.name.str ?? "Abitudine") }, uniquingKeysWith: { a, _ in a })
        var per: [String: Set<String>] = [:]
        for r in f where nomiAbitudini[r.dati.h.t] != nil {
            per[String(r.dati["d"].t.prefix(10)), default: []].insert(r.dati.h.t)
        }
        abitudini = per
    }
}

/// Le ripetizioni che usa Life: ogni giorno, settimana, mese o anno, con
/// intervallo, giorni della settimana e fine.
struct Ripetizione {
    var frequenza = "DAILY"
    var ogni = 1
    var giorni: Set<Int> = []
    var fino: Date?
    var volte: Int?

    init(_ regola: String) {
        let nomi = ["SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7]
        for pezzo in regola.replacingOccurrences(of: "RRULE:", with: "").split(separator: ";") {
            let p = pezzo.split(separator: "=", maxSplits: 1).map(String.init)
            guard p.count == 2 else { continue }
            switch p[0].uppercased() {
            case "FREQ": frequenza = p[1].uppercased()
            case "INTERVAL": ogni = max(1, Int(p[1]) ?? 1)
            case "COUNT": volte = Int(p[1])
            case "BYDAY": giorni = Set(p[1].split(separator: ",").compactMap { nomi[String($0.suffix(2)).uppercased()] })
            case "UNTIL":
                let t = p[1].prefix(8)
                if t.count == 8, let a = Int(t.prefix(4)), let m = Int(t.dropFirst(4).prefix(2)), let g = Int(t.suffix(2)) {
                    fino = Calendar.current.date(from: DateComponents(year: a, month: m, day: g, hour: 23, minute: 59))
                }
            default: break
            }
        }
    }

    func occorrenze(da inizio: Date, fra: Date, e fine: Date) -> [Date] {
        let c = Calendar(identifier: .iso8601)
        var esito: [Date] = []
        var trovate = 0
        var giorno = inizio
        let settimana0 = c.dateInterval(of: .weekOfYear, for: inizio)?.start ?? inizio
        // Oltre vent'anni di giorni non si cerca.
        for passo in 0..<7500 {
            guard let d = c.date(byAdding: .day, value: passo, to: inizio), d < fine else { break }
            if let fino, d > fino { break }
            giorno = d
            let vale: Bool
            switch frequenza {
            case "WEEKLY":
                let s = c.dateInterval(of: .weekOfYear, for: giorno)?.start ?? giorno
                let settimane = Int((s.timeIntervalSince(settimana0) / 604_800).rounded())
                let g = c.component(.weekday, from: giorno)
                vale = settimane % ogni == 0 && (giorni.isEmpty ? g == c.component(.weekday, from: inizio) : giorni.contains(g))
            case "MONTHLY":
                let mesi = c.dateComponents([.month], from: inizio, to: giorno).month ?? 0
                vale = c.component(.day, from: giorno) == c.component(.day, from: inizio) && mesi % ogni == 0
            case "YEARLY":
                vale = c.component(.day, from: giorno) == c.component(.day, from: inizio) && c.component(.month, from: giorno) == c.component(.month, from: inizio)
            default:
                vale = passo % ogni == 0 && (giorni.isEmpty || giorni.contains(c.component(.weekday, from: giorno)))
            }
            guard vale else { continue }
            trovate += 1
            if let volte, trovate > volte { break }
            if giorno >= fra { esito.append(giorno) }
        }
        return esito
    }
}
