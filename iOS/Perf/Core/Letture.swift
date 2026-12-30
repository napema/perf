import Foundation
import LifeModuli
import Observation

/// Quello che Claude ha scritto di ogni pagina, di ogni seduta e del piano. Lo
/// prepara il server di casa quando arrivano dati nuovi; qui si legge e basta.
@MainActor
@Observable
final class Letture {
    static let s = Letture()

    struct Punto: Codable, Hashable, Sendable {
        var nome: String
        var valore: String
        var nota: String
        /// bene, attenzione o neutro.
        var segno: String
    }

    struct Parte: Codable, Hashable, Sendable {
        var titolo: String
        var testo: String
    }

    struct Lettura: Codable, Hashable, Sendable {
        var titolo: String
        var breve: String
        /// Come scriveva Claude prima delle sezioni: un testo solo.
        var analisi: String
        var fare: String
        var punti: [Punto]
        var sezioni: [Parte]?
        /// Che cosa è successo di nuovo, solo quando il consiglio di oggi è diverso da quello di prima.
        var cambiato: String?
        /// Che cosa verrebbe da chiedere a Claude leggendo questa pagina.
        var domanda: String?

        /// La conclusione e che cosa fare, in fila.
        var consiglio: String { fare.isEmpty || breve.contains(fare) ? breve : "\(breve) \(fare)" }

        /// Pezzi corti da leggere uno alla volta. Un testo vecchio si divide ogni due frasi.
        var parti: [Parte] {
            if let sezioni, !sezioni.isEmpty { return sezioni }
            var frasi: [String] = []
            analisi.enumerateSubstrings(in: analisi.startIndex..., options: .bySentences) { f, _, _, _ in
                if let f = f?.trimmingCharacters(in: .whitespacesAndNewlines), !f.isEmpty { frasi.append(f) }
            }
            return stride(from: 0, to: frasi.count, by: 2).map { i in
                Parte(titolo: "", testo: frasi[i..<min(i + 2, frasi.count)].joined(separator: " "))
            }
        }
    }

    /// Le frasi per gli avvisi: Perf li mette in coda sul telefono, con le parole già pronte.
    struct Frasi: Codable, Hashable, Sendable {
        var seduta = ""
        var sera = ""
        var domattina = ""
    }

    struct Giorno: Codable, Hashable, Sendable {
        var quando: Date
        var pagine: [String: Lettura]
        var misure: [String: String]
        var momenti: [String: Momento]?
        var frasi: Frasi?
        /// Perché un'abitudine può avere quell'effetto, con l'id del diario.
        var abitudini: [String: String]?
    }

    /// Un cambio alla seduta di oggi, da accettare o lasciare com'è.
    struct Proposta: Codable, Hashable, Sendable {
        var id: String
        var giorno: String
        var modifica: Piano.Modifica
        var seduta: String
        var rifiutata: Bool
    }

    /// Com'è andata l'ultima settimana finita.
    struct Settimana: Codable, Hashable, Sendable {
        struct Scoperta: Codable, Hashable, Sendable {
            var titolo: String
            var testo: String
            var prova: String
        }
        var dal: String
        var al: String
        var voto: String
        var lettura: Lettura
        var scoperte: [Scoperta]
        var prossima: Parte
        var quando: Date
    }

    struct PerSeduta: Codable, Hashable, Sendable {
        var breve: String
        var come: String
        var salti: String
    }

    struct Piano: Codable, Hashable, Sendable {
        struct Oggi: Codable, Hashable, Sendable {
            var titolo: String
            var testo: String
            var ora: String?
            var minuti: Int?
        }

        struct Saltata: Codable, Hashable, Sendable, Identifiable {
            var id: String
            var titolo: String
            var data: String
            var scelta: String
            var testo: String
        }

        struct Modifica: Codable, Hashable, Sendable, Identifiable {
            var id: String
            var azione: String
            var titolo: String
            var primaData: String
            var primaOra: String?
            var data: String?
            var ora: String?
            var dopo: String
            var perche: String
            var fatta: Bool
            var errore: String?
        }

        var id: String
        var quando: Date
        var titolo: String
        var sintesi: String
        var oggi: Oggi?
        var saltate: [Saltata]
        var modifiche: [Modifica]
        var errore: String?
        var applicato: Date?
        /// Il piano è cambiato dopo, in chat: queste proposte non valgono più.
        var superato: Date?
    }

    private struct Copia: Codable {
        var giorni: [String: Giorno] = [:]
        var sedute: [String: PerSeduta] = [:]
        var allenamenti: [String: Lettura] = [:]
        var domande: [String] = []
        var piano: Piano?
        var memoria = ""
        var dimentica: [String] = []
        var visti: [String: Double] = [:]
        /// Le sedute saltate di cui ci si è già occupati: non si ripropongono.
        var gestite: [String] = []
        var proposta: Proposta?
        var settimana: Settimana?
    }

    private var c: Copia
    /// Da quando Claude sta scrivendo le analisi, se le sta scrivendo.
    private(set) var scrive: Date?
    private(set) var errore: String?
    private(set) var chiestaAnalisi: Date?
    private(set) var chiestoPiano: (id: String, quando: Date)?
    private(set) var chiestaModifica: Date?
    /// Quella appena toccata, finché il server non conferma.
    private(set) var rispostaProposta: (id: String, si: Bool, quando: Date)?
    @ObservationIgnored private var inEsame: [String] = []

    init() { c = Archivio.leggi(Copia.self, "letture") ?? Copia() }

    var domande: [String] { c.domande }
    var piano: Piano? { c.piano }
    var memoria: String { c.memoria }

    func pagina(_ p: Intelligenza.Pagina, _ giorno: Date) -> Lettura? { c.giorni[Formati.iso(giorno)]?.pagine[p.rawValue] }
    func misura(_ m: Metrica, _ giorno: Date) -> String? { c.giorni[Formati.iso(giorno)]?.misure[Invio.chiave(m)] }
    /// Gli effetti si spostano piano: vale l'ultima spiegazione scritta.
    func abitudine(_ id: String) -> String? { c.giorni.sorted { $0.key > $1.key }.lazy.compactMap { $0.value.abitudini?[id] }.first { !$0.isEmpty } }
    func quando(_ giorno: Date) -> Date? { c.giorni[Formati.iso(giorno)]?.quando }
    func seduta(_ id: String) -> PerSeduta? { c.sedute[id] }
    func momento(_ p: ParteGiorno, _ giorno: Date) -> Momento? { c.giorni[Formati.iso(giorno)]?.momenti?[p.rawValue] }
    func frasi(_ giorno: Date) -> Frasi? { c.giorni[Formati.iso(giorno)]?.frasi }
    var settimana: Settimana? { c.settimana }
    /// La proposta di oggi, se è ancora da decidere o è appena stata applicata.
    func proposta(_ seduta: String) -> Proposta? {
        guard let p = c.proposta, p.giorno == Formati.iso(Date()), p.seduta == seduta, !p.rifiutata else { return nil }
        return rispostaProposta?.id == p.id && rispostaProposta?.si == false ? nil : p
    }
    func allenamento(_ a: Allenamento) -> Lettura? { c.allenamenti["\(Formati.iso(a.inizio)) \(Formati.ora(a.inizio))"] }

    /// Claude sta lavorando alle pagine. Dopo otto minuti non ci si crede più.
    var analizza: Bool {
        func recente(_ d: Date?, _ minuti: Double) -> Bool { d.map { Date().timeIntervalSince($0) < minuti * 60 } ?? false }
        return recente(scrive, 8) || recente(chiestaAnalisi, 1.5)
    }
    /// Le sedute saltate che aspettano ancora una decisione.
    var daRicalibrare: [PonteLife.Seduta] { Moduli.s.saltate.filter { !c.gestite.contains($0.id) } }
    /// Le proposte non ancora applicate, finché sono fresche.
    var proposte: Int {
        guard let p = c.piano, p.errore == nil, p.applicato == nil, Date().timeIntervalSince(p.quando) < 86_400 else { return 0 }
        return p.modifiche.count(where: { !$0.fatta })
    }

    func ignora(_ sedute: [PonteLife.Seduta]) {
        gestite(sedute.map(\.id))
        Archivio.scrivi(c, "letture")
    }

    private func gestite(_ id: [String]) {
        let nuove = id.filter { !c.gestite.contains($0) }
        c.gestite = Array((c.gestite + nuove).suffix(60))
    }

    var controlla: Bool { chiestoPiano != nil }
    var applica: Bool { chiestaModifica != nil }
    /// Finché si aspetta qualcosa conviene guardare più spesso.
    var attesa: Bool { analizza || controlla || applica || rispostaProposta != nil }

    // MARK: Leggere

    func leggi() async {
        guard Rete.s.connesso else { return }
        // Solo le righe cambiate: le analisi pesano, e si guarda spesso.
        let chiavi = ["perf_letture", "perf_piano", "perf_memoria"]
        let nuove = chiavi.map { "and(chiave.eq.\($0),up.gt.\(Int64(c.visti[$0] ?? 0)))" }.joined(separator: ",")
        guard let righe = try? await Rete.s.righe("atlas_meta", "select=chiave,up,valore&modulo=eq.allenamenti&or=(\(nuove))", da: 0, a: 5) else { return scaduto() }
        for r in righe {
            switch r.chiave.t {
            case "perf_letture": letture(r.valore)
            case "perf_piano": piano(r.valore)
            case "perf_memoria":
                c.memoria = r.valore.testo.t
                c.dimentica = r.valore.dimentica.list.compactMap(\.str)
            default: continue
            }
            c.visti[r.chiave.t] = r.up.d
        }
        scaduto()
        guard !righe.isEmpty else { return }
        Archivio.scrivi(c, "letture")
        Riquadro.aggiorna()
        // Le frasi degli avvisi già in coda prendono le parole nuove.
        await Avvisi.aggiorna()
    }

    private static func data(_ j: J) -> Date? { j.vero ? Date(timeIntervalSince1970: j.d / 1000) : nil }

    private static func lettura(_ j: J) -> Lettura? {
        guard let breve = j.breve.str, !breve.isEmpty else { return nil }
        return Lettura(titolo: j.titolo.t, breve: breve, analisi: j.analisi.t, fare: j.fare.t,
                       punti: j.punti.list.map { Punto(nome: $0.nome.t, valore: $0.valore.t, nota: $0.nota.t, segno: $0.segno.t) },
                       sezioni: j.sezioni.list.map { Parte(titolo: $0.titolo.t, testo: $0.testo.t) }, cambiato: j.cambiato.str.flatMap { $0.isEmpty ? nil : $0 }, domanda: j.domanda.str.flatMap { $0.isEmpty ? nil : $0 })
    }

    private static func momento(_ j: J, _ riserva: Date?) -> Momento? {
        guard !j.titolo.t.isEmpty, !j.testo.t.isEmpty else { return nil }
        return Momento(titolo: j.titolo.t, testo: j.testo.t, fare: j.fare.t, porta: j.porta.t, quando: data(j.quando) ?? riserva ?? Date())
    }

    private static func modifica(_ m: J) -> Piano.Modifica {
        Piano.Modifica(id: m.id.t, azione: m.azione.t, titolo: m.titolo.t, primaData: m.prima.data.t, primaOra: m.prima.ora.str, data: m.data.str, ora: m.ora.str,
                       dopo: m.dopo.t, perche: m.perche.t, fatta: m.fatta.vero, errore: m.errore.str)
    }

    private static func proposta(_ p: J) -> Proposta? {
        guard let id = p.id.str, let m = p.modifiche.list.first else { return nil }
        return Proposta(id: id, giorno: p.giorno.t, modifica: modifica(m), seduta: m.seduta.t, rifiutata: p.rifiutata.vero)
    }

    private static func settimana(_ s: J) -> Settimana? {
        guard var l = lettura(s) else { return nil }
        l.fare = ""
        return Settimana(dal: s.dal.t, al: s.al.t, voto: s.voto.t, lettura: l,
                         scoperte: s.scoperte.list.map { .init(titolo: $0.titolo.t, testo: $0.testo.t, prova: $0.prova.t) },
                         prossima: Parte(titolo: s.prossima.titolo.t, testo: s.prossima.testo.t), quando: data(s.quando) ?? Date())
    }

    private func letture(_ v: J) {
        c.giorni = v.giorni.dict.mapValues { g in
            Giorno(quando: Self.data(g.quando) ?? .distantPast, pagine: g.pagine.dict.compactMapValues(Self.lettura), misure: g.misure.dict.compactMapValues(\.str),
                   momenti: g.momenti.dict.compactMapValues { Self.momento($0, Self.data(g.quando)) },
                   frasi: Frasi(seduta: g.avvisi.seduta.t, sera: g.avvisi.sera.t, domattina: g.avvisi.domattina.t), abitudini: g.abitudini.dict.compactMapValues(\.str))
        }
        c.proposta = Self.proposta(v.proposta)
        c.settimana = Self.settimana(v.settimana)
        if let r = rispostaProposta, let p = c.proposta, p.id == r.id, p.rifiutata || p.modifica.fatta || p.modifica.errore != nil { rispostaProposta = nil }
        c.sedute = v.sedute.dict.compactMapValues { s in s.breve.str.map { PerSeduta(breve: $0, come: s.come.t, salti: s.salti.t) } }
        c.allenamenti = v.allenamenti.dict.compactMapValues(Self.lettura)
        c.domande = v.domande.list.compactMap(\.str)
        scrive = Self.data(v.scrive)
        errore = v.errore.str
        if let q = chiestaAnalisi, scrive != nil || (Self.data(v.quando) ?? .distantPast) > q { chiestaAnalisi = nil }
    }

    private func piano(_ v: J) {
        guard let id = v.id.str else { return }
        let finito = !v.scrive.vero
        if finito {
            let o = v.oggi
            c.piano = Piano(
                id: id, quando: Self.data(v.quando) ?? Date(), titolo: v.titolo.t, sintesi: v.sintesi.t,
                oggi: o.testo.vero ? Piano.Oggi(titolo: o.titolo.t, testo: o.testo.t, ora: o.ora.str, minuti: o.minuti.int) : nil,
                saltate: v.saltate.list.map { Piano.Saltata(id: $0.id.t, titolo: $0.titolo.t, data: $0.data.t, scelta: $0.scelta.t, testo: $0.testo.t) },
                modifiche: v.modifiche.list.map(Self.modifica),
                errore: v.errore.str, applicato: Self.data(v.applicato), superato: Self.data(v.superato))
        }
        if finito, let p = c.piano, p.errore == nil { gestite(p.saltate.map(\.id)) }
        if finito, chiestoPiano?.id == id {
            chiestoPiano = nil
            if c.piano?.errore == nil { gestite(inEsame) }
        }
        if let q = chiestaModifica, let a = Self.data(v.applicato), a > q.addingTimeInterval(-60) { chiestaModifica = nil }
    }

    /// Un'attesa non dura per sempre.
    private func scaduto() {
        if let q = chiestoPiano, Date().timeIntervalSince(q.quando) > 7 * 60 {
            chiestoPiano = nil
            c.piano = Piano(id: q.id, quando: Date(), titolo: "", sintesi: "", saltate: [], modifiche: [], errore: "Il server di casa non ha risposto. Controlla che il servizio coach sia acceso.")
        }
        if let q = chiestaModifica, Date().timeIntervalSince(q) > 90 { chiestaModifica = nil }
        if let q = chiestaAnalisi, Date().timeIntervalSince(q) > 90 { chiestaAnalisi = nil }
        if let r = rispostaProposta, Date().timeIntervalSince(r.quando) > 90 { rispostaProposta = nil }
    }

    // MARK: Chiedere

    private static var ms: J { .num((Date().timeIntervalSince1970 * 1000).rounded()) }

    func rianalizza() async {
        chiestaAnalisi = Date()
        await Invio.s.manda(subito: true)
        do { try await Coach.s.richiedi(["analizza": Self.ms]) } catch { chiestaAnalisi = nil }
        Coach.s.guarda()
    }

    func controllaPiano(nota: String = "") async {
        let id = UUID().uuidString.lowercased()
        chiestoPiano = (id, Date())
        inEsame = Moduli.s.saltate.map(\.id)
        await Invio.s.manda(subito: true)
        do {
            try await Coach.s.richiedi(["check": .obj(["id": .str(id), "nota": .str(nota), "quando": Self.ms])])
        } catch {
            chiestoPiano = nil
            c.piano = Piano(id: id, quando: Date(), titolo: "", sintesi: "", saltate: [], modifiche: [], errore: "La richiesta non è partita: \(error.localizedDescription)")
        }
        Coach.s.guarda()
    }

    /// Solo quelle scelte: il piano non cambia mai da solo.
    func applica(_ quali: Set<String>) async {
        guard let p = c.piano, !quali.isEmpty else { return }
        chiestaModifica = Date()
        do {
            try await Coach.s.richiedi(["applica": .obj(["id": .str(p.id), "quali": .arr(quali.sorted().map { .str($0) }), "quando": Self.ms])])
        } catch { chiestaModifica = nil }
        Coach.s.guarda()
    }

    /// Sì o no al cambio proposto per la seduta di oggi. Con il no il piano resta com'è e oggi non si ripropone.
    func rispondi(_ p: Proposta, _ si: Bool) async {
        rispostaProposta = (p.id, si, Date())
        do {
            try await Coach.s.richiedi(["applica": .obj(["id": .str(p.id), "quali": .arr(si ? [.str(p.modifica.id)] : []), "quando": Self.ms])])
        } catch { rispostaProposta = nil }
        Coach.s.guarda()
    }

    // MARK: La memoria

    func scriviMemoria(_ testo: String) async throws {
        c.memoria = testo
        try await mandaMemoria()
    }

    func dimentica(_ id: String) async throws {
        c.dimentica = Array((c.dimentica + [id]).suffix(100))
        try await mandaMemoria()
    }

    func dimenticato(_ id: String) -> Bool { c.dimentica.contains(id) }

    private func mandaMemoria() async throws {
        try await Coach.s.scrivi("perf_memoria", .obj(["testo": .str(c.memoria), "dimentica": .arr(c.dimentica.map { .str($0) })]))
        Archivio.scrivi(c, "letture")
    }

    func uscito() {
        c = Copia()
        (scrive, errore, chiestaAnalisi, chiestoPiano, chiestaModifica) = (nil, nil, nil, nil, nil)
        Archivio.scrivi(c, "letture")
    }
}
