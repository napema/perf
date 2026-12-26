import AppIntents

/// "Aggiorna Perf" nei Comandi rapidi: un'automazione può farlo quando si ferma la sveglia o si chiude l'app dell'orologio.
/// Gira senza aprire Perf.
struct AggiornaPerf: AppIntent {
    static let title: LocalizedStringResource = "Aggiorna Perf"
    static let description = IntentDescription("Rilegge Salute, rifà i conti e li manda a Claude, senza aprire l'app.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await Motore.s.aggiorna(subito: true, perche: "Comandi rapidi")
        guard let g = Motore.s.oggi else { return .result(dialog: "Salute non mi ha dato i dati: sblocca il telefono e riprova.") }
        return .result(dialog: IntentDialog(stringLiteral: g.recupero.map { "Recupero \($0). \(g.titolo)." } ?? "Aggiornata. La notte non è ancora arrivata."))
    }
}

struct AzioniPerf: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AggiornaPerf(), phrases: ["Aggiorna \(.applicationName)"], shortTitle: "Aggiorna Perf", systemImageName: "arrow.clockwise")
    }
}
