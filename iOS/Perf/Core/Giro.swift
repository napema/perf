import LifeModuli
import SwiftUI

/// Le pagine di Fitness che si aprono anche da fuori: un avviso, un widget, Life.
enum PaginaFitness: Hashable { case palestra, corsa, mobilita, piano, carico, settimana }

/// Dove si è nell'app, e come ci si arriva da un indirizzo `perf://`. Avvisi, widget e Life passano tutti da qui.
@MainActor
@Observable
final class Giro {
    static let s = Giro()
    enum Scheda: Hashable { case oggi, fitness, pasti, biologia, registra }
    var scheda = Scheda.oggi
    var registra = false
    var chiedi = false
    var diario = false
    /// Quale scheda aprire nel diario: 0 Oggi, 1 Effetti.
    var paginaDiario = 0
    /// Una domanda da mandare subito, o l'inizio di una frase da completare.
    var domanda: String?
    var bozza: String?
    /// Fitness apre Ricalibra appena si vede.
    var ricalibra = false
    /// Fitness apre "Fammi una seduta" appena si vede.
    var nuovaSeduta = false
    /// Perché una traccia GPS non è entrata.
    var erroreTraccia: String?
    /// Le pagine aperte sopra Oggi e sopra Fitness.
    var percorso = NavigationPath()
    var percorsoFitness = NavigationPath()
    /// Cambia quando si arriva da fuori, e le quattro tab ripartono dalla loro prima pagina.
    private(set) var radici = 0

    /// Una traccia condivisa con Perf apre il suo allenamento.
    func traccia(_ file: URL) {
        do {
            let a = try Percorso.importa(file)
            sopraOggi(a)
        } catch { erroreTraccia = error.localizedDescription }
    }

    func apriChat(_ testo: String, manda: Bool = true) {
        if manda { domanda = testo } else { bozza = testo }
        chiedi = true
    }

    func apriDiario(effetti: Bool = false) {
        paginaDiario = effetti ? 1 : 0
        diario = true
    }

    func apri(_ u: URL) {
        if u.isFileURL { return traccia(u) }
        guard u.scheme == "perf" else { return }
        vai(u.host() ?? "", u.pathComponents.filter { $0 != "/" }.joined(separator: "/"), daFuori: true)
    }

    /// Una pagina per nome. `id` serve alle sedute e agli allenamenti. Da un avviso o da un widget si riparte dalla radice:
    /// le pagine aperte con un tocco non stanno nel percorso e resterebbero sopra quella nuova.
    func vai(_ pagina: String, _ id: String = "", daFuori: Bool = false) {
        if pagina == "chiedi", chiedi { return }
        // Un foglio rimasto aperto coprirebbe la pagina nuova. Un allenamento in corso invece non si chiude mai da solo.
        if !Regia.s.inCorso, let sotto = Self.radice, sotto.presentedViewController != nil {
            sotto.dismiss(animated: false) { Task { self.porta(pagina, id, daFuori) } }
        } else { porta(pagina, id, daFuori) }
    }

    private static var radice: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
    }

    private func porta(_ pagina: String, _ id: String, _ daFuori: Bool) {
        if daFuori, !["chiedi", "registra", "diario", "effetti"].contains(pagina) { radici += 1 }
        (registra, chiedi, diario) = (false, false, false)
        switch pagina {
        case "chiedi": chiedi = true
        case "registra": registra = true
        case "diario": paginaDiario = 0; diario = true
        case "effetti": paginaDiario = 1; diario = true
        case "biologia": scheda = .biologia
        case "pasti": scheda = .pasti
        case "fitness": sopraFitness(nil)
        case "carico": sopraFitness(.carico)
        case "mobilita": sopraFitness(.mobilita)
        case "piano": sopraFitness(.piano)
        case "settimana": sopraFitness(.settimana)
        case "ricalibra":
            sopraFitness(nil)
            ricalibra = true
        case "checkin":
            sopraFitness(nil)
            conLife { Regia.s.apri(.checkin) }
        case "seduta":
            sopraFitness(nil)
            conLife { if let s = id.isEmpty ? Moduli.s.sedutaDiOggi?.id : id { Regia.s.dettaglio(s) } }
        case "corta":
            sopraFitness(nil)
            conLife {
                guard let s = Moduli.s.piano.values.joined().first(where: { $0.id == id }) else { return }
                Regia.s.inizia(id, minima: true, parte: s.haCorsa ? .corsa : .palestra)
            }
        case "allenamento":
            if let a = Motore.s.storico.allenamenti.first(where: { $0.id == id }) { sopraOggi(a) } else { sopraFitness(nil) }
        case "calendario", "compiti":
            if let u = URL(string: pagina == "calendario" ? "life://calendario" : "life://todo") { UIApplication.shared.open(u) }
        default:
            if let x = Punteggio(rawValue: pagina) { sopraOggi(x) } else if let x = Metrica(rawValue: pagina) { sopraOggi(x) } else {
                scheda = .oggi
                percorso = NavigationPath()
            }
        }
    }

    private func sopraOggi(_ x: some Hashable) {
        var p = NavigationPath()
        p.append(x)
        (scheda, percorso) = (.oggi, p)
    }

    private func sopraFitness(_ p: PaginaFitness?) {
        var n = NavigationPath()
        if let p { n.append(p) }
        (scheda, percorsoFitness) = (.fitness, n)
    }

    /// I fogli di Life si aprono solo quando Life è pronta: da un avviso l'app parte da zero.
    private func conLife(_ azione: @escaping @MainActor () -> Void) {
        Task {
            for _ in 0..<40 where !(Moduli.s.pronti && Regia.s.pronta) { try? await Task.sleep(for: .seconds(0.25)) }
            // Il cambio di tab deve essere finito, o il foglio non esce.
            try? await Task.sleep(for: .seconds(0.3))
            if Moduli.s.pronti { azione() }
        }
    }
}
