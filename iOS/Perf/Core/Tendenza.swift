import Foundation
import SwiftUI

/// Tutto quello che si può guardare nel tempo, un valore al giorno. Ogni scheda e ogni pagina di andamento parte da qui.
enum Tendenza: Hashable, Identifiable, Sendable {
    case punteggio(Punteggio), metrica(Metrica)
    case durata, rem, profondo, banca, letto, sveglia, efficienza, calo
    case stressVeglia, stressSonno, cardio, obiettivo

    var id: Self { self }

    static let sonno: [Tendenza] = [.punteggio(.sonno), .durata, .banca, .rem, .profondo, .efficienza, .calo, .letto, .sveglia]
    static let recupero: [Tendenza] = [.punteggio(.recupero), .metrica(.hrv), .metrica(.riposo), .metrica(.respiro), .metrica(.ossigeno), .metrica(.polso), .metrica(.temperatura)]
    static let sforzo: [Tendenza] = [.punteggio(.sforzo), .obiettivo, .cardio, .metrica(.esercizio), .metrica(.energia), .metrica(.passi), .metrica(.distanza), .metrica(.battito)]
    static let energia: [Tendenza] = [.punteggio(.energia), .punteggio(.stress), .stressVeglia, .stressSonno]
    static let corpo: [Tendenza] = [Metrica.vo2, .peso, .grasso, .sistolica, .diastolica].map { .metrica($0) }
    static let nutrizione: [Tendenza] = [.metrica(.acqua), .metrica(.caffeina)]
    static let gruppi: [(String, [Tendenza])] = [("Sforzo", sforzo), ("Recupero", recupero), ("Sonno", sonno), ("Stress ed energia", energia), ("Corpo", corpo), ("Nutrizione", nutrizione)]

    /// Le altre da cui si passa con un tocco.
    var sorelle: [Tendenza] { Self.gruppi.first { $0.1.contains(self) }?.1 ?? [self] }

    var nome: String {
        switch self {
        case .punteggio(let p): "Punteggio di \(p.nome.lowercased())"
        case .metrica(let m): m.nome
        case .durata: "Durata del sonno"
        case .rem: "Sonno REM"
        case .profondo: "Sonno profondo"
        case .banca: "Banca del sonno"
        case .letto: "Ora di andare a letto"
        case .sveglia: "Ora del risveglio"
        case .efficienza: "Efficienza"
        case .calo: "Calo del battito"
        case .stressVeglia: "Stress da fermo"
        case .stressSonno: "Stress nel sonno"
        case .cardio: "Carico cardio"
        case .obiettivo: "Rispetto all'obiettivo"
        }
    }

    /// Per le pillole, dove lo spazio è poco.
    var corto: String {
        switch self {
        case .punteggio: "Punteggio"
        case .durata: "Durata"
        case .rem: "REM"
        case .profondo: "Profondo"
        case .banca: "Banca"
        case .letto: "A letto"
        case .sveglia: "Risveglio"
        case .cardio: "Carico"
        case .obiettivo: "Obiettivo"
        default: nome
        }
    }

    var oggetto: Oggetto {
        switch self {
        case .punteggio(let p): p.oggetto
        case .metrica(let m): m.oggetto
        case .calo: .cuore
        case .stressVeglia, .stressSonno: .mente
        case .cardio, .obiettivo: .attivita
        default: .sonno
        }
    }

    var colore: Color {
        switch self {
        case .punteggio(let p): return p.colore
        case .stressVeglia, .stressSonno: return .azzurro
        case .cardio, .obiettivo: return .arancio
        case .metrica(let m):
            if Self.recupero.contains(self) { return .verde }
            if Self.sforzo.contains(self) { return .arancio }
            return m == .acqua ? .azzurro : m == .caffeina ? .ambra : .corallo
        default: return .lilla
        }
    }

    var unita: String {
        switch self {
        case .metrica(let m): m == .passi ? "" : m.unita
        case .efficienza, .calo: "%"
        case .obiettivo: "punti"
        default: ""
        }
    }

    /// Vero se salire è un bene. Nil se conta solo restare nella propria norma.
    var su: Bool? {
        switch self {
        case .punteggio(let p): p == .stress ? false : p == .sforzo ? nil : true
        case .metrica(let m): m.megliosu
        case .durata, .rem, .profondo, .banca, .efficienza, .calo: true
        case .stressVeglia, .stressSonno: false
        case .letto, .sveglia, .cardio, .obiettivo: nil
        }
    }

    var margine: Double {
        switch self {
        case .punteggio, .stressVeglia, .stressSonno, .obiettivo: 5
        case .metrica(let m): m.margine
        case .durata, .letto, .sveglia: 0.4
        case .rem, .profondo: 0.2
        case .banca: 1
        case .efficienza, .calo: 2
        case .cardio: 3
        }
    }

    /// Quello che si somma durante il giorno non si giudica a metà giornata.
    var giudica: Bool {
        switch self {
        case .punteggio(let p): p != .sforzo && p != .energia
        case .metrica(let m): !m.somma
        case .banca, .obiettivo, .cardio: false
        default: true
        }
    }

    var spiegazione: String {
        switch self {
        case .punteggio(.sforzo): "Quanto è stata pesante la giornata, dal battito e dal movimento."
        case .punteggio(.recupero): "Quanto è pronto il corpo al mattino: battito a riposo, HRV e sonno, contro il tuo solito."
        case .punteggio(.sonno): "Quanto hai dormito rispetto al bisogno, e quanto bene."
        case .punteggio(.energia): "Quanta ne è rimasta a fine giornata. Si carica dormendo e si consuma con movimento e stress."
        case .punteggio(.stress): "Quanto lavora il cuore quando sei fermo. Più basso è meglio."
        case .metrica(let m): m.spiegazione
        case .durata: "Le ore dormite davvero, senza i risvegli."
        case .rem: "Il sonno dei sogni: serve a memoria e umore. Arriva soprattutto nella seconda metà della notte."
        case .profondo: "Il sonno in cui il corpo si ripara. Arriva soprattutto nelle prime ore."
        case .banca: "Il conto fra ore dormite e ore che ti servivano nelle ultime due settimane. Sotto zero sei in debito: si ripaga con più notti un po' più lunghe, non con una sola."
        case .letto: "L'ora in cui ti sei messo a letto. Più è regolare, più dormi bene."
        case .sveglia: "L'ora in cui ti sei svegliato. Tenerla fissa è il modo migliore per regolare il sonno."
        case .efficienza: "Quanto del tempo a letto hai passato dormendo. Sopra l'85% va bene."
        case .calo: "Quanto scende il battito nel sonno rispetto a quello a riposo. Di solito, più scende più il corpo si è riposato."
        case .stressVeglia: "Lo stress medio da sveglio, solo nei momenti in cui eri fermo."
        case .stressSonno: "Lo stress medio della notte."
        case .cardio: "La media degli allenamenti degli ultimi sette giorni, pesati con il battito."
        case .obiettivo: "Di quanto lo sforzo del giorno è uscito dall'obiettivo. Zero vuol dire che ci sei rimasto dentro."
        }
    }

    func testo(_ v: Double) -> String {
        switch self {
        case .metrica(let m): return m.testo(v)
        case .durata, .rem, .profondo: return Formati.durata(v)
        case .banca: return "\(v < -0.01 ? "\u{2212}" : v > 0.01 ? "+" : "")\(Formati.durata(v))"
        case .letto, .sveglia: return Self.orario(v)
        case .obiettivo: return "\(v > 0 ? "+" : v < 0 ? "\u{2212}" : "")\(Formati.numero(abs(v)))"
        default: return Formati.numero(v)
        }
    }

    /// Una differenza fra due periodi, sempre con il segno.
    func scarto(_ d: Double) -> String {
        let segno = d > 0 ? "+" : "\u{2212}"
        switch self {
        case .durata, .rem, .profondo, .banca, .letto, .sveglia: return "\(segno)\(Formati.durata(abs(d)))"
        case .metrica(let m): return "\(segno)\(Formati.numero(abs(d), decimali: m.decimali)) \(unita)"
        default: return "\(segno)\(Formati.numero(abs(d))) \(unita)"
        }
    }

    /// L'ora al minuto: 24,7 è mezzanotte e quarantadue.
    static func orario(_ ore: Double) -> String {
        let m = Int((Formati.dentro24(ore) * 60).rounded()) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    struct Fetta: Identifiable {
        var nome: String
        var limiti: String
        var da: Double
        var a: Double
        var colore: Color
        var id: String { nome }
    }

    /// Le fasce in cui si contano i giorni.
    var fette: [Fetta] {
        let inf = Double.infinity, rosso = Color(esadecimale: 0xFF5A52)
        switch self {
        case .punteggio(.sonno):
            return [Fetta(nome: "Scarso", limiti: "sotto 60", da: -inf, a: 60, colore: .arancio), Fetta(nome: "Discreto", limiti: "60-74", da: 60, a: 75, colore: .ambra),
                    Fetta(nome: "Buono", limiti: "75-87", da: 75, a: 88, colore: .lilla), Fetta(nome: "Ottimo", limiti: "da 88", da: 88, a: inf, colore: .verde)]
        case .punteggio(.recupero):
            return [Fetta(nome: "Basso", limiti: "sotto 34", da: -inf, a: 34, colore: rosso), Fetta(nome: "Medio", limiti: "34-66", da: 34, a: 67, colore: .ambra), Fetta(nome: "Alto", limiti: "da 67", da: 67, a: inf, colore: .verde)]
        case .punteggio(.sforzo):
            return [Fetta(nome: "Leggero", limiti: "sotto 25", da: -inf, a: 25, colore: .azzurro), Fetta(nome: "Moderato", limiti: "25-49", da: 25, a: 50, colore: .ambra),
                    Fetta(nome: "Alto", limiti: "50-74", da: 50, a: 75, colore: .arancio), Fetta(nome: "Molto alto", limiti: "da 75", da: 75, a: inf, colore: rosso)]
        case .punteggio(.stress), .stressVeglia, .stressSonno:
            return [Fetta(nome: "Basso", limiti: "sotto 30", da: -inf, a: 30, colore: .azzurro), Fetta(nome: "Medio", limiti: "30-59", da: 30, a: 60, colore: .ambra), Fetta(nome: "Alto", limiti: "da 60", da: 60, a: inf, colore: .corallo)]
        case .durata:
            return [Fetta(nome: "Meno di 6 ore", limiti: "", da: -inf, a: 6, colore: .arancio), Fetta(nome: "Da 6 a 7 ore", limiti: "", da: 6, a: 7, colore: .ambra),
                    Fetta(nome: "Da 7 a 9 ore", limiti: "", da: 7, a: 9, colore: .lilla), Fetta(nome: "Più di 9 ore", limiti: "", da: 9, a: inf, colore: .azzurro)]
        case .banca:
            return [Fetta(nome: "In debito", limiti: "oltre mezz'ora", da: -inf, a: -0.5, colore: .arancio), Fetta(nome: "In pari", limiti: "", da: -0.5, a: 0.5, colore: .azzurro), Fetta(nome: "In credito", limiti: "", da: 0.5, a: inf, colore: .verde)]
        case .metrica(.passi):
            return [Fetta(nome: "Pochi", limiti: "sotto 5.000", da: -inf, a: 5000, colore: .arancio), Fetta(nome: "Medi", limiti: "fino a 10.000", da: 5000, a: 10_000, colore: .ambra), Fetta(nome: "Tanti", limiti: "da 10.000", da: 10_000, a: inf, colore: .verde)]
        default: return []
        }
    }

    /// Dove ha senso guardare i giorni della settimana.
    var perSettimana: Bool {
        switch self {
        case .durata, .letto, .sveglia, .punteggio(.sforzo), .punteggio(.stress), .metrica(.passi), .metrica(.esercizio), .metrica(.energia): true
        default: false
        }
    }
}

/// I valori di una tendenza, giorno per giorno, con la norma che si sposta insieme a loro.
struct Serie {
    struct Giorno: Identifiable, Hashable {
        var id: Date
        var valore: Double?
        var basso: Double?
        var alto: Double?
    }

    var giorni: [Giorno] = []
    /// Una misura che si prende ogni tanto, come il peso: in sette giorni non ce n'è abbastanza, la media ne guarda ventuno.
    var rada = false
    var finestra: Int { rada ? 21 : 7 }
    var valori: [Double?] { giorni.map(\.valore) }
    var ultimo: Giorno? { giorni.last { $0.valore != nil } }
    var vuota: Bool { ultimo == nil }

    /// La media dei giorni che finiscono in quel punto.
    func media(_ i: Int) -> Double? {
        guard giorni.indices.contains(i) else { return nil }
        let v = giorni[max(0, i - finestra + 1)...i].compactMap(\.valore)
        return v.count >= (rada ? 2 : 3) ? v.reduce(0, +) / Double(v.count) : nil
    }

    /// Quanto è cambiata la media in tanti giorni.
    func cambio(_ n: Int) -> Double? {
        let fine = giorni.count - 1
        guard let a = media(fine), let b = media(fine - n) else { return nil }
        return a - b
    }

    func medie(ultimi n: Int) -> [Punto] {
        (max(0, giorni.count - n - 1)..<giorni.count).compactMap { i in media(i).map { Punto(ora: giorni[i].id, valore: $0) } }
    }
}

@MainActor
extension Tendenza {
    /// Novanta giorni, o sette mesi per le misure di cui si tiene la storia lunga.
    func serie(lunga: Bool = false) -> Serie {
        let s = Motore.s.storico
        if lunga, let l = s.lungo {
            switch self {
            case .metrica(let m): if let v = l.metriche[m.rawValue] { return conRada(Self.con(v, l.giorni, margine)) }
            case .durata: return Self.con(l.dormite, l.giorni, margine)
            case .cardio: return Self.con(Self.fatica(l.giorni.count), l.giorni, margine)
            default: break
            }
        }
        return conRada(Self.con(valori(s), s.giorni, margine))
    }

    /// Chi si pesa quasi ogni giorno ha la media di sette giorni come per tutto il resto.
    private func conRada(_ s: Serie) -> Serie {
        guard case .metrica(let m) = self, [.peso, .grasso, .vo2].contains(m) else { return s }
        var s = s
        s.rada = s.valori.suffix(21).compactMap { $0 }.count < 10
        return s
    }

    /// Senza calcolare la norma: serve solo a sapere se c'è qualcosa.
    var haDati: Bool { valori(Motore.s.storico).contains { $0 != nil } }

    var haLunga: Bool {
        guard let l = Motore.s.storico.lungo else { return false }
        switch self {
        case .metrica(let m): return l.metriche[m.rawValue] != nil
        case .durata, .cardio: return true
        default: return false
        }
    }

    private static func fatica(_ n: Int) -> [Double?] {
        let q = Carico.quadro(Motore.s.storico.carico)
        // Le prime settimane partono da zero: non dicono niente.
        let v: [Double?] = q.fatica.enumerated().map { i, x in i < 21 && n > 100 ? nil : x }
        return Array(v.suffix(n))
    }

    private func valori(_ s: Storico) -> [Double?] {
        let m = Motore.s
        switch self {
        case .punteggio(let p): return s.serie(p)
        case .metrica(let x): return s.serie(x)
        case .durata: return s.dormite
        case .rem: return s.rem
        case .profondo: return s.profondo
        case .banca: return s.debito.map { $0.map { -$0 } }
        case .letto: return s.letto
        case .sveglia: return s.sveglia
        case .efficienza:
            return s.dormite.indices.map { i in
                guard let d = s.dormite[i], s.letto.indices.contains(i), s.sveglia.indices.contains(i), let da = s.letto[i], let a = s.sveglia[i] else { return nil }
                let ore = a + 24 - da
                return ore > 2 && ore < 16 ? min(100, d / ore * 100) : nil
            }
        case .calo: return m.serie(\.calo)
        case .stressVeglia: return m.serie(\.stressVeglia)
        case .stressSonno: return m.serie(\.stressSonno)
        case .cardio: return Self.fatica(s.giorni.count)
        case .obiettivo:
            let sforzi = s.serie(.sforzo)
            return s.giorni.enumerated().map { i, d in
                guard sforzi.indices.contains(i), let v = sforzi[i], let o = m.extra[Formati.iso(d)]?.obiettivo, o.count == 2 else { return nil }
                return v < Double(o[0]) ? v - Double(o[0]) : v > Double(o[1]) ? v - Double(o[1]) : 0
            }
        }
    }

    private static func con(_ v: [Double?], _ giorni: [Date], _ margine: Double) -> Serie {
        guard v.count == giorni.count else { return Serie() }
        return Serie(giorni: giorni.indices.map { i in
            let f = Parametro.fascia(Array(v[max(0, i - 30)..<i]), margine: margine)
            return Serie.Giorno(id: giorni[i], valore: v[i], basso: f?.0, alto: f?.1)
        })
    }

    /// Nella norma, sopra o sotto. Nil quando non ha senso dirlo.
    func norma(_ g: Serie.Giorno?) -> Norma? {
        guard let g, let b = g.basso, let a = g.alto else { return nil }
        if !giudica, Calendar.current.isDateInToday(g.id) { return nil }
        switch self {
        case .banca, .obiettivo, .cardio: return nil
        default: return Norma(g.valore, (b, a))
        }
    }

    /// Le parole e il colore sotto il valore.
    func stato(_ g: Serie.Giorno?) -> (testo: String, colore: Color, simbolo: String)? {
        guard let g, let v = g.valore else { return nil }
        switch self {
        case .banca: return abs(v) < 0.5 ? ("In pari", .azzurro, "equal.circle.fill") : v > 0 ? ("In credito", .verde, "arrow.up.circle.fill") : ("In debito", .arancio, "arrow.down.circle.fill")
        case .obiettivo: return v == 0 ? ("Dentro l'obiettivo", .verde, "checkmark.circle.fill") : (v > 0 ? "Sopra l'obiettivo" : "Sotto l'obiettivo", .azzurro, v > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
        case .cardio:
            let q = Carico.quadro(Motore.s.storico.carico)
            return Calendar.current.isDateInToday(g.id) ? (q.stato.rawValue, q.stato.colore, "gauge.with.needle") : nil
        default:
            guard let n = norma(g) else { return nil }
            // Uscire dalla norma dal lato buono non è un allarme.
            let colore: Color = n == .dentro ? .verde : su == nil ? .azzurro : n.buono(su: su) ? .verde : .arancio
            return (n.testo, colore, n == .dentro ? "checkmark.circle.fill" : n == .sopra ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
        }
    }
}
