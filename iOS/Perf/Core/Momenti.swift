import Foundation
import LifeModuli

/// Le parti della giornata. A ogni ora serve sapere una cosa diversa: le decide Claude sul server di casa,
/// e quando non ha ancora scritto le mette insieme Perf dagli stessi dati.
enum ParteGiorno: String, CaseIterable, Codable, Sendable {
    case mattina, mezzogiorno, pomeriggio, sera, notte

    /// Le stesse ore del server.
    var ore: Range<Int> {
        switch self {
        case .mattina: 5..<11
        case .mezzogiorno: 11..<15
        case .pomeriggio: 15..<19
        case .sera: 19..<22
        case .notte: 22..<24
        }
    }

    var simbolo: String {
        switch self {
        case .mattina: "sunrise.fill"
        case .mezzogiorno: "sun.max.fill"
        case .pomeriggio: "sun.haze.fill"
        case .sera: "sunset.fill"
        case .notte: "moon.stars.fill"
        }
    }

    /// Dopo mezzanotte è ancora la notte prima.
    static func di(_ d: Date) -> ParteGiorno {
        let h = Calendar.current.component(.hour, from: d)
        return allCases.first { $0.ore.contains(h) } ?? .notte
    }
}

/// La cosa da sapere adesso: una conclusione, una frase, un'azione e la pagina che serve.
struct Momento: Codable, Hashable, Sendable {
    var titolo: String
    var testo: String
    var fare = ""
    var porta = ""
    var quando: Date?
    var diClaude: Bool { quando != nil }
}

@MainActor
enum Momenti {
    static func adesso(_ g: Giornata, _ ora: Date = Date()) -> Momento { momento(ParteGiorno.di(ora), g) }

    static func momento(_ p: ParteGiorno, _ g: Giornata) -> Momento {
        if let m = Letture.s.momento(p, g.giorno), !vecchio(m, g) { return m }
        return riserva(p, g)
    }

    /// "Fai la seduta" non vale più se nel frattempo è fatta.
    private static func vecchio(_ m: Momento, _ g: Giornata) -> Bool {
        guard let q = m.quando else { return false }
        if m.porta == "seduta", let s = Moduli.s.sedutaDiOggi, s.finita() { return true }
        // Un allenamento finito dopo che Claude ha scritto cambia la giornata.
        return g.allenamenti.contains { $0.fine > q && $0.minuti >= 15 } && ["seduta", "energia", "recupero"].contains(m.porta)
    }

    // MARK: Senza Claude

    static func riserva(_ p: ParteGiorno, _ g: Giornata) -> Momento {
        let seduta = Moduli.s.sedutaDiOggi, aperta = seduta.flatMap { $0.finita() ? nil : $0 }
        let fatto = g.allenamenti.last { $0.minuti >= 15 }
        switch p {
        case .mattina:
            guard let r = g.recupero else {
                return Momento(titolo: "Manca la notte", testo: "Senza le ore di sonno il recupero non si calcola. Apri \(Preferenze.appOrologio), poi Perf.", porta: "sonno")
            }
            let poi = aperta.map { "\($0.titolo)\(ora($0))" } ?? (Moduli.s.muti ? "Apri Perf per il resto" : seduta == nil ? "Oggi il piano non chiede niente" : "La seduta è fatta")
            return Momento(titolo: g.titolo, testo: "Recupero \(r) su 100. \(poi).", fare: aperta == nil ? "" : "Guarda la seduta", porta: aperta == nil ? "recupero" : "seduta")
        case .mezzogiorno:
            if let c = mangiare(p) { return c }
            if let a = aperta { return Momento(titolo: "Più tardi ti alleni", testo: "\(a.titolo)\(ora(a)). Pranza almeno due ore prima.", fare: "Guarda la seduta", porta: "seduta") }
            return Momento(titolo: "Giornata leggera", testo: g.consiglioSforzo, porta: "energia")
        case .pomeriggio:
            if let a = aperta { return Momento(titolo: "Tocca alla seduta", testo: "\(a.titolo)\(ora(a)), \(a.quanto).", fare: "Apri la seduta", porta: "seduta") }
            if fatto != nil, let c = mangiare(p) { return Momento(titolo: "Fatto, ora recupera", testo: c.testo, fare: c.fare, porta: "pasti") }
            return Momento(titolo: fatto == nil ? "Muoviti un po'" : "Fatto, ora recupera", testo: fatto == nil ? "Dieci minuti a piedi dopo ore seduto valgono più di quanto sembra." : "Il lavoro di oggi c'è già. Adesso conta riposare.", porta: "carico")
        case .sera:
            if let a = aperta {
                let corta = a.haMinima ? "C'è la versione corta\(a.minutiMinima.map { " da \($0) minuti" } ?? ""), oppure la sposti." : "Se è tardi conviene spostarla."
                return Momento(titolo: "La seduta è ancora lì", testo: "\(a.titolo). \(forseFatta(a))\(corta)", fare: "Decidi", porta: "seduta")
            }
            if let c = mangiare(p) { return c }
            return sonno(g)
        case .notte: return sonno(g)
        }
    }

    /// Una corsa ancora aperta spesso è solo rimasta sull'orologio: Garmin la passa quando si apre la sua app.
    static func forseFatta(_ s: PonteLife.Seduta) -> String {
        guard s.haCorsa, Motore.s.storico.allenamenti.contains(where: { $0.corsa && $0.fonte.lowercased().contains("connect") && $0.inizio > Date().addingTimeInterval(-21 * 86_400) }) else { return "" }
        return "Se l'hai corsa, apri Garmin Connect. "
    }

    private static func ora(_ s: PonteLife.Seduta) -> String { s.ora.map { " alle \($0)" } ?? "" }

    private static func sonno(_ g: Giornata) -> Momento {
        guard let l = g.aLettoEntro else { return Momento(titolo: "Chiudi la giornata", testo: "Luci basse e telefono lontano: la notte di oggi decide il recupero di domani.", porta: "sonno") }
        // Passata la mezzanotte il giorno che comincia al risveglio è già questo.
        let tardi = Calendar.current.component(.hour, from: Date()) < 5
        let domani = Calendar.current.date(byAdding: .day, value: tardi ? 0 : 1, to: g.giorno).flatMap { LifeDati.s.del($0).first { !$0.tuttoIlGiorno && $0.tipo != .compito } }
        let poi = domani.map { " \(tardi ? "Si" : "Domani si") parte alle \(Formati.ora($0.inizio)): \($0.titolo)." } ?? ""
        return Momento(titolo: "A letto entro le \(Formati.ora(l))", testo: "Ti servono \(Formati.durata(g.bisognoStanotte)) di sonno.\(poi)", porta: "sonno")
    }

    /// Solo se manca davvero parecchio di quello che il menu non copre già.
    private static func mangiare(_ p: ParteGiorno) -> Momento? {
        guard let o = Moduli.s.pasti?.oggi, o.bersaglio.kcal > 0 else { return nil }
        let vuota = o.fasce.first { $0.stato == .daScegliere && $0.ora >= String(format: "%02d:00", p.ore.lowerBound) }
        let proteine = o.bersaglio.p - o.totale.p, calorie = max(0, o.bersaglio.kcal - o.totale.kcal)
        if let vuota { return Momento(titolo: "\(vuota.nome) da scegliere", testo: "Ti mancano \(Formati.numero(calorie)) kcal e \(Formati.numero(max(0, proteine))) g di proteine per chiudere la giornata.", fare: "Scegli che cosa mangi", porta: "pasti") }
        if proteine > 25 { return Momento(titolo: "Poche proteine nel menu", testo: "Ne mancano \(Formati.numero(proteine)) g: aggiungile al prossimo pasto.", fare: "Apri i pasti", porta: "pasti") }
        return nil
    }
}
