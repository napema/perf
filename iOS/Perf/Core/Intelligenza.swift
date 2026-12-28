import Foundation
import FoundationModels
import Observation

/// Apple Intelligence: il modello che gira sull'iPhone. Gratis, senza rete e
/// senza account. I numeri li prende con gli strumenti, non li inventa.
@MainActor
@Observable
final class Intelligenza {
    static let s = Intelligenza()

    struct Messaggio: Identifiable, Hashable {
        var id = UUID()
        var mio: Bool
        var testo: String
        var errore = false
    }

    /// Spenta di partenza: parla Claude. Si accende solo dalle impostazioni.
    var attiva = UserDefaults.standard.bool(forKey: "perf.apple") { didSet { UserDefaults.standard.set(attiva, forKey: "perf.apple") } }
    private(set) var messaggi: [Messaggio] = []
    private(set) var scrive = false
    private(set) var consigli: [String: String] = [:]
    @ObservationIgnored private var sessione: LanguageModelSession?
    @ObservationIgnored private var lavoro: Task<Void, Never>?
    @ObservationIgnored private var inCorso: Set<String> = []

    /// Nil se è pronta, altrimenti che cosa manca.
    var ostacolo: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): "Questo iPhone non supporta Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled): "Attiva Apple Intelligence in Impostazioni, poi torna qui."
        case .unavailable(.modelNotReady): "Apple Intelligence si sta ancora scaricando. Riprova tra poco."
        default: "Apple Intelligence non è disponibile in questo momento."
        }
    }

    private static let regole = """
    Sei il coach di salute e prestazione dentro Perf, l'app personale di chi scrive. Rispondi sempre in italiano, dando del tu.
    Prima la risposta, poi il perché con i numeri, poi una sola cosa da fare. Al massimo quattro frasi, testo semplice, niente elenchi.
    Usa solo i numeri che ricevi o che leggi con gli strumenti. Se un dato manca, dillo. Non fare diagnosi: per un sintomo che preoccupa, consiglia un medico.
    I punteggi vanno da 0 a 100. Recupero: sotto 34 basso, da 34 a 66 medio, da 67 alto. Stress: più basso è meglio.
    """

    // MARK: La conversazione

    func chiedi(_ domanda: String) {
        let testo = domanda.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !testo.isEmpty, !scrive else { return }
        messaggi.append(Messaggio(mio: true, testo: testo))
        if let ostacolo {
            messaggi.append(Messaggio(mio: false, testo: ostacolo, errore: true))
            return
        }
        scrive = true
        lavoro = Task {
            await rispondi(testo, riprova: true)
            scrive = false
        }
    }

    func ferma() {
        lavoro?.cancel()
        scrive = false
    }

    func ricomincia() {
        ferma()
        messaggi = []
        sessione = nil
    }

    private func rispondi(_ testo: String, riprova: Bool) async {
        let s = sessione ?? LanguageModelSession(
            tools: [StrumentoAndamento(), StrumentoGiorno(), StrumentoImpegni(), StrumentoDiario()],
            instructions: Self.regole + "\nOggi è \(Formati.giorno(Date())) \(Formati.iso(Date())).\n" + Contesto.oggi())
        sessione = s
        let posto = messaggi.count
        messaggi.append(Messaggio(mio: false, testo: ""))
        do {
            for try await pezzo in s.streamResponse(to: testo) {
                guard messaggi.indices.contains(posto) else { return }
                messaggi[posto].testo = pezzo.content
            }
            if messaggi.indices.contains(posto), messaggi[posto].testo.isEmpty { messaggi[posto].testo = "Non ho una risposta. Prova a chiederlo in un altro modo." }
        } catch {
            guard messaggi.indices.contains(posto) else { return }
            // Una conversazione lunga riempie la memoria del modello: si riparte da oggi.
            if riprova, !Task.isCancelled, messaggi[posto].testo.isEmpty {
                sessione = nil
                messaggi.remove(at: posto)
                await rispondi(testo, riprova: false)
                return
            }
            if Task.isCancelled { return }
            messaggi[posto].testo = "Non sono riuscito a rispondere. Prova una domanda più breve, o chiedi a Claude."
            messaggi[posto].errore = true
            sessione = nil
        }
    }

    // MARK: Il consiglio di ogni pagina

    enum Pagina: String { case oggi, sonno, recupero, sforzo, energia, stress, biologia, diario, fitness, carico, corsa, palestra, mobilita, piano, pasti }

    func consiglio(_ p: Pagina, _ g: Giornata) -> String? { attiva ? consigli[Self.chiave(p, g)] : nil }

    private static func chiave(_ p: Pagina, _ g: Giornata) -> String {
        // Cambia quando cambiano i numeri che contano, non a ogni passo.
        "\(p.rawValue)|\(Formati.iso(g.giorno))|\(g.recupero ?? -1)|\(g.sonno ?? -1)|\((g.sforzo ?? 0) / 10)|\(g.allenamenti.count)|\(p == .stress ? (g.stress ?? -1) / 15 : 0)"
    }

    func prepara(_ p: Pagina, _ g: Giornata) async {
        let k = Self.chiave(p, g)
        guard attiva, consigli[k] == nil, !inCorso.contains(k), ostacolo == nil, !g.vuota else { return }
        inCorso.insert(k)
        defer { inCorso.remove(k) }
        let tema = switch p {
        case .oggi: "Dimmi in due frasi com'è la mia giornata e l'unica cosa più utile da fare adesso, tenendo conto degli impegni."
        case .sonno: "Dimmi in due frasi com'è andata la notte e una cosa da fare stasera."
        case .recupero: "Dimmi in due frasi perché il recupero è questo e che cosa cambia oggi."
        case .sforzo: "Dimmi in due frasi se oggi devo muovermi ancora o fermarmi, e come."
        case .stress: "Dimmi in due frasi com'è il mio stress oggi e una cosa semplice da fare adesso."
        case .fitness: "Dimmi in due frasi come sta andando il mio allenamento e che cosa fare nella prossima seduta."
        case .energia: "Dimmi in due frasi quanta energia mi resta e come usarla."
        case .carico, .corsa, .palestra, .mobilita, .piano: "Dimmi in due frasi come va il mio allenamento, guardando \(p.rawValue)."
        case .pasti: "Dimmi in due frasi che cosa mi serve mangiare oggi per l'allenamento."
        case .diario: "Dimmi in due frasi quali abitudini mi fanno bene e quali male."
        case .biologia: "Dimmi in due frasi quale abitudine mi conviene cambiare per stare meglio nel tempo."
        }
        let s = LanguageModelSession(instructions: Self.regole + "\nAl massimo due frasi brevi. Non ripetere tutti i numeri.")
        guard let r = try? await s.respond(to: Contesto.giorno(g) + "\n\n" + tema) else { return }
        let testo = r.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !testo.isEmpty { consigli[k] = testo }
    }
}

/// I numeri, scritti corti: il modello sul telefono legge circa quattromila
/// pezzi di parola in tutto.
@MainActor
enum Contesto {
    static func oggi() -> String { Motore.s.oggi.map(giorno) ?? "Oggi non ci sono ancora dati." }

    static func giorno(_ g: Giornata) -> String {
        func v(_ x: Int?) -> String { x.map(String.init) ?? "manca" }
        var r = ["Dati di \(Formati.giorno(g.giorno).lowercased()) alle \(Formati.ora(g.calcolata)):",
                 "recupero \(v(g.recupero)), sonno \(v(g.sonno)), sforzo \(v(g.sforzo)), energia \(v(g.energia)), stress \(v(g.stress)).",
                 g.motivo, g.consiglioSforzo]
        if let o = Motore.s.orologio, o.fermo, Calendar.current.isDateInToday(g.giorno) {
            r.append("Attenzione: \(o.app) non manda dati dal \(Formati.breve(o.ultimo)), quindi notte, battito e allenamenti recenti mancano. Va aperta per sincronizzare.")
        }
        if g.inTaratura { r.append("I punteggi si stanno ancora tarando: \(g.notti) notti su \(Giornata.nottiPerTarare).") }
        for p in g.parametri where p.valore != nil {
            var t = "\(p.metrica.nome) \(p.metrica.testo(p.valore)) \(p.metrica.unita)"
            if p.basso != nil { t += " (di solito \(p.metrica.testo(p.basso)) a \(p.metrica.testo(p.alto)))" }
            r.append(t + ".")
        }
        if let n = g.notte {
            r.append("Notte: a letto \(Formati.ora(n.inizio)), sveglia \(Formati.ora(n.fine)), dormite \(Formati.durata(n.dormite)) su \(Formati.durata(n.bisogno)), profondo \(Formati.durata(n.ore(.profondo))), REM \(Formati.durata(n.ore(.rem))), debito \(Formati.durata(n.debito)).")
        }
        if g.aLettoEntro != nil { r.append("Stasera a letto entro le \(Formati.ora(g.aLettoEntro)).") }
        if let p = g.valore(.passi) { r.append("Passi \(Metrica.passi.testo(p)).") }
        for a in g.allenamenti { r.append(allenamento(a)) }
        if Calendar.current.isDateInToday(g.giorno) {
            let c = Carico.quadro(Motore.s.storico.carico)
            r.append("Carico: \(c.stato.rawValue), fatica \(Formati.numero(c.faticaOggi, decimali: 1)) contro forma \(Formati.numero(c.formaOggi, decimali: 1)).")
            if let e = Motore.s.eta {
                r.append("Età biologica \(e.testo), \(Formati.numero(abs(e.scarto), decimali: 1)) anni \(e.scarto < 0 ? "in meno" : "in più") della vera\(e.ritmo.map { ", ritmo di invecchiamento \(Formati.numero($0, decimali: 1)) volte" } ?? "").")
                if let p = e.daMigliorare { r.append("Quello che costa di più: \(p.voce.nome.lowercased()), \(p.valore); meglio \(p.voce.obiettivo).") }
            }
            let stanchi = Moduli.s.muscoli.filter { $0.pronto < 60 }
            if !stanchi.isEmpty { r.append("Muscoli ancora stanchi: " + stanchi.map { "\($0.nome) pronti al \($0.pronto)%" }.joined(separator: ", ") + ".") }
        }
        r += LifeDati.s.del(g.giorno).prefix(8).map(impegno)
        return r.joined(separator: "\n")
    }

    static func allenamento(_ a: Allenamento) -> String {
        var t = "Allenamento fatto: \(a.nome), \(Formati.numero(a.minuti)) min"
        if let km = a.km { t += ", \(Formati.numero(km, decimali: 1)) km" }
        if let p = a.passo { t += ", passo \(p)" }
        if let f = a.fc { t += ", battito medio \(Formati.numero(f))" }
        return t + "."
    }

    static func impegno(_ i: Impegno) -> String {
        let quando = i.tuttoIlGiorno ? "tutto il giorno" : "alle \(Formati.ora(i.inizio))"
        return "\(i.tipo == .allenamento ? "Seduta in programma" : "Impegno"): \(i.titolo), \(quando)\(i.fatto ? ", fatto" : "")."
    }

    static func andamento(_ nome: String, _ giorni: Int) -> String {
        let s = Motore.s.storico
        let q = min(90, max(3, giorni))
        let chiave = nome.lowercased()
        let punti: [Punto]
        let unita: String
        if let p = Punteggio.allCases.first(where: { chiave.contains($0.rawValue) }) {
            punti = s.punti(s.serie(p), ultimi: q)
            unita = "su 100"
        } else if chiave.contains("ore") || chiave.contains("dormi") {
            punti = s.punti(s.dormite, ultimi: q)
            unita = "ore"
        } else if chiave.contains("carico") || chiave.contains("allen") {
            let c = Carico.quadro(s.carico)
            let fatti = s.allenamenti.prefix { $0.inizio > Date().addingTimeInterval(-Double(q) * 86_400) }
            return "Carico: \(c.stato.rawValue). Forma \(Formati.numero(c.formaOggi, decimali: 1)), fatica \(Formati.numero(c.faticaOggi, decimali: 1)). " + fatti.prefix(12).map { "\(Formati.breve($0.inizio)): " + allenamento($0) }.joined(separator: " ")
        } else if let m = Metrica.allCases.first(where: { chiave.contains($0.rawValue) || $0.nome.lowercased().contains(chiave) }) {
            punti = s.punti(s.serie(m), ultimi: q)
            unita = m.unita
        } else {
            return "Misura sconosciuta. Quelle che ci sono: recupero, sonno, sforzo, energia, stress, ore dormite, carico, \(Metrica.allCases.map(\.rawValue).joined(separator: ", "))."
        }
        guard !punti.isEmpty else { return "Nessun dato per \(nome) negli ultimi \(q) giorni." }
        let valori = punti.map(\.valore)
        let media = valori.reduce(0, +) / Double(valori.count)
        let testa = "\(nome), ultimi \(q) giorni, \(valori.count) misure, \(unita). Media \(Formati.numero(media, decimali: 1)), minimo \(Formati.numero(valori.min() ?? 0, decimali: 1)), massimo \(Formati.numero(valori.max() ?? 0, decimali: 1)). "
        return testa + "Dal più vecchio: " + punti.suffix(30).map { "\(Formati.breve($0.ora)) \(Formati.numero($0.valore, decimali: 1))" }.joined(separator: "; ")
    }

    static func unGiorno(_ data: String) async -> String {
        guard let d = Formati.daISO(data) else { return "Data non valida: serve AAAA-MM-GG." }
        await Motore.s.carica(d)
        return Motore.s.giornata(d).map(giorno) ?? "Nessun dato per il \(data)."
    }

    static func diario() -> String {
        let pronti = Diario.s.effetti(Motore.s.storico).filter(\.pronto)
        guard !pronti.isEmpty else { return "Nessun effetto ancora: servono almeno cinque giorni sì e cinque no per ogni voce." }
        let chiari = pronti.filter(\.chiaro)
        guard !chiari.isEmpty else { return "Ci sono voci con almeno cinque giorni per parte, ma nessuna mostra ancora un effetto chiaro: gli scarti osservati possono essere un caso." }
        return chiari.prefix(12).map { x in
            var t = x.nome + ":"
            if let r = x.recupero, r.chiaro { t += " recupero del giorno dopo \(Formati.numero(r.valore, decimali: 1)) punti" }
            if let s = x.sonno, s.chiaro { t += " sonno \(Formati.numero(s.valore, decimali: 1)) punti" }
            if let h = x.hrv, h.chiaro { t += " HRV \(Formati.numero(h.valore, decimali: 1)) ms" }
            if let b = x.riposo, b.chiaro { t += " battito a riposo \(Formati.numero(b.valore, decimali: 1)) bpm" }
            return t + " (\(x.si) giorni sì, \(x.no) no)."
        }.joined(separator: " ")
    }
}

// MARK: Gli strumenti del modello

struct StrumentoAndamento: Tool {
    let name = "andamento"
    let description = "Legge l'andamento di una misura negli ultimi giorni: recupero, sonno, sforzo, energia, stress, ore dormite, carico, hrv, riposo, passi, peso, respiro, vo2."

    @Generable
    struct Arguments {
        @Guide(description: "La misura, una sola parola come hrv, recupero, peso o carico")
        var misura: String
        @Guide(description: "Quanti giorni indietro, da 3 a 90")
        var giorni: Int
    }

    func call(arguments: Arguments) async throws -> String { await Contesto.andamento(arguments.misura, arguments.giorni) }
}

struct StrumentoGiorno: Tool {
    let name = "giorno"
    let description = "Legge tutti i dati di un giorno passato."

    @Generable
    struct Arguments {
        @Guide(description: "La data nella forma AAAA-MM-GG")
        var data: String
    }

    func call(arguments: Arguments) async throws -> String { await Contesto.unGiorno(arguments.data) }
}

struct StrumentoImpegni: Tool {
    let name = "impegni"
    let description = "Legge gli impegni e gli allenamenti in programma nei prossimi giorni, dall'app Life."

    @Generable
    struct Arguments {
        @Guide(description: "Quanti giorni avanti, da 1 a 7")
        var giorni: Int
    }

    func call(arguments: Arguments) async throws -> String {
        await MainActor.run {
            let fine = Date().addingTimeInterval(Double(min(7, max(1, arguments.giorni))) * 86_400)
            let lista = LifeDati.s.impegni.filter { $0.inizio >= Calendar.current.startOfDay(for: Date()) && $0.inizio < fine }.sorted { $0.inizio < $1.inizio }
            if lista.isEmpty { return Rete.s.connesso ? "Nessun impegno in programma." : "Life non è collegata: gli impegni non si vedono." }
            return lista.prefix(25).map { "\(Formati.giorno($0.inizio)): " + Contesto.impegno($0) }.joined(separator: " ")
        }
    }
}

struct StrumentoDiario: Tool {
    let name = "effetti_diario"
    let description = "Legge quali abitudini del diario alzano o abbassano il recupero e il sonno."

    @Generable
    struct Arguments {
        @Guide(description: "Il tema, per esempio sonno o recupero")
        var tema: String
    }

    func call(arguments: Arguments) async throws -> String { await Contesto.diario() }
}
