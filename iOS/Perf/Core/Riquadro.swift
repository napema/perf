import Foundation
import WidgetKit

/// Tiene aggiornato il widget con la giornata di oggi.
@MainActor
enum Riquadro {
    static func aggiorna() {
        guard let g = Motore.s.oggi else { return }
        let parola = Coach.s.parola(g.giorno)
        let lettura = Letture.s.pagina(.oggi, g.giorno)
        // La stessa frase che si legge in Oggi: la linea del giorno, e la sera il consiglio per la notte.
        let fresca = parola?.tipo == "sera" && (parola?.quando ?? .distantPast) > (Letture.s.quando(g.giorno) ?? .distantPast)
        let claude = fresca ? parola?.testo : lettura?.consiglio ?? parola?.testo
        let seduta = LifeDati.s.seduta(g.giorno)
        let f = FotoWidget(
            giorno: g.giorno, quando: g.calcolata, recupero: g.recupero, sonno: g.sonno, sforzo: g.sforzo, energia: g.energia,
            obiettivoDa: g.obiettivoDa, obiettivoA: g.obiettivoA, titolo: g.livello.titolo,
            seduta: seduta.map { $0.fatto ? "\($0.titolo), fatta" : $0.titolo },
            sedutaOra: seduta.flatMap { $0.tuttoIlGiorno || $0.fatto ? nil : Formati.ora($0.inizio) },
            aLetto: g.aLettoEntro.map { Formati.ora($0) },
            consiglio: claude ?? Intelligenza.s.consiglio(.oggi, g) ?? g.consiglioSforzo, consiglioDiClaude: claude != nil,
            carica: g.carica, misure: misure(g))
        if f.scrivi() { WidgetCenter.shared.reloadAllTimelines() }
    }

    private static func misure(_ g: Giornata) -> [String: FotoWidget.Misura] {
        let s = Motore.s.storico
        var o: [String: FotoWidget.Misura] = [:]
        func quota(_ v: Int?) -> Double? { v.map { min(1, max(0, Double($0) / 100)) } }

        o["recupero"] = .init(valore: Formati.intero(g.recupero), unita: g.recupero == nil ? "" : "%", nota: g.livello.titolo, quota: quota(g.recupero))
        o["sonno"] = .init(valore: Formati.durata(g.notte?.dormite), nota: g.sonno.map { "Punteggio \($0)" } ?? "La notte non c'è", quota: quota(g.sonno))
        var obiettivo = Punteggio.sforzo.giudizio(g.sforzo)
        if let a = g.obiettivoDa, let b = g.obiettivoA { obiettivo = "Obiettivo da \(a) a \(b)" }
        o["sforzo"] = .init(valore: Formati.intero(g.sforzo), unita: g.sforzo == nil ? "" : "%", nota: obiettivo, quota: quota(g.sforzo))
        o["stress"] = .init(valore: Formati.intero(g.stress), nota: Punteggio.stress.giudizio(g.stress), quota: quota(g.stress))

        let q = Carico.quadro(s.carico)
        o["carico"] = .init(valore: q.stato.rawValue, nota: q.rapporto.map { "\(Formati.numero($0, decimali: 2)) volte il solito" } ?? "Servono più allenamenti", giorni: q.fatica.suffix(7).map { $0 })

        for m in [Metrica.riposo, .hrv, .passi] {
            let serie = s.serie(m), v = g.valore(m)
            var nota = v == nil ? "Oggi non è arrivata" : ""
            if m == .passi {
                if let media = Storico.media(Array(serie.dropLast().suffix(7))) { nota = "Media \(Formati.numero(media))" }
            } else if v != nil, let f = Storico.fascia(serie, margine: m.margine) {
                nota = "Di solito da \(Formati.numero(f.0)) a \(Formati.numero(f.1))"
            }
            o[m.rawValue] = .init(valore: m.testo(v), unita: v == nil || m == .passi ? "" : m.unita, nota: nota, giorni: Array(serie.suffix(7)))
        }

        o["seduta"] = prossima(g.giorno)
        o["letto"] = .init(valore: Formati.ora(g.aLettoEntro), nota: g.aLettoEntro == nil ? "Servono tre notti" : "Ti servono \(Formati.durata(g.bisognoStanotte)) di sonno")
        return o
    }

    /// La prima seduta ancora da fare, da oggi a una settimana.
    private static func prossima(_ oggi: Date) -> FotoWidget.Misura {
        for n in 0...7 {
            guard let d = Calendar.current.date(byAdding: .day, value: n, to: oggi),
                  let s = LifeDati.s.del(d).first(where: { $0.tipo == .allenamento && !$0.fatto }) else { continue }
            let quando = n == 0 ? "oggi" : n == 1 ? "domani" : d.formatted(.dateTime.weekday(.wide).locale(Formati.it))
            if s.tuttoIlGiorno { return .init(valore: quando.primaMaiuscola, nota: s.titolo) }
            return .init(valore: Formati.ora(s.inizio), unita: quando, nota: s.titolo)
        }
        return .init(valore: "Libero", nota: Rete.s.connesso ? "Niente in programma" : "Collega Life dal profilo")
    }
}
