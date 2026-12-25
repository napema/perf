import Combine
import SwiftUI

// L'unica porta tra Perf e il codice di Life. Allenamenti e Mobilità sono proprio le schermate di
// Life, compilate da un commit fissato della sua repo: stessi dati, stesse regole, nessuna copia.

public enum PonteLife {
    /// I limiti delle zone di battito scelti in Life: fine della 1, della 2, della 3 e della 4.
    public struct Zone: Equatable, Sendable {
        public var limiti: [Double]
        public var fcMassima: Double
    }

    public struct Muscolo: Identifiable, Equatable, Sendable {
        public var nome: String
        /// Quanto è pronto, da 0 a 100.
        public var pronto: Int
        public var id: String { nome }
    }

    public struct Giro: Identifiable, Equatable, Sendable {
        public var id: Int
        public var km: Double
        public var secondi: Double
        public var fc: Double?
        public var fcMassima: Double?
    }

    public struct Seduta: Identifiable, Equatable, Sendable {
        public var id: String
        public var titolo: String
        public var sottotitolo: String
        public var tipo: String
        public var data: String
        public var ora: String
        public var minuti: Double?
        public var fatta: Bool
    }

    public private(set) static var pronto = false
    private static var avviato = false
    private static var ascolti: Set<AnyCancellable> = []

    // MARK: Accesso e vita

    /// Da chiamare a ogni cambio di sessione. `token` si usa per rinnovarla.
    @MainActor
    public static func collega(utente: String?, email: String?, accesso: String?, token: @escaping () async throws -> String) {
        Rete.s.chiediToken = token
        Rete.s.imposta(utente: utente, email: email, token: accesso)
    }

    /// JavaScript e archivio si preparano fuori dal thread principale, come in Life.
    @MainActor
    public static func avvia(alCambio: @escaping @MainActor () -> Void) {
        guard !avviato, Rete.s.connesso else { return }
        avviato = true
        // Salute la scrive HealthKit, il Comando rapido di Life qui non serve.
        Salute.comandoAttivo = false
        AzioniAllenamento.gestore = { SessionePalestra.azioneDaFuori($0) }
        Task.detached(priority: .userInitiated) {
            _ = Logica.s
            _ = Archivio.s
            await MainActor.run {
                Logica.s.avvia()
                Archivio.s.avvia()
                pronto = true
                Logica.s.$versione
                    .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
                    .sink { _ in MainActor.assumeIsolated { alCambio() } }
                    .store(in: &ascolti)
                alCambio()
                Task { await AggiornaLogica.controlla() }
            }
        }
    }

    @MainActor
    public static func visibile(_ si: Bool) {
        guard pronto else { return }
        Logica.s.visibile(si)
        if si {
            Logica.s.battito()
            Archivio.s.avvia()
            Task { await AggiornaLogica.controlla() }
        } else {
            Archivio.s.ferma()
            Archivio.s.salvaOra()
            Logica.s.salvaMemoriaOra()
        }
    }

    /// All'uscita dall'account le copie dei dati di Life lasciano il telefono.
    @MainActor
    public static func dimentica() {
        guard pronto else { return }
        Archivio.s.ferma()
        Archivio.s.svuota()
        Logica.s.azzeraMemoria()
    }

    // MARK: Quello che Perf legge

    @MainActor
    public static var zone: Zone? {
        guard pronto else { return nil }
        let z = tra("analisi.limitiZone")
        guard let a = z.z1.num, let b = z.z2.num, let c = z.z3.num, let d = z.z4.num, let m = z.fcMax.num, a < b, b < c, c < d, d < m else { return nil }
        return Zone(limiti: [a, b, c, d], fcMassima: m)
    }

    @MainActor
    public static var muscoli: [Muscolo] {
        guard pronto else { return [] }
        return tra("coach.recuperoMuscoli").list.compactMap { m in
            guard let nome = m.nome.str, let p = m.percPronto.int else { return nil }
            return Muscolo(nome: nome, pronto: p)
        }
    }

    /// Le sedute del piano, dal giorno `da` al giorno `a` compresi ("AAAA-MM-GG").
    @MainActor
    public static func sedute(da: String, a: String) -> [Seduta] {
        guard pronto else { return [] }
        return tra("coach.seduteVive").list.compactMap { s in
            guard let id = s.id.str, let data = s.data.str, data >= da, data <= a else { return nil }
            return Seduta(id: id, titolo: s.titolo.t, sottotitolo: s.sottotitolo.t, tipo: s.tipo.t, data: data, ora: s.ora.t,
                          minuti: s.minuti.num, fatta: ["fatto", "minima"].contains(s.stato.t))
        }
    }

    /// I giri che Life ha già per la corsa di quel giorno, se ce n'è una lunga uguale.
    @MainActor
    public static func giri(data: String, km: Double) -> [Giro] {
        guard pronto else { return [] }
        let corsa = tra("dati.corseVive").list.last { $0.data.t == data && abs($0.km.d - km) <= max(0.06, km * 0.03) }
        guard let corsa else { return [] }
        return corsa.lap.list.enumerated().compactMap { i, g in
            guard let km = g.km.num, let tempo = g.tempo.num, km > 0.03, tempo > 0 else { return nil }
            return Giro(id: i + 1, km: km, secondi: tempo, fc: g.fc.num, fcMassima: g.fcMax.num)
        }
    }

    /// Apre la scheda di una seduta: la mostra la pagina Oggi appena compare.
    @MainActor
    public static func apri(seduta: String) { Instradatore.s.seduta = seduta }
}

/// Una schermata di Life dentro Perf. Va messa in un NavigationStack.
public struct PaginaLife: View {
    public enum Scheda: String, Sendable { case oggi, palestra, mobilita, piano }

    private let scheda: Scheda
    @State private var mobilita = "oggi"

    public init(_ scheda: Scheda) { self.scheda = scheda }

    public var body: some View {
        Group {
            if scheda == .mobilita {
                VistaMobilita(scheda: mobilita)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                Picker("Mobilità", selection: $mobilita) {
                                    Label("Oggi", systemImage: "figure.flexibility").tag("oggi")
                                    Label("Progressi", systemImage: "chart.line.uptrend.xyaxis").tag("progressi")
                                    Label("Altro", systemImage: "ellipsis").tag("altro")
                                }
                            } label: { Image(systemName: "ellipsis") }
                                .accessibilityLabel("Sezioni di Mobilità")
                        }
                    }
            } else {
                VistaTraining(scheda: scheda.rawValue)
            }
        }
        .tint(Color(hex: Modulo.di(scheda == .mobilita ? "mobilita" : "allenamenti")?.colore ?? "#FF453A"))
        .modifier(StratoAvvisi())
    }
}
