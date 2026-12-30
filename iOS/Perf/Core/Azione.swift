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

/// Che cosa è successo all'app che ha fatto partire l'automazione.
enum MomentoUso: String, AppEnum {
    case aperta, chiusa
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Momento"
    static let caseDisplayRepresentations: [MomentoUso: DisplayRepresentation] = [.aperta: "App aperta", .chiusa: "App chiusa"]
}

struct SegnaUsoTelefono: AppIntent {
    static let title: LocalizedStringResource = "Segna uso telefono"
    static let description = IntentDescription("Registra in silenzio un momento d'uso del telefono per capire il giorno dopo se lo hai usato prima di dormire.")
    static let openAppWhenRun = false

    /// Facoltativo: senza, l'automazione fatta prima continua a funzionare.
    @Parameter(title: "Momento") var momento: MomentoUso?

    static var parameterSummary: some ParameterSummary { Summary("Segna uso telefono: \(\.$momento)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        UsoTelefono.s.segna(origine: momento?.rawValue ?? "app")
        return .result()
    }
}

struct AzioniPerf: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AggiornaPerf(), phrases: ["Aggiorna \(.applicationName)"], shortTitle: "Aggiorna Perf", systemImageName: "arrow.clockwise")
        AppShortcut(intent: SegnaUsoTelefono(), phrases: ["Segna uso telefono su \(.applicationName)"], shortTitle: "Segna uso telefono", systemImageName: "iphone.slash")
    }
}
