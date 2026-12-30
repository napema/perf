import Foundation
import Observation

/// Manda a Life quello che Perf ha calcolato. Claude lo legge dalla chat con
/// il connettore di Life, strumento `moduli`: niente API, niente chiavi.
@MainActor
@Observable
final class Invio {
    static let s = Invio()

    enum Stato: Equatable { case mai, manda, fatto(Date), errore(String) }
    private(set) var stato: Stato = .mai
    @ObservationIgnored private var ultimo: Date?
    @ObservationIgnored private var ultimaImpronta = 0
    @ObservationIgnored private var dopo: Task<Void, Never>?

    var attivo: Bool {
        get { UserDefaults.standard.object(forKey: "perf.invio") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "perf.invio") }
    }

    func manda(subito: Bool = false) async {
        guard attivo, let utente = Rete.s.sessione?.userId, let oggi = Motore.s.oggi else { return }
        if !subito, let ultimo, case let passati = Date().timeIntervalSince(ultimo), passati < 120 {
            // Quello che è cambiato adesso parte appena si può: Claude deve vederlo.
            if dopo == nil {
                dopo = Task {
                    try? await Task.sleep(for: .seconds(121 - passati))
                    dopo = nil
                    await manda()
                }
            }
            return
        }
        let storico = Motore.s.storico
        let dati = Self.riepilogo(oggi, storico, effetti: Diario.s.effetti(storico), diario: Diario.s.dati, eta: Motore.s.eta, esami: ArchivioEsami.valori)
        let copiaDiario = J.parse((try? JSONEncoder().encode(Diario.s.dati)) ?? Data())
        let impronta = dati.hashValue ^ copiaDiario.hashValue
        if impronta == ultimaImpronta { return }
        stato = .manda
        let quando = Date().formatted(.iso8601)
        func riga(_ modulo: String, _ d: J) -> J {
            .obj(["user_id": .str(utente), "modulo": .str(modulo), "dati": d, "aggiornato": .str(quando)])
        }
        do {
            try await Rete.s.upsert("riepiloghi", [
                riga("perf", dati),
                riga("perf_diario", .obj(["nota": "Copia di sicurezza del diario di Perf: per leggerlo usa il modulo perf.", "copia": copiaDiario])),
            ], conflitto: "user_id,modulo")
            ultimo = Date()
            ultimaImpronta = impronta
            stato = .fatto(Date())
        } catch {
            stato = .errore(error.localizedDescription)
        }
    }

    // MARK: Che cosa legge Claude

    static func riepilogo(_ g: Giornata, _ s: Storico, effetti: [Effetto], diario: Diario.Dati, eta: EtaBiologica.Esito?, esami: [Esame: Double]) -> J {
        var o: [String: J] = [
            "modulo": "Perf",
            "nota": .str("Salute e prestazione, calcolate dall'app Perf dai dati di Apple Salute, dove li scrive l'app dell'orologio (è in orologio.app); la palestra viene da Life. Se orologio.fermo è vero, quell'app non sincronizza e i giorni recenti sono incompleti: dillo, e di' di aprirla. Punteggi da 0 a 100: recupero 0-33 basso, 34-66 medio, 67-100 alto; sforzo quanto è stata pesante la giornata; energia quanta ne resta adesso; stress più basso è meglio. Un dato assente non è zero: non è stato misurato. Garmin Connect non passa ad Apple Salute HRV, respiro, ossigeno e VO2 max; Google Health non passa la HRV. Se mancano è per questo. \(Google.s.collegato ? "La HRV arriva dal Fitbit, letta da Google: conta solo quella, e nei primi giorni non c'è ancora una fascia abituale." : "La HRV c'è solo nei giorni in cui è stata scritta a mano.") In effetti_sul_giorno_dopo usa come effetto vero solo le voci con chiaro vero (e solo la misura con recupero_chiaro, sonno_chiaro, hrv_chiaro o riposo_chiaro vero): gli altri scarti possono essere un caso e non vanno presentati come fatti."),
            "oggi": giorno(g),
            "ultimi_giorni": .arr(giorni(s, 60)),
            "allenamenti": .arr(s.allenamenti.prefix(40).map(allenamento)),
        ]
        if let attesi = s.attesi, !attesi.isEmpty {
            o["in_attesa_del_garmin"] = .obj(["nota": "Fatti davvero, ma visti solo dal Fitbit: Garmin Connect non li ha ancora scritti in Salute. Non contano in sforzo e carico, che sono incompleti. Non dire che li ha saltati: digli di aprire Garmin Connect.",
                                              "quali": .arr(attesi.map(allenamento))])
        }
        let c = Carico.quadro(s.carico)
        o["carico"] = .obj(["stato": .str(c.stato.rawValue), "significato": .str(c.stato.spiegazione), "forma_42_giorni": tondo(c.formaOggi, 1),
                            "fatica_7_giorni": tondo(c.faticaOggi, 1), "rapporto": tondo(c.rapporto, 2)])
        o["carico"]?["giorni_per_stato_ultimi_30"] = .obj(Dictionary(grouping: c.stati.suffix(30), by: \.rawValue).mapValues { .n($0.count) })
        if let r = c.ottimale { o["carico"]?["fatica_ottimale"] = .obj(["da": tondo(r.lowerBound, 1), "a": tondo(r.upperBound, 1)]) }
        if let w = Motore.s.orologio {
            o["orologio"] = .obj(["app": .str(w.app), "ultimo_dato": .str("\(Formati.iso(w.ultimo)) \(Formati.ora(w.ultimo))"), "fermo": .bool(w.fermo)])
        }
        let zone = ZoneFC.tue
        o["zone_battito"] = .obj(Dictionary(uniqueKeysWithValues: (1...5).map { ("zona_\($0)", J.str(zone.testo($0) + " bpm")) }))
        if !Moduli.s.muscoli.isEmpty {
            o["muscoli_pronti_pct"] = .obj(Dictionary(Moduli.s.muscoli.map { ($0.nome, J.n($0.pronto)) }, uniquingKeysWith: { a, _ in a }))
        }
        if s.vo2Stimato == true, let v = s.ultimo(.vo2)?.valore {
            o["vo2max"] = .obj(["valore": tondo(v, 1), "come": "Stimato da Perf dal passo e dal battito delle corse degli ultimi 60 giorni, non misurato dall'orologio."])
        }
        if let e = eta {
            o["eta_biologica"] = .obj([
                "nota": "Come WHOOP Age: media di sei mesi, aggiornata la domenica. Il ritmo confronta gli ultimi 30 giorni con i sei mesi: 1 è il tempo che passa, sotto 1 rallenta, sotto 0 torna indietro. Anni con il segno: sotto zero è più giovane.",
                "stima": .str(e.testo), "scarto_anni": tondo(e.scarto, 1), "ritmo": tondo(e.ritmo, 1), "aggiornata": .str(Formati.iso(e.aggiornata)),
                "provvisoria": .bool(e.provvisoria), "notti_su_31": .n(e.notti),
                "che_cosa_pesa": .arr(e.pezzi.map { p in
                    .obj(["nome": .str(p.voce.nome), "anni": tondo(p.anni, 1), "anni_ultimi_30_giorni": tondo(p.recente, 1), "valore": .str(p.valore), "obiettivo": .str(p.voce.obiettivo)])
                }),
            ])
        }
        if let x = EtaBiologica.daiEsami(esami, s) { o["eta_dagli_esami_del_sangue"] = tondo(x, 1) }
        let nomi = Dictionary(diario.voci.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ultimi = diario.giorni.keys.sorted().suffix(30)
        o["diario"] = .arr(ultimi.reversed().map { d in
            var r: [String: J] = ["data": .str(d)]
            for (k, v) in diario.giorni[d] ?? [:] {
                guard let voce = nomi[k] else { continue }
                r[voce.nome] = voce.tipo == .siNo ? .bool(v > 0) : .str("\(Formati.numero(v)) \(voce.tipo == .scala ? "su 5" : voce.unita)")
            }
            return .obj(r)
        })
        o["effetti_sul_giorno_dopo"] = .arr(effetti.filter(\.pronto).map { e in
            var r: [String: J] = ["id": .str(e.id), "cosa": .str(e.nome), "chiaro": .bool(e.chiaro), "giorni_si": .n(e.si), "giorni_no": .n(e.no)]
            if e.chiaro { r["in_breve"] = .str(e.sintesi) }
            let misure: [(String, String, Effetto.Scarto?)] = [("recupero", "punti", e.recupero), ("sonno", "punti", e.sonno), ("hrv", "ms", e.hrv), ("riposo", "bpm", e.riposo),
                                                               ("ore_dormite", "ore", e.ore), ("profondo", "minuti", e.profondo)]
            for (nome, unita, x) in misure {
                guard let x else { continue }
                r["\(nome)_\(unita)"] = tondo(x.valore, 1)
                r["\(nome)_margine"] = tondo(x.margine, 1)
                r["\(nome)_con"] = tondo(x.mediaSi, 1)
                r["\(nome)_senza"] = tondo(x.mediaNo, 1)
                r["\(nome)_chiaro"] = .bool(x.chiaro)
            }
            return .obj(r)
        })
        let sere = UsoTelefono.s.ultime(14)
        if !sere.isEmpty {
            let finestra = UsoTelefono.s.finestraMinuti
            o["telefono_prima_di_dormire"] = .obj([
                "nota": .str("Letto in automatico: quanti minuti prima di prendere sonno è stato usato il telefono (0 se anche dopo). Rispettata vuol dire niente telefono negli ultimi \(finestra) minuti; assente vuol dire che non si sa, non che è andata bene."),
                "ultime_sere": .arr(sere.reversed().map { x in
                    let (g, s) = (x.giorno, x.sera)
                    var r: [String: J] = ["sera": .str(g), "a_letto": .str(Formati.ora(s.letto)), "usi_ultima_ora": .n(s.ultimaOra)]
                    if let m = s.minuti { r["minuti_prima"] = .n(m) }
                    if let x = UsoTelefono.s.rispettata(g, manuale: diario.giorni[g]?[UsoTelefono.chiaveAuto]) { r["rispettata"] = .bool(x) }
                    return .obj(r)
                }),
            ])
        }
        return .obj(o)
    }

    static func tondo(_ v: Double?, _ decimali: Int = 0) -> J {
        guard let v, v.isFinite else { return .null }
        let p = pow(10.0, Double(decimali))
        return .num((v * p).rounded() / p)
    }

    private static func intero(_ v: Int?) -> J { v.map { .n($0) } ?? .null }

    static func allenamento(_ a: Allenamento) -> J {
        .obj(["data": .str(Formati.iso(a.inizio)), "ora": .str(Formati.ora(a.inizio)), "tipo": .str(a.nome), "minuti": tondo(a.minuti),
              "km": tondo(a.km, 2), "passo": .opz(a.passo), "fc_media": tondo(a.fc), "fc_max": tondo(a.fcMax), "kcal": tondo(a.kcal),
              "carico": tondo(a.carico), "fonte": .str(a.fonte), "sensazioni": Diario.s.nota(a.id).isEmpty ? .null : .str(Diario.s.nota(a.id))])
    }

    static func giorno(_ g: Giornata) -> J {
        var o: [String: J] = [
            "data": .str(Formati.iso(g.giorno)), "calcolato_alle": .str(Formati.ora(g.calcolata)),
            "recupero": intero(g.recupero), "sonno": intero(g.sonno), "sforzo": intero(g.sforzo), "energia": intero(g.energia), "stress": intero(g.stress),
            "giudizio": .str(g.titolo), "perche": .str(g.motivo), "sforzo_consiglio": .str(g.consiglioSforzo),
            "stress_da_sveglio": intero(g.stressVeglia), "stress_nel_sonno": intero(g.stressSonno), "obiettivo_stimato_dal_carico": .bool(g.obiettivoStimato),
            "obiettivo_sforzo": g.obiettivoDa == nil ? .null : .obj(["da": intero(g.obiettivoDa), "a": intero(g.obiettivoA)]),
            "in_taratura": .bool(g.inTaratura), "notti_registrate": .n(g.notti),
            "zone_battito_minuti": .arr(g.zone.map { tondo($0 / 60) }),
            "allenamenti": .arr(g.allenamenti.map(allenamento)),
        ]
        for (m, v) in g.valori { if let x = Metrica(rawValue: m), x != .vo2 || Motore.s.storico.vo2Stimato != true { o[chiave(x)] = tondo(v, x.decimali) } }
        o["parametri"] = .arr(g.parametri.filter { $0.valore != nil }.map { p in
            .obj(["nome": .str(p.metrica.nome), "valore": tondo(p.valore, p.metrica.decimali), "unita": .str(p.metrica.unita),
                  "di_solito_da": tondo(p.basso, p.metrica.decimali), "di_solito_a": tondo(p.alto, p.metrica.decimali)])
        })
        o["recupero_da_cosa_viene"] = .arr(g.termini.map { .obj(["cosa": .str($0.nome), "punti": tondo($0.punti, 1), "dettaglio": .str($0.dettaglio)]) })
        if let n = g.notte {
            o["notte"] = .obj([
                "a_letto": .str(Formati.ora(n.inizio)), "sveglia": .str(Formati.ora(n.fine)), "ore_dormite": tondo(n.dormite, 2), "ore_necessarie": tondo(n.bisogno, 2),
                "ore_rem": tondo(n.ore(.rem), 2), "ore_profondo": tondo(n.ore(.profondo), 2), "ore_leggero": tondo(n.ore(.leggero), 2),
                "risvegli": .n(n.risvegli), "efficienza_pct": tondo(n.efficienza), "debito_ore": tondo(n.debito, 1),
                "battito_medio": tondo(n.battitoMedio), "battito_minimo": tondo(n.battitoMinimo), "calo_battito_pct": tondo(n.calo),
            ])
        }
        if let r = g.ritmo {
            o["stasera"] = .obj(["a_letto_entro": .str(Formati.ora(g.aLettoEntro)), "sonno_che_serve_ore": tondo(g.bisognoStanotte, 2),
                                 "ultimo_caffe_entro": .str(Formati.ora(r.ultimoCaffe)), "sveglia_abituale": .str(Formati.ora(r.sveglia))])
        }
        return .obj(o)
    }

    static func chiave(_ m: Metrica) -> String {
        switch m {
        case .hrv: "hrv_ms"
        case .riposo: "battito_riposo"
        case .battito: "battito_medio_giorno"
        case .energia: "calorie_attive"
        case .esercizio: "minuti_esercizio"
        case .distanza: "km"
        case .respiro: "respiri_minuto"
        case .ossigeno: "ossigeno_pct"
        case .temperatura: "temperatura_corporea"
        case .polso: "temperatura_polso"
        case .vo2: "vo2max"
        case .peso: "peso_kg"
        case .grasso: "massa_grassa_pct"
        case .acqua: "acqua_ml"
        case .caffeina: "caffeina_mg"
        case .passi, .sistolica, .diastolica: m.rawValue
        }
    }

    /// Una riga al giorno, la più recente prima, senza le caselle vuote.
    static func giorni(_ s: Storico, _ quanti: Int) -> [J] {
        let n = s.giorni.count
        return (max(0, n - quanti)..<n).reversed().map { i in
            var r: [String: J] = ["data": .str(Formati.iso(s.giorni[i]))]
            for p in Punteggio.allCases { if s.serie(p).count == n, let v = s.serie(p)[i] { r[p.rawValue] = tondo(v) } }
            if s.dormite.count == n, let v = s.dormite[i] { r["ore_sonno"] = tondo(v, 1) }
            for m in [Metrica.hrv, .riposo, .passi, .energia, .respiro, .ossigeno, .peso, .vo2] {
                if m == .vo2, s.vo2Stimato == true { continue }
                if s.serie(m).count == n, let v = s.serie(m)[i] { r[chiave(m)] = tondo(v, m.decimali) }
            }
            return .obj(r)
        }
    }
}
