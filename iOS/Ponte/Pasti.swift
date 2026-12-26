import Foundation

// I pasti: menu, scostamenti, bersagli e peso. Le regole sono quelle di Life, le pagine le disegna Perf.
// Il piano è il registro: quello che c'è nel menu conta come mangiato, si segna solo quello che cambia.

@discardableResult
private func pas(_ f: String, _ a: J...) -> J { Logica.s.chiama("pasti.\(f)", argomenti: a) }

public extension PonteLife {
    struct Macro: Equatable, Hashable, Sendable {
        public var kcal: Double
        public var p: Double
        public var c: Double
        public var g: Double

        public init(kcal: Double = 0, p: Double = 0, c: Double = 0, g: Double = 0) { (self.kcal, self.p, self.c, self.g) = (kcal, p, c, g) }

        init(_ j: J) { self.init(kcal: j.kcal.d, p: j["p"].d, c: j["c"].d, g: j["g"].d) }

        public static func + (a: Macro, b: Macro) -> Macro { Macro(kcal: a.kcal + b.kcal, p: a.p + b.p, c: a.c + b.c, g: a.g + b.g) }

        var json: J { ["kcal": .num(kcal), "p": .num(p), "c": .num(c), "g": .num(g)] }
    }

    struct Cibo: Identifiable, Equatable, Hashable, Sendable {
        /// Vuoto se non sta ancora fra i cibi salvati.
        public var id: String
        public var nome: String
        public var porzione: String
        public var macro: Macro
        public var acceso = true
        /// Quante volte è tornato, se è un'abitudine.
        public var volte = 0

        public init(id: String = "", nome: String, porzione: String = "", macro: Macro) { (self.id, self.nome, self.porzione, self.macro) = (id, nome, porzione, macro) }

        init(_ j: J) {
            self.init(id: j.id.t, nome: j.nome.t, porzione: j.porzione.t, macro: Macro(j))
            acceso = j.attivo != false
        }
    }

    struct GruppoCibi: Identifiable, Equatable, Sendable {
        public var id: String
        public var nome: String
        public var cibi: [Cibo]
    }

    struct Fascia: Identifiable, Equatable, Hashable, Sendable {
        public enum Stato: Sendable { case piano, cambiato, saltato, fuori, nonPrevisto, daScegliere }
        public var id: String
        public var nome: String
        public var ora: String
        public var stato: Stato
        /// Che cosa c'è nel piatto, a parole.
        public var cosa: String
        public var macro: Macro
        /// Si può scegliere il menu di questa fascia.
        public var aCasa: Bool
    }

    struct Extra: Identifiable, Equatable, Sendable {
        public var id: String
        public var nome: String
        public var ora: String
        public var macro: Macro
    }

    struct SedutaPasti: Identifiable, Equatable, Sendable {
        public var titolo: String
        public var ora: String
        public var colore: String
        public var id: String { ora + titolo }
    }

    struct GiornoPasti: Identifiable, Equatable, Sendable {
        public var data: String
        /// Duro, medio o riposo: lo decide la seduta del giorno.
        public var tipo: String
        public var colore: String
        public var perche: String
        public var fase: String
        public var bersaglio: Macro
        public var totale: Macro
        public var fasce: [Fascia]
        public var extra: [Extra]
        public var sedute: [SedutaPasti]
        /// Quante fasce aspettano ancora una scelta: il totale è parziale.
        public var incerte: Int
        public var id: String { data }
    }

    struct SettimanaPasti: Equatable, Sendable {
        public var lunedi: String
        public var giorni: [GiornoPasti]
        public var media: Macro
        public var bersaglio: Macro
        public var esiste: Bool
        /// Toccata a mano: rigenerarla fa perdere le scelte.
        public var tua: Bool
        public var confermata: Bool
    }

    struct Consiglio: Identifiable, Equatable, Sendable {
        public var ora: String
        public var tipo: String
        public var testo: String
        public var id: String { ora + testo }
    }

    struct PesoPasti: Equatable, Sendable {
        public struct Punto: Identifiable, Equatable, Sendable {
            public var data: String
            public var kg: Double
            public var id: String { data }
        }
        public struct Correzione: Equatable, Sendable {
            public var delta: Double
            public var perche: String
        }
        public var media: Double?
        public var pesate = 0
        public var scarto: Double?
        public var previsto: Double?
        public var velocita: Double?
        public var proiezione: Double?
        public var obiettivo: Double = 0
        public var pesatoOggi = false
        public var punti: [Punto] = []
        public var correzione: Correzione?

        public init() {}
    }

    enum Scopo: String, CaseIterable, Identifiable, Sendable {
        case massa, mantenimento, deficit
        public var id: String { rawValue }
        public var nome: String {
            switch self {
            case .massa: "Massa"
            case .mantenimento: "Mantenimento"
            case .deficit: "Dimagrire"
            }
        }
    }

    struct ProfiloPasti: Equatable, Sendable {
        public struct Scelta: Identifiable, Equatable, Hashable, Sendable {
            public var id: String
            public var nome: String
        }
        public var peso = 0.0
        public var altezza = 0.0
        public var eta = 0.0
        public var obiettivo = ""
        public var attivita = ""
        public var surplus = 0.0
        public var proteineKg = 0.0
        public var grassiKg = 0.0
        /// I bersagli seguono il programma di corsa: fase e seduta del giorno.
        public var programma = true
        /// Massa, mantenimento o deficit: decide le calorie medie della settimana.
        public var scopo = Scopo.mantenimento
        public var kcalDeficit = 0.0
        public var kcalMantenimento = 0.0
        public var proteine = 0.0
        public var correzione = 0.0
        public var pesoObiettivo = 0.0
        public var fineDeficit = ""
        public var basale = 0.0
        public var mantenimento = 0.0
        public var bersaglio = Macro()
        public var fasce: [Scelta] = []
        public var obiettivi: [Scelta] = []
        public var livelli: [Scelta] = []
        /// Sette giorni da lunedì: per ogni fascia casa, fuori o salto.
        public var tipo: [[String: String]] = []
        public var fuori: [String: Macro] = [:]
        public var avvisi: [String] = []
        public var spesso: [Cibo] = []
    }

    struct PianoLetto: Equatable, Sendable {
        public struct Riga: Identifiable, Equatable, Sendable {
            public var fascia: String
            public var cosa: String
            public var id: String { fascia }
        }
        public struct Menu: Identifiable, Equatable, Sendable {
            public var data: String
            public var righe: [Riga]
            public var id: String { data }
        }
        public var giorni: [String] = []
        public var menu: [Menu] = []
        public var pasti = 0
        public var nuovi: [Cibo] = []
        public var problemi: [String] = []
        var grezzo: J = .null
    }

    /// Tutto quello che serve alla pagina di oggi, letto una volta per cambiamento.
    struct FotoPasti: Equatable, Sendable {
        public var oggi: GiornoPasti
        public var consigli: [Consiglio]
        public var peso: PesoPasti
        /// La settimana prossima non è ancora confermata, e la domenica è il momento di farlo.
        public var daPianificare: Bool
    }

    // MARK: Leggere

    @MainActor
    static func pasti() -> FotoPasti? {
        guard pronto else { return nil }
        let iso = Tempo.oggi(), o = pas("coach.oggi", .str(iso))
        let c = Calendar.current.dateComponents([.weekday, .hour], from: Date())
        let prossima = pas("dati.pianoSettimana", .str(Tempo.piuGiorni(lunedi(iso), 7)))
        return FotoPasti(
            oggi: giorno(iso, o.bersagli, o.sedute),
            consigli: o.consigli.list.map { Consiglio(ora: $0.ora.t, tipo: $0.tipo.t, testo: $0.testo.t) },
            peso: peso(iso, o.proposta),
            daPianificare: c.weekday == 1 && (c.hour ?? 0) >= 15 && !prossima.confermato.vero)
    }

    @MainActor
    static func pasti(giorno iso: String) -> GiornoPasti? {
        guard pronto else { return nil }
        let o = pas("coach.oggi", .str(iso))
        return giorno(iso, o.bersagli, o.sedute)
    }

    /// Zero è questa settimana, uno la prossima.
    @MainActor
    static func settimanaPasti(_ spostamento: Int) -> SettimanaPasti? {
        guard pronto else { return nil }
        let lun = Tempo.piuGiorni(lunedi(Tempo.oggi()), spostamento * 7)
        let piano = pas("dati.pianoSettimana", .str(lun))
        let giorni = pas("coach.settimana", .str(lun)).list.map { giorno($0.iso.t, $0, $0.sedute) }
        let n = Double(max(1, giorni.count))
        func media(_ m: (GiornoPasti) -> Macro) -> Macro {
            let t = giorni.reduce(Macro()) { $0 + m($1) }
            return Macro(kcal: t.kcal / n, p: t.p / n, c: t.c / n, g: t.g / n)
        }
        return SettimanaPasti(lunedi: lun, giorni: giorni, media: media(\.totale), bersaglio: media(\.bersaglio), esiste: !piano.isNull, tua: piano.bloccato.vero, confermata: piano.confermato.vero)
    }

    @MainActor
    static func lunedi(_ iso: String) -> String { pas("dati.lunediDi", .str(iso)).str ?? Tempo.lunediDi(iso) }

    private static func giorno(_ iso: String, _ coach: J, _ sedute: J) -> GiornoPasti {
        let g = pas("calcolo.giornata", .str(iso)), b = pas("calcolo.bersagli", ["iso": .str(iso)])
        let tipo = b.tipo.vero ? pas("coach.TIPI")[b.tipo.t] : .null
        // Life conosce solo deficit e mantenimento: in massa le sue parole sarebbero sbagliate.
        let massa = coach.fase.id.t == "mantenimento" && scopo == .massa
        let scostamenti = g.scostamenti.list
        let ore = Dictionary(pas("dati.FASCE").list.map { ($0.id.t, $0.ora.t) }, uniquingKeysWith: { a, _ in a })
        let fasce = g.fasce.list.map { f -> Fascia in
            let suoi = scostamenti.filter { $0.fascia == f.fascia }
            let cambi = suoi.filter { $0.tipo.t == "cambio" }, saltata = suoi.contains { $0.tipo.t == "salto" }
            let regime = f.regime.t
            let stato: Fascia.Stato = !cambi.isEmpty ? .cambiato : saltata ? .saltato : regime == "salto" ? .nonPrevisto : regime == "fuori" ? .fuori : f.nome.vero ? .piano : .daScegliere
            let cosa: String = switch stato {
            case .cambiato: cambi.map(\.nome.t).joined(separator: ", ")
            case .saltato: "Saltato"
            case .nonPrevisto: "Non la fai"
            case .fuori: "Fuori casa"
            case .daScegliere: "Da scegliere"
            case .piano: f.voci.list.isEmpty ? f.nome.t : f.voci.list.map(\.nome.t).joined(separator: ", ")
            }
            return Fascia(id: f.fascia.t, nome: pas("dati.nomeFascia", f.fascia).t, ora: ore[f.fascia.t] ?? "", stato: stato, cosa: cosa,
                          macro: cambi.isEmpty ? Macro(f.contato) : cambi.reduce(Macro()) { $0 + Macro($1) }, aCasa: regime == "casa")
        }
        return GiornoPasti(
            data: iso, tipo: tipo.corto.t, colore: tipo.colore.str ?? "#8E8E93", perche: massa && b.tipo.t == "riposo" ? "Oggi non ti alleni: un po' meno carboidrati, le proteine restano uguali." : tipo.perche.t,
            fase: massa ? Scopo.massa.nome : coach.fase.nome.t,
            bersaglio: Macro(b), totale: Macro(g.totale), fasce: fasce,
            extra: scostamenti.filter { $0.tipo.t == "aggiunta" }.map { Extra(id: $0.id.t, nome: $0.nome.t, ora: $0.ora.t, macro: Macro($0)) },
            sedute: sedute.list.map { SedutaPasti(titolo: $0.titolo.t, ora: $0.ora.t, colore: $0.colore.str ?? "#8E8E93") },
            incerte: g.incerte.list.count)
    }

    private static func peso(_ iso: String, _ proposta: J) -> PesoPasti {
        let a = pas("coach.andamento", .str(iso))
        var p = PesoPasti()
        p.media = a.ultima.media.num
        p.pesate = a.ultima.pesate.int ?? 0
        p.scarto = a.scarto.num
        p.previsto = a.previsto.num
        p.velocita = a.velocita.num
        p.proiezione = a.proiezione.num
        p.obiettivo = a.obiettivo.d
        let tutte = pas("coach.pesi").list
        p.pesatoOggi = tutte.last?.data.t == iso
        p.punti = tutte.suffix(40).map { PesoPasti.Punto(data: $0.data.t, kg: $0.kg.d) }
        if scopo == .deficit {
            if !proposta.isNull { p.correzione = .init(delta: proposta.delta.d, perche: proposta.perche.t) }
        } else {
            // La traiettoria di Life arriva a un peso da raggiungere: qui non ce n'è uno.
            (p.scarto, p.previsto, p.proiezione, p.obiettivo) = (nil, nil, nil, 0)
            if scopo == .massa { p.correzione = correzioneMassa(iso, a.delta.list.suffix(2).map(\.kgSett.d)) }
            else if !proposta.isNull { p.correzione = .init(delta: proposta.delta.d, perche: proposta.perche.t) }
        }
        return p
    }

    /// In massa il peso deve salire piano: fermo per due settimane non basta, oltre quattro etti è soprattutto grasso.
    private static func correzioneMassa(_ iso: String, _ kg: [Double]) -> PesoPasti.Correzione? {
        let ultima = pas("dati.profilo").coach.correzioni.list.last?.data.str
        if let ultima, Tempo.piuGiorni(ultima, 14) > iso { return nil }
        guard kg.count == 2, pas("coach.fase", .str(iso)).id == "mantenimento" else { return nil }
        if kg.allSatisfy({ $0 < 0.1 }) { return .init(delta: 150, perche: "Il peso non sale da due settimane: per costruire muscolo serve qualcosa in più.") }
        if kg.allSatisfy({ $0 > 0.4 }) { return .init(delta: -150, perche: "Sali di più di quattro etti a settimana da due settimane: sarebbe soprattutto grasso.") }
        return nil
    }

    /// Se non l'ha mai scelto lo dice la data in cui finisce il deficit.
    private static var scopo: Scopo {
        let c = pas("dati.profilo").coach
        if let s = Scopo(rawValue: c.obiettivo.t) { return s }
        return Tempo.oggi() <= (c.fineDeficit.str ?? pas("coach.COACH_DEFAULT").fineDeficit.t) ? .deficit : .mantenimento
    }

    /// I cibi per una fascia, divisi come si compone un piatto. `tutti` aggiunge anche quelli delle altre.
    @MainActor
    static func cibi(fascia: String, tutti: Bool) -> [GruppoCibi] {
        guard pronto else { return [] }
        let c = pas("dati.componentiPerFascia", .str(fascia))
        let elenco = tutti ? c.dentro.list + c.fuori.list : c.dentro.list
        return pas("dati.GRUPPI_COMPONENTI").list.compactMap { g in
            let suoi = elenco.filter { $0.gruppo == g.id }.map { Cibo($0) }
            return suoi.isEmpty ? nil : GruppoCibi(id: g.id.t, nome: g.nome.t, cibi: suoi)
        }
    }

    @MainActor
    static func cibo(_ id: String) -> Cibo? {
        guard pronto else { return nil }
        let c = pas("dati.pasto", .str(id))
        return c.isNull ? nil : Cibo(c)
    }

    /// Quelli salvati per una fascia, anche spenti.
    @MainActor
    static func archivioCibi(_ fascia: String) -> [Cibo] {
        guard pronto else { return [] }
        return pas("dati.pastiVivi").list.filter { $0.fasce.list.contains(.str(fascia)) }.map { Cibo($0) }
    }

    /// Quello che mangi di solito in quella fascia, prima le abitudini.
    @MainActor
    static func proposte(fascia: String) -> [Cibo] {
        guard pronto else { return [] }
        return pas("importa.propostePerFascia", .str(fascia), ["tendenze": pas("calcolo.tendenze"), "pasti": pas("dati.pastiVivi")]).list.prefix(24).map { v in
            var c = Cibo(id: v.pastoId.t, nome: v.nome.t, macro: Macro(v))
            c.volte = v.volte.int ?? 0
            return c
        }
    }

    /// Le voci del menu di una fascia.
    @MainActor
    static func menu(_ iso: String, _ fascia: String) -> [String] {
        guard pronto else { return [] }
        return pas("dati.vociPiano", pas("dati.pianoSettimana", .str(lunedi(iso))), .str(iso), .str(fascia)).list.compactMap(\.str)
    }

    /// Che cosa sa leggere da una riga scritta: "panino 300 kcal 18p". Senza calorie non torna niente.
    @MainActor
    static func leggi(_ riga: String) -> Cibo? {
        guard pronto else { return nil }
        let l = pas("importa.scostamentoDaTesto", .str(riga))
        return l.completo.vero ? Cibo(nome: l.nome.t, macro: Macro(l)) : nil
    }

    @MainActor
    static var profiloPasti: ProfiloPasti {
        var x = ProfiloPasti()
        guard pronto else { return x }
        let p = pas("dati.profilo")
        // "coach.impostazioni" comincia come una scrittura e Life rifarebbe tutto a ogni lettura: qui si sommano i pezzi.
        let c = J.obj(pas("coach.COACH_DEFAULT").dict.merging(p.coach.dict) { _, mio in mio })
        x.peso = pas("dati.pesoAttuale").d
        x.altezza = p.altezzaCm.d
        x.eta = pas("calcolo.eta", p).d
        (x.obiettivo, x.attivita) = (p.obiettivo.t, p.attivita.t)
        (x.surplus, x.proteineKg, x.grassiKg) = (p.surplusKcal.d, p.proteineGkg.d, p.grassiGkg.d)
        x.programma = c.attivo != false
        x.scopo = scopo
        (x.kcalDeficit, x.kcalMantenimento, x.proteine, x.correzione) = (c.kcalDeficit.d, c.kcalMantenimento.d, c.proteine.d, c.correzione.d)
        (x.pesoObiettivo, x.fineDeficit) = (c.pesoObiettivo.d, c.fineDeficit.t)
        x.basale = pas("calcolo.metabolismoBasale").d
        x.mantenimento = pas("calcolo.mantenimento").d
        x.bersaglio = Macro(pas("calcolo.bersagli"))
        x.fasce = pas("dati.FASCE").list.map { .init(id: $0.id.t, nome: $0.nome.t) }
        let voci = { (j: J) in j.dict.sorted { $0.key < $1.key }.map { ProfiloPasti.Scelta(id: $0.key, nome: $0.value.nome.t) } }
        x.obiettivi = voci(pas("dati.OBIETTIVI"))
        x.livelli = pas("dati.ATTIVITA").dict.sorted { $0.value.fattore.d < $1.value.fattore.d }.map { ProfiloPasti.Scelta(id: $0.key, nome: $0.value.nome.t) }
        x.tipo = p.settimanaTipo.list.map { g in g.dict.mapValues(\.t) }
        x.fuori = p.stimeFuori.dict.mapValues { Macro($0) }
        x.avvisi = pas("calcolo.copertura").avvisi.list.map(\.testo.t)
        x.spesso = pas("calcolo.daPromuovere").list.map { t in
            var c = Cibo(id: t.fascia.t, nome: t.nome.t, macro: Macro(t.macro))
            c.volte = t.volte.int ?? 0
            return c
        }
        return x
    }

    // MARK: Segnare

    /// In più, o al posto di quello che c'era nel menu di quella fascia.
    @MainActor
    static func segna(_ cibi: [Cibo], giorno iso: String, fascia: String, alPosto: Bool, ora: String) {
        guard pronto else { return }
        if alPosto { togli(iso, fascia, tipi: ["salto", "cambio"]) }
        for c in cibi {
            var v = c.macro.json
            v["tipo"] = alPosto ? "cambio" : "aggiunta"
            v["data"] = .str(iso)
            v["ora"] = .str(ora)
            v["fascia"] = .str(fascia)
            v["nome"] = .str(c.nome)
            v["pastoId"] = c.id.isEmpty ? .null : .str(c.id)
            pas("dati.registraScostamento", v)
        }
    }

    @MainActor
    static func salta(_ iso: String, _ fascia: String) {
        guard pronto else { return }
        togli(iso, fascia, tipi: ["cambio"])
        pas("dati.registraScostamento", ["tipo": "salto", "data": .str(iso), "fascia": .str(fascia)])
    }

    /// Torna al menu: toglie salti e cambi di quella fascia.
    @MainActor
    static func ripristina(_ iso: String, _ fascia: String) { if pronto { togli(iso, fascia, tipi: ["salto", "cambio"]) } }

    @MainActor
    static func eliminaExtra(_ id: String) { if pronto { pas("dati.eliminaScostamento", .str(id)) } }

    private static func togli(_ iso: String, _ fascia: String, tipi: Set<String>) {
        for s in pas("dati.scostamentiDi", .str(iso)).list where s.fascia.t == fascia && tipi.contains(s.tipo.t) { pas("dati.eliminaScostamento", s.id) }
    }

    // MARK: Il menu

    @MainActor
    static func scegli(_ iso: String, _ fascia: String, _ cibi: [String]) {
        guard pronto, menu(iso, fascia) != cibi else { return }
        pas("dati.scegliVoci", .str(lunedi(iso)), .str(iso), .str(fascia), .arr(cibi.map { .str($0) }))
    }

    /// Riempie la settimana da sola. Torna il motivo, se non ci riesce.
    /// Life riscrive tutti e sette i giorni, ma il menu passato conta come mangiato: quello, e i giorni non chiesti, si rimettono com'erano.
    @MainActor
    static func genera(_ lunedi: String, solo giorni: [String]? = nil) -> String? {
        guard pronto else { return "Life non è pronta." }
        let oggi = Tempo.oggi(), c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let ora = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        let fasce = pas("dati.FASCE").list.map { ($0.id.t, $0.ora.t) }
        var prima: [(giorno: String, fascia: String, voci: [String])] = []
        for d in (0..<7).map({ Tempo.piuGiorni(lunedi, $0) }) where d <= oggi || giorni?.contains(d) == false {
            for (id, quando) in fasce {
                let voci = menu(d, id)
                // Di oggi restano i pasti già passati, se c'erano.
                if d != oggi || giorni?.contains(d) == false || quando <= ora && !voci.isEmpty { prima.append((d, id, voci)) }
            }
        }
        let e = pas("piano.assicuraPiano", .str(lunedi), ["forza": true])
        if e.creato.vero { for p in prima { scegli(p.giorno, p.fascia, p.voci) } }
        return e.creato.vero ? nil : e.motivo.str ?? "Servono più cibi salvati."
    }

    @MainActor
    static func conferma(_ lunedi: String) { if pronto { pas("dati.confermaPiano", .str(lunedi)) } }

    // MARK: Cibi, profilo e peso

    @MainActor
    static func salva(_ cibi: [Cibo], fascia: String) {
        guard pronto else { return }
        pas("dati.salvaPasti", .arr(cibi.map { c in
            var v = c.macro.json
            v["nome"] = .str(c.nome)
            v["porzione"] = .str(c.porzione)
            v["fasce"] = fascia.isEmpty ? [] : [.str(fascia)]
            v["tipo"] = "componente"
            v["fonte"] = "appreso"
            return v
        }))
    }

    @MainActor
    static func alterna(_ cibo: String) { if pronto { pas("dati.alternaAttivo", .str(cibo)) } }

    @MainActor
    static func elimina(_ cibo: String) { if pronto { pas("dati.eliminaPasto", .str(cibo)) } }

    enum VoceProfilo: String, Sendable { case altezzaCm, eta, obiettivo, attivita, surplusKcal, proteineGkg, grassiGkg, attivo, kcalDeficit, kcalMantenimento, proteine, pesoObiettivo, fineDeficit, kcalMedia }

    @MainActor
    static func scrivi(_ voce: VoceProfilo, numero: Double) { scrivi(voce, .num(numero)) }
    @MainActor
    static func scrivi(_ voce: VoceProfilo, testo: String) { scrivi(voce, .str(testo)) }
    @MainActor
    static func scrivi(_ voce: VoceProfilo, si: Bool) { scrivi(voce, .bool(si)) }

    private static func scrivi(_ voce: VoceProfilo, _ v: J) {
        guard pronto else { return }
        switch voce {
        case .eta: pas("dati.scriviProfilo", ["etaDichiarata": v, "etaDichiarataIl": .str(Tempo.oggi()), "nascita": ""])
        case .attivo, .kcalDeficit, .kcalMantenimento, .proteine, .pesoObiettivo, .fineDeficit: pas("coach.scriviCoach", .obj([voce.rawValue: v]))
        // Fuori dal deficit le calorie sono una sola: si scrivono in tutti e due i posti, perché altrove se ne legge uno.
        case .kcalMedia: pas("coach.scriviCoach", ["kcalDeficit": v, "kcalMantenimento": v])
        default: pas("dati.scriviProfilo", .obj([voce.rawValue: v]))
        }
    }

    /// Cambia obiettivo e riparte da calorie sensate per lui. Poi si ritoccano a mano.
    @MainActor
    static func scegli(_ s: Scopo) {
        guard pronto else { return }
        let oggi = Tempo.oggi(), ieri = Tempo.piuGiorni(oggi, -1), pari = (pas("calcolo.mantenimento").d / 50).rounded() * 50
        guard pari > 0 else { return }
        var v: J = ["obiettivo": .str(s.rawValue), "inizio": .str(oggi), "correzione": .num(0), "correzioni": .arr([])]
        switch s {
        case .massa, .mantenimento:
            let kcal = J.num(s == .massa ? pari + 350 : pari)
            v["kcalDeficit"] = kcal
            v["kcalMantenimento"] = kcal
            v["fineDeficit"] = .str(ieri)
            v["pesoObiettivo"] = .null
        case .deficit:
            v["kcalDeficit"] = .num(pari - 300)
            v["kcalMantenimento"] = .num(pari)
            v["fineDeficit"] = .str(Tempo.piuGiorni(oggi, 56))
            v["pesoObiettivo"] = .num((pas("dati.pesoAttuale").d - 2).rounded())
        }
        pas("coach.scriviCoach", v)
    }

    /// Casa, fuori, saltato, e da capo.
    @MainActor
    static func gira(giorno i: Int, fascia: String) {
        guard pronto else { return }
        var l = pas("dati.profilo").settimanaTipo.list
        guard l.indices.contains(i) else { return }
        let ordine = ["casa", "fuori", "salto"]
        let n = ordine.firstIndex(of: l[i][fascia].t) ?? 2
        l[i][fascia] = .str(ordine[(n + 1) % 3])
        pas("dati.scriviProfilo", ["settimanaTipo": .arr(l)])
    }

    @MainActor
    static func stimaFuori(_ fascia: String, _ m: Macro) {
        guard pronto else { return }
        var tutte = pas("dati.profilo").stimeFuori
        if tutte.isNull { tutte = [:] }
        tutte[fascia] = m.json
        pas("dati.scriviProfilo", ["stimeFuori": tutte])
    }

    /// Falso se il numero non è un peso.
    @MainActor
    static func pesata(_ kg: Double) -> Bool { pronto && !pas("coach.segnaPeso", .num(kg), .str(Tempo.oggi())).isNull }

    @MainActor
    static func applica(_ c: PesoPasti.Correzione) { if pronto { pas("coach.applicaCorrezione", .num(c.delta), .str(c.perche)) } }

    // MARK: Un piano scritto altrove

    @MainActor
    static var richiestaPiano: String { pronto ? pas("importa.PROMPT_CHAT").t : "" }

    @MainActor
    static func leggiPiano(_ testo: String) -> PianoLetto {
        var x = PianoLetto()
        guard pronto, !testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return x }
        let l = pas("importa.pianoDaJSON", .str(testo), ["noti": pas("dati.pastiVivi")])
        x.giorni = l.giorni.list.map(\.data.t)
        x.menu = l.giorni.list.map { g in
            PianoLetto.Menu(data: g.data.t, righe: g.pasti.list.map { PianoLetto.Riga(fascia: pas("dati.nomeFascia", $0.fascia).t, cosa: $0.componenti.list.map(\.nome.t).joined(separator: ", ")) })
        }
        x.pasti = l.giorni.list.reduce(0) { $0 + $1.pasti.list.count }
        x.nuovi = l.nuovi.list.map { Cibo($0) }
        x.problemi = l.problemi.list.compactMap(\.str)
        x.grezzo = l
        return x
    }

    /// Lo scrive nel menu e dice da che giorno a che giorno.
    @MainActor
    static func importa(_ p: PianoLetto) -> [String] {
        guard pronto, !p.giorni.isEmpty else { return [] }
        return pas("importa.applicaPiano", p.grezzo).date.list.compactMap(\.str)
    }
}
