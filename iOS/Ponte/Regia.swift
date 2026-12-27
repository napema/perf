import SwiftUI

// Chi apre cosa: i player e i fogli di Life partono da qui, da qualunque pagina di Perf.

@MainActor
public final class Regia: ObservableObject {
    public static let s = Regia()

    public enum Foglio: String, Sendable { case importa, checkin, orologio, test, esercizi, strumenti, registro, impostazioni, misure }

    enum Piena: Identifiable {
        case corsa(SedutaAperta), palestra(PalestraAperta), mobilita(IdTesto)
        var id: String {
            switch self {
            case .corsa(let s): "corsa\(s.id)"
            case .palestra(let p): "palestra\(p.id)"
            case .mobilita(let m): "mobilita\(m.id)"
            }
        }
    }

    enum Carta: Identifiable {
        case seduta(String), crea(BuilderAperto), routine(RoutineAperta), feedback(String), file(FileFITCondiviso), foglio(Foglio)
        var id: String {
            switch self {
            case .seduta(let s): "seduta\(s)"
            case .crea(let b): "crea\(b.id)"
            case .routine(let r): "routine\(r.id)"
            case .feedback(let f): "feedback\(f)"
            case .file(let f): "file\(f.id)"
            case .foglio(let f): f.rawValue
            }
        }
    }

    @Published var piena: Piena? { didSet { if piena != nil { aperta = true } } }
    @Published var carta: Carta?
    /// Un allenamento o una mobilità a tutto schermo.
    public var inCorso: Bool { piena != nil }
    @Published public internal(set) var pronta = false
    private var avviata: String?
    private var dopo: String?
    /// Vero finché il player non è davvero sparito dallo schermo.
    private var aperta = false

    // MARK: Quello che chiede Perf

    /// Apre la scheda di una seduta: passi, esercizi, spostarla, segnarla.
    public func dettaglio(_ id: String) { if pronta { carta = .seduta(id) } }

    public enum Parte: Sendable { case tutta, corsa, palestra }

    public func inizia(_ id: String, minima: Bool = false, parte: Parte = .tutta) {
        guard pronta else { return }
        let s = tra("regole.seduta", .str(id))
        if !s.isNull { avvia(s, minima: minima, forza: parte == .corsa ? "corsa" : parte == .palestra ? "palestra" : nil) }
    }

    public func allenamentoLibero() { if pronta { piena = .palestra(PalestraAperta(s: nil, titolo: "Allenamento", minima: false)) } }

    public func riprendi() {
        guard pronta, let b = BozzaStore.carica() else { return }
        let s: J? = b.sedutaId.map { ["id": .str($0), "tipo": "palestra", "mobilita": ["tipo": .opz(b.mobilita)]] }
        avviata = b.sedutaId
        piena = .palestra(PalestraAperta(s: s, titolo: b.titolo, minima: b.minima, riprendi: true))
    }

    public func iniziaRoutine(_ id: String) {
        guard let r = routine(id) else { return }
        piena = .palestra(PalestraAperta(s: ["tipo": "palestra", "titolo": r.nome, "esercizi": r.esercizi], titolo: r.nome.t, minima: false))
    }

    /// Senza id ne crea una nuova.
    public func modificaRoutine(_ id: String?) { if pronta { carta = .routine(RoutineAperta(r: id.flatMap { routine($0) })) } }

    public func mobilita(_ tipo: String) { if pronta { piena = .mobilita(IdTesto(id: tipo)) } }

    public func nuovaCorsa(_ data: String? = nil) { if pronta { carta = .crea(BuilderAperto(s: nil, data: data ?? Tempo.oggi())) } }

    public func apri(_ f: Foglio) { if pronta { carta = .foglio(f) } }

    public func accetta(_ p: PonteLife.Proposta) {
        guard pronta else { return }
        if p.tipo == "scambia" { tra("regole.scambiaSedute", .str(p.a), .opz(p.b)) } else { tra("regole.inCyclette", .str(p.a)) }
        avviso("Fatto.")
    }

    public func esempio() {
        guard pronta else { return }
        tra("coach.creaSettimanaEsempio", .str(Tempo.oggi()))
        avviso("Settimana d'esempio creata")
    }

    /// Oggi ho corso o no, e se serve la versione corta.
    public func segnaMobilita(corso: Bool, ridotta: Bool) {
        guard pronta else { return }
        mob("scrivi", ["giornoCorrente"], ["data": mob("sessione.oggiISO"), "haCorso": .bool(corso), "forza": ridotta ? J.str("minima") : J.null])
    }

    public func copiaReport() {
        guard pronta else { return }
        UIPasteboard.general.string = tra("coach.esportaRiepilogoCoach").t
        avviso("Report copiato")
    }

    // MARK: Dentro

    private func routine(_ id: String) -> J? {
        guard pronta else { return nil }
        return tra("coach.routinesV2").list.enumerated().first { ($0.element.id.str ?? "\($0.offset)") == id }?.element
    }

    func avvia(_ s: J, minima: Bool, forza: String? = nil) {
        tocco()
        avviata = s.id.str
        if forza == "palestra" || (forza != "corsa" && s.tipo.t == "palestra") {
            piena = .palestra(PalestraAperta(s: s, titolo: s.titolo.t, minima: minima))
        } else {
            piena = .corsa(SedutaAperta(s: s, minima: minima))
        }
    }

    /// Un foglio si apre solo quando quello di prima si è chiuso.
    func poi(_ c: Carta) {
        carta = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.carta = c }
    }

    func esportaFIT(_ s: J) {
        let passi = s.passi.list.isEmpty ? tra("passi.leggiAllenamento", s.sottotitolo).passi : s.passi
        guard let url = GarminBridge.creaFileFIT(nome: s.titolo.t, passi: passi) else {
            avviso("Non riesco a creare il file .FIT", errore: true)
            return
        }
        poi(.file(FileFITCondiviso(url: url)))
    }

    /// Finito un player: prima la mobilità attaccata, se l'hai scelta, poi com'è andata.
    func chiusa() {
        aperta = false
        // La bozza della palestra sta fuori dai dati di Life: nessuno avvisa quando cambia.
        PonteLife.alCambio?()
        if let tipo = dopo {
            dopo = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.piena = .mobilita(IdTesto(id: tipo)) }
            return
        }
        guard let id = avviata else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            // Se intanto è partita la mobilità si chiede dopo.
            guard self.piena == nil, self.avviata == id else { return }
            self.avviata = nil
            if tra("regole.senzaFeedback", .str(id)).vero { self.carta = .feedback(id) }
        }
    }

    /// I player lo chiedono un attimo dopo aver iniziato a chiudersi.
    func seguita(_ tipo: String) {
        if aperta { dopo = tipo } else { piena = .mobilita(IdTesto(id: tipo)) }
    }
}

/// Va messo una volta sola, attorno a tutta l'app.
public struct StratoLife: ViewModifier {
    @ObservedObject private var r = Regia.s
    private let tinta = Color(hex: "#FF8B3D")

    public init() {}

    public func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if r.pronta { Color.clear.frame(height: 1).allowsHitTesting(false).modifier(StratoAvvisi()) }
            }
            .fullScreenCover(item: $r.piena, onDismiss: { r.chiusa() }) { p in
                Group {
                    switch p {
                    case .corsa(let s): PlayerCorsa(seduta: s.s, minima: s.minima) { tipo in r.seguita(tipo) }
                    case .palestra(let s): PlayerPalestra(seduta: s.s, titoloIniziale: s.titolo, minima: s.minima, riprendi: s.riprendi) { tipo in r.seguita(tipo) }
                    case .mobilita(let m): PlayerMobilita(tipo: m.id)
                    }
                }
                .tint(tinta)
            }
            .sheet(item: $r.carta) { c in foglio(c).tint(tinta) }
    }

    @ViewBuilder private func foglio(_ c: Regia.Carta) -> some View {
        switch c {
        case .seduta(let id):
            SchedaSedutaCoach(id: id, avvia: { s, m in r.avvia(s, minima: m) }, avviaPalestra: { s, m in r.avvia(s, minima: m, forza: "palestra") },
                              modifica: { s in r.poi(.crea(BuilderAperto(s: s, data: s.data.t))) }, esportaFIT: { s in r.esportaFIT(s) })
        case .crea(let b): FoglioSessionBuilder(seduta: b.s, dataIniziale: b.data)
        case .routine(let x): FoglioRoutineEdit(routine: x.r)
        case .feedback(let id): FoglioFeedback(id: id, titolo: tra("regole.seduta", .str(id)).titolo.t)
        case .file(let f): CondividiFile(url: f.url)
        case .foglio(let f):
            switch f {
            case .importa: FoglioCoachImport()
            case .checkin: FoglioCheckin()
            case .orologio: FoglioGarminSync()
            case .test: FoglioTestCorsa()
            case .esercizi: ElencoEsercizi()
            case .strumenti: FoglioStrumentiPalestra()
            case .registro: FoglioRegistroCoach()
            case .misure: Assessment()
            case .impostazioni:
                NavigationStack {
                    Pagina { ImpostazioniTraining() }
                        .navigationTitle("Impostazioni")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { r.carta = nil } } }
                }
            }
        }
    }
}
