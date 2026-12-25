//
//  OggiView.swift
//  Prism
//

import SwiftUI
import SomaUI

/// La prima schermata di Perf: quanto posso spingere oggi, perché, e che cosa
/// fare fino a stasera. Dall'alto: il giudizio, i tre punteggi, l'obiettivo di
/// sforzo, la giornata di Life, energia e stress, i parametri della notte, il sonno di stanotte,
/// la settimana e Claude.
struct OggiView: View {
    static let parti: Set<ScoreDetailInputs.Part> = [.heart, .breathing, .nightVitals]

    @Environment(HealthDashboard.self) private var health
    @Environment(AppRouter.self) private var router
    @Environment(\.somaTheme) private var theme
    @State private var inputs: ScoreDetailInputs?

    var body: some View {
        let metrics = theme.metrics
        let giornata = Giornata(scores: health.scores, inputs: inputs)

        SomaPageScroll {
            VStack(alignment: .leading, spacing: metrics.cardSpacing) {
                OggiTestata(giornata: giornata, legge: health.isReadingScores && health.scores == nil)
                    .padding(.bottom, metrics.spaceS)
                OggiAnelli(giornata: giornata)
                    .padding(.bottom, metrics.spaceS)
                if saluteFerma {
                    HealthStatusCard()
                } else if health.hasReadScores, health.scores?.nightsRecorded ?? 0 == 0 {
                    OggiCollega()
                }
                scheda(.strain) { OggiSforzo(giornata: giornata) }
                OggiLife(livello: giornata.livello)
                HStack(spacing: metrics.cardSpacing) {
                    TileLink(value: ScoreRoute.energy) {
                        OggiRiquadro(titolo: "Energia", valore: giornata.energia, nota: Self.energia(giornata.energia),
                                     serie: health.scores?.energyCurve.map { $0.level } ?? [], tinta: theme.colors.statusNormal.color)
                    }
                    TileLink(value: ScoreRoute.stress) {
                        OggiRiquadro(titolo: "Stress", valore: giornata.stress, nota: Self.stress(giornata.stress),
                                     serie: health.scores?.stressSeries.suffix(14).map { $0 } ?? [], tinta: theme.aspects[.mind].identity.color)
                    }
                }
                TileLink(value: ScoreRoute.lastNight) { OggiParametri(giornata: giornata) }
                scheda(.sleep) { OggiStasera(giornata: giornata) }
                scheda(.recovery) { OggiSettimana(giornata: giornata) }
                OggiClaude(domande: ContestoClaude.domande(giornata)) { domanda in
                    ClaudeComando.shared.domandaInAttesa = domanda
                    router.selection = "ask"
                }
            }
            .padding(.horizontal, metrics.pagePadding)
            .padding(.bottom, metrics.leadSpacing)
            .somaReadableWidth()
        }
        .softScrollEdges()
        .background(theme.colors.canvas.color.ignoresSafeArea())
        .task { await health.loadToday() }
        .scoreInputs(Self.parti, into: $inputs)
    }

    /// Salute non c'è o non ha risposto. Mentre legge non si dice niente: lo
    /// dice già la testata.
    private var saluteFerma: Bool {
        switch health.status {
        case .unavailable, .failed: true
        case .idle, .loading, .ready: false
        }
    }

    /// Una scheda che apre la pagina di un anello: lo zoom parte solo
    /// dall'anello, perché due origini con lo stesso nome si disturbano.
    private func scheda(_ route: ScoreRoute, @ViewBuilder _ contenuto: () -> some View) -> some View {
        NavigationLink(value: route) { contenuto().contentShape(.rect) }
            .buttonStyle(.somaGlassPress)
    }

    private static func energia(_ valore: Int?) -> String {
        switch valore {
        case nil: "Serve una notte"
        case .some(..<34): "Quasi scarica"
        case .some(..<67): "A metà"
        default: "Carica"
        }
    }

    private static func stress(_ valore: Int?) -> String {
        switch valore {
        case nil: "Servono 7 giorni"
        case .some(..<34): "Basso"
        case .some(..<67): "Medio"
        default: "Alto"
        }
    }
}

/// Le misure della prima pagina che il tema non ha, in un posto solo.
private enum OggiMisure {
    /// La corona vuota di un anello.
    static let traccia = 0.16
    /// La zona da raggiungere.
    static let obiettivo = 0.36
    /// La fascia abituale di un parametro.
    static let fascia = 0.28

    /// La larghezza della riga e del valore di un parametro.
    static func colonna(_ theme: SomaTheme) -> CGFloat {
        theme.metrics.minimumTapTarget + theme.metrics.spaceXXL
    }
}

extension Giornata.Livello {
    /// Il colore del recupero: verde, giallo, rosso, e neutro finché impara.
    func colore(_ theme: SomaTheme) -> Color {
        switch self {
        case .impara: theme.colors.inkSecondary.color
        case .recupera: theme.colors.statusAlert.color
        case .misura: theme.colors.statusOut.color
        case .spingi: theme.colors.statusNormal.color
        }
    }
}

// MARK: - Testata

private struct OggiTestata: View {
    let giornata: Giornata
    let legge: Bool
    @Environment(\.somaTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.metrics.spaceXS) {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "it_IT")))
                .somaFont(theme.typography.callout)
                .foregroundStyle(theme.colors.inkSecondary.color)
            Text(legge ? "Leggo i tuoi dati" : giornata.livello.titolo)
                .somaFont(theme.typography.display)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !legge {
                Text(giornata.motivo)
                    .somaFont(theme.typography.body)
                    .foregroundStyle(theme.colors.inkSecondary.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, theme.metrics.spaceM)
    }
}

// MARK: - Anelli

private struct OggiAnelli: View {
    let giornata: Giornata
    @Environment(\.somaTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: theme.metrics.cardSpacing) {
            TileLink(value: ScoreRoute.recovery) {
                OggiAnello(nome: "Recupero", valore: giornata.recupero, colore: giornata.livello.colore(theme))
            }
            TileLink(value: ScoreRoute.sleep) {
                OggiAnello(nome: "Sonno", valore: giornata.sonno, colore: theme.aspects[.sleep].identity.color)
            }
            TileLink(value: ScoreRoute.strain) {
                OggiAnello(nome: "Sforzo", valore: giornata.sforzo, colore: theme.aspects[.activity].identity.color,
                           obiettivo: giornata.obiettivo)
            }
        }
    }
}

private struct OggiAnello: View {
    let nome: String
    let valore: Int?
    let colore: Color
    var obiettivo: ClosedRange<Int>?

    @Environment(\.somaTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var apparso = false

    var body: some View {
        let spessore = theme.metrics.spaceS
        let frazione = valore.map { min(1, max(0, Double($0) / 100)) } ?? 0

        VStack(spacing: theme.metrics.spaceS) {
            ZStack {
                Circle().stroke(colore.opacity(OggiMisure.traccia), lineWidth: spessore)
                if let obiettivo {
                    // La zona da raggiungere, sulla stessa corona.
                    Circle()
                        .trim(from: Double(obiettivo.lowerBound) / 100, to: Double(obiettivo.upperBound) / 100)
                        .stroke(colore.opacity(OggiMisure.obiettivo), lineWidth: spessore)
                        .rotationEffect(.degrees(-90))
                }
                Circle()
                    .trim(from: 0, to: apparso || reduceMotion ? frazione : 0)
                    .stroke(colore, style: StrokeStyle(lineWidth: spessore, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                SomaNumber(valore.map { "\($0)" }, theme.typography.metric)
                    .foregroundStyle(theme.colors.inkPrimary.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(spessore * 1.5)
            }
            .aspectRatio(1, contentMode: .fit)
            .padding(spessore / 2)
            Text(nome)
                .somaFont(theme.typography.callout)
                .foregroundStyle(theme.colors.inkSecondary.color)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            guard !apparso else { return }
            withAnimation(reduceMotion ? nil : theme.motion.reveal) { apparso = true }
        }
        .animation(reduceMotion ? nil : theme.motion.standard, value: frazione)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(nome)
        .accessibilityValue(valore.map { "\($0) su 100" } ?? "Non disponibile")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Schede

struct OggiTitolo: View {
    let titolo: String
    var nota: String?
    @Environment(\.somaTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(titolo)
                .somaFont(theme.typography.cardTitle)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: theme.metrics.spaceS)
            if let nota {
                Text(nota)
                    .somaFont(theme.typography.callout)
                    .foregroundStyle(theme.colors.inkSecondary.color)
            }
        }
    }
}

private struct OggiSforzo: View {
    let giornata: Giornata
    @Environment(\.somaTheme) private var theme

    var body: some View {
        let colore = theme.aspects[.activity].identity.color
        let altezza = theme.metrics.spaceS

        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: "Quanto spingere", nota: giornata.obiettivo.map { "Da \($0.lowerBound) a \($0.upperBound)" })
                GeometryReader { spazio in
                    let largo = spazio.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.colors.surfaceRecessed.color)
                        if let obiettivo = giornata.obiettivo {
                            Capsule().fill(colore.opacity(OggiMisure.obiettivo))
                                .frame(width: largo * Double(obiettivo.upperBound - obiettivo.lowerBound) / 100)
                                .offset(x: largo * Double(obiettivo.lowerBound) / 100)
                        }
                        if let sforzo = giornata.sforzo {
                            Capsule().fill(colore)
                                .frame(width: max(altezza, largo * Double(min(100, sforzo)) / 100))
                        }
                    }
                }
                .frame(height: altezza)
                .accessibilityHidden(true)
                Text(giornata.consiglioSforzo)
                    .somaFont(theme.typography.body)
                    .foregroundStyle(theme.colors.inkSecondary.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct OggiRiquadro: View {
    let titolo: String
    let valore: Int?
    let nota: String
    let serie: [Double?]
    let tinta: Color
    @Environment(\.somaTheme) private var theme

    var body: some View {
        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceS) {
                OggiTitolo(titolo: titolo)
                SomaNumber(valore.map { "\($0)" }, theme.typography.metric)
                    .foregroundStyle(theme.colors.inkPrimary.color)
                Text(nota)
                    .somaFont(theme.typography.callout)
                    .foregroundStyle(theme.colors.inkSecondary.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Group {
                    if serie.compactMap({ $0 }).count > 1 {
                        SomaSparkline(serie, tint: tinta, filled: true)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: theme.metrics.chartSparkHeight)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OggiParametri: View {
    let giornata: Giornata
    @Environment(\.somaTheme) private var theme

    var body: some View {
        let conto = giornata.parametriInFascia

        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: "Parametri della notte",
                           nota: conto.letti == 0 ? nil : "\(conto.dentro) su \(conto.letti) nella norma")
                ForEach(giornata.parametri) { OggiParametroRiga(parametro: $0) }
            }
        }
    }
}

private struct OggiParametroRiga: View {
    let parametro: Giornata.Parametro
    @Environment(\.somaTheme) private var theme

    var body: some View {
        let fuori = parametro.posizione == .sopra || parametro.posizione == .sotto
        let colore = fuori ? theme.colors.statusOut.color : theme.colors.statusNormal.color

        HStack(spacing: theme.metrics.spaceM) {
            Text(parametro.tipo.nome)
                .somaFont(theme.typography.body)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if let frazione = parametro.frazione {
                    GeometryReader { spazio in
                        let lato = theme.metrics.spaceM
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.colors.surfaceRecessed.color)
                            Capsule().fill(theme.colors.statusNormal.color.opacity(OggiMisure.fascia))
                                .frame(width: spazio.size.width / 3)
                                .offset(x: spazio.size.width / 3)
                            Circle().fill(colore)
                                .frame(width: lato, height: lato)
                                .offset(x: (spazio.size.width - lato) * frazione)
                        }
                        .frame(height: lato)
                    }
                    .frame(height: theme.metrics.spaceM)
                }
            }
            .frame(width: OggiMisure.colonna(theme))
            .accessibilityHidden(true)
            SomaNumber(parametro.testo, theme.typography.rowValue, unit: parametro.valore == nil ? nil : parametro.tipo.unita,
                       unitSpec: theme.typography.caption)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .lineLimit(1)
                .frame(width: OggiMisure.colonna(theme), alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(parole)
    }

    private var parole: String {
        switch parametro.posizione {
        case .sotto: "Sotto il solito"
        case .sopra: "Sopra il solito"
        case .dentro: "Nella norma"
        case nil: ""
        }
    }
}

private struct OggiStasera: View {
    let giornata: Giornata
    @Environment(\.somaTheme) private var theme

    var body: some View {
        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: "Stanotte", nota: giornata.debito.map { "Debito \(Giornata.durata($0))" })
                if let stasera = giornata.stasera {
                    HStack(alignment: .firstTextBaseline) {
                        voce("A letto entro", stasera.letto)
                        Spacer(minLength: 0)
                        voce("Da dormire", stasera.bisogno)
                        Spacer(minLength: 0)
                        voce("Sveglia", stasera.sveglia)
                    }
                } else {
                    Text("Dopo tre notti ti dico a che ora andare a letto.")
                        .somaFont(theme.typography.body)
                        .foregroundStyle(theme.colors.inkSecondary.color)
                }
            }
        }
    }

    private func voce(_ nome: String, _ valore: String) -> some View {
        VStack(alignment: .leading, spacing: theme.metrics.spaceXS) {
            Text(valore)
                .somaFont(theme.typography.metricCompact)
                .foregroundStyle(theme.colors.inkPrimary.color)
            Text(nome)
                .somaFont(theme.typography.caption)
                .foregroundStyle(theme.colors.inkSecondary.color)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sette giorni: la colonna è il recupero, la tacca lo sforzo dello stesso
/// giorno. Si vede subito quando si è spinto più di quanto il corpo reggeva.
private struct OggiSettimana: View {
    let giornata: Giornata
    @Environment(\.somaTheme) private var theme

    var body: some View {
        let recupero = giornata.settimanaRecupero
        let altezza = theme.metrics.chartSparkHeight + theme.metrics.minimumTapTarget

        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: "La settimana")
                if recupero.compactMap({ $0 }).isEmpty {
                    Text("Si riempie con le prime notti.")
                        .somaFont(theme.typography.body)
                        .foregroundStyle(theme.colors.inkSecondary.color)
                } else {
                    HStack(alignment: .bottom, spacing: theme.metrics.spaceS) {
                        ForEach(recupero.indices, id: \.self) { indice in
                            giorno(indice, altezza: altezza)
                        }
                    }
                    HStack(spacing: theme.metrics.spaceM) {
                        legenda("Recupero", theme.colors.statusNormal.color)
                        legenda("Sforzo", theme.colors.inkPrimary.color)
                    }
                }
            }
        }
    }

    private func giorno(_ indice: Int, altezza: CGFloat) -> some View {
        let recupero = giornata.settimanaRecupero[indice]
        let sforzo = giornata.settimanaSforzo.indices.contains(indice) ? giornata.settimanaSforzo[indice] : nil
        let data = Calendar.current.date(byAdding: .day, value: indice - giornata.settimanaRecupero.count + 1, to: .now) ?? .now

        return VStack(spacing: theme.metrics.spaceXS) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: theme.metrics.spaceS, style: .continuous)
                    .fill(theme.colors.surfaceRecessed.color)
                if let recupero {
                    RoundedRectangle(cornerRadius: theme.metrics.spaceS, style: .continuous)
                        .fill(Giornata.Livello(recupero: Int(recupero)).colore(theme))
                        .frame(height: max(theme.metrics.spaceS, altezza * min(1, recupero / 100)))
                }
                if let sforzo {
                    Capsule()
                        .fill(theme.colors.inkPrimary.color)
                        .frame(height: theme.metrics.spaceXS)
                        .padding(.horizontal, theme.metrics.spaceXS)
                        .offset(y: -(altezza - theme.metrics.spaceXS) * min(1, max(0, sforzo / 100)))
                }
            }
            .frame(height: altezza)
            Text(data, format: .dateTime.weekday(.narrow).locale(Locale(identifier: "it_IT")))
                .somaFont(theme.typography.caption)
                .foregroundStyle(theme.colors.inkSecondary.color)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(data, format: .dateTime.weekday(.wide).locale(Locale(identifier: "it_IT"))))
        .accessibilityValue("Recupero \(recupero.map { "\(Int($0))" } ?? "non disponibile"), sforzo \(sforzo.map { "\(Int($0))" } ?? "non disponibile")")
    }

    private func legenda(_ nome: String, _ colore: Color) -> some View {
        HStack(spacing: theme.metrics.spaceXS) {
            Circle().fill(colore).frame(width: theme.metrics.spaceS, height: theme.metrics.spaceS)
            Text(nome)
                .somaFont(theme.typography.caption)
                .foregroundStyle(theme.colors.inkSecondary.color)
        }
        .accessibilityHidden(true)
    }
}

/// Finché Salute non ha una notte: come far arrivare i dati del Fitbit Air.
/// Google Health li scrive in Apple Salute da sé, una volta collegato.
private struct OggiCollega: View {
    @Environment(\.somaTheme) private var theme
    @Environment(\.openURL) private var openURL

    private let passi = [
        "Apri Google Health e tocca Connessioni in alto a sinistra.",
        "Entra in App e servizi e scegli Apple Health.",
        "Accetta e attiva tutte le categorie.",
    ]

    var body: some View {
        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: "Collega il Fitbit Air")
                Text("Si fa una volta sola, poi i dati arrivano da soli.")
                    .somaFont(theme.typography.body)
                    .foregroundStyle(theme.colors.inkSecondary.color)
                ForEach(passi.indices, id: \.self) { indice in
                    HStack(alignment: .firstTextBaseline, spacing: theme.metrics.spaceM) {
                        Text("\(indice + 1)")
                            .somaFont(theme.typography.rowValue)
                            .foregroundStyle(theme.colors.inkSecondary.color)
                        Text(passi[indice])
                            .somaFont(theme.typography.body)
                            .foregroundStyle(theme.colors.inkPrimary.color)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Button("Apri Salute") {
                    if let url = URL(string: "x-apple-health://") { openURL(url) }
                }
                .somaFont(theme.typography.body)
                .foregroundStyle(theme.colors.accent.color)
                .frame(minHeight: theme.metrics.minimumTapTarget)
            }
        }
    }
}

private struct OggiClaude: View {
    let domande: [String]
    let chiedi: (String) -> Void
    @Environment(\.somaTheme) private var theme

    var body: some View {
        SomaCard {
            VStack(alignment: .leading, spacing: 0) {
                OggiTitolo(titolo: "Chiedi a Claude")
                    .padding(.bottom, theme.metrics.spaceS)
                ForEach(domande, id: \.self) { domanda in
                    Button { chiedi(domanda) } label: {
                        HStack {
                            Text(domanda)
                                .somaFont(theme.typography.body)
                                .foregroundStyle(theme.colors.inkPrimary.color)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: theme.metrics.spaceS)
                            Image(systemName: "arrow.up.right")
                                .somaGlyph(theme.typography.glyph, size: theme.metrics.browseChevronSize)
                                .foregroundStyle(theme.colors.inkSecondary.color)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: theme.metrics.minimumTapTarget)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.somaGlassPress)
                }
            }
        }
    }
}
