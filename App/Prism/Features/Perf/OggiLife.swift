//
//  OggiLife.swift
//  Prism
//

import SwiftUI
import SomaUI

/// Life dentro Oggi: la seduta del giorno letta con il recupero, i prossimi
/// impegni e le cose da fare. Finché non è collegata offre di collegarla.
struct OggiLife: View {
    let livello: Giornata.Livello

    @Environment(\.somaTheme) private var theme
    @State private var life = Life.shared
    @State private var collega = false
    @Environment(\.scenePhase) private var fase

    var body: some View {
        SomaCard {
            VStack(alignment: .leading, spacing: theme.metrics.spaceM) {
                OggiTitolo(titolo: life.stato == .scollegata ? "Collega Life" : "La tua giornata")
                switch life.stato {
                case .scollegata:
                    testo("Impegni, cose da fare e allenamento di oggi, accanto al recupero.")
                    tasto("Collega") { collega = true }
                case .errore:
                    testo("Life non risponde.")
                    tasto("Controlla il collegamento") { collega = true }
                case .legge where life.giornata == nil:
                    testo("Leggo la giornata.")
                case .legge, .pronta:
                    if let giornata = life.giornata { contenuto(giornata) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { await life.leggi() }
        .onChange(of: fase) { _, nuova in
            if nuova == .active { Task { await life.leggi() } }
        }
        .sheet(isPresented: $collega) { LifeCollega() }
    }

    @ViewBuilder
    private func contenuto(_ giornata: LifeGiornata) -> some View {
        let davanti = Array(giornata.davanti(Life.ora(.now)).prefix(3))
        let compiti = Array(giornata.task.prefix(3))

        if let seduta = giornata.seduta {
            VStack(alignment: .leading, spacing: theme.metrics.spaceXS) {
                riga(seduta.titolo, seduta.fatta ? "Fatta" : seduta.ora, tinta: theme.aspects[.activity].identity.color)
                if let consiglio = giornata.consiglio(livello) { testo(consiglio) }
            }
        }
        ForEach(davanti.indices, id: \.self) { indice in
            riga(davanti[indice].titolo, davanti[indice].inizio ?? "Tutto il giorno", tinta: theme.aspects[.mind].identity.color)
        }
        ForEach(compiti.indices, id: \.self) { indice in
            riga(compiti[indice].titolo, compiti[indice].in_ritardo == true ? "In ritardo" : compiti[indice].ora,
                 tinta: theme.colors.inkSecondary.color)
        }
        if giornata.seduta == nil, davanti.isEmpty, compiti.isEmpty {
            testo("Niente in programma per il resto di oggi.")
        } else if giornata.task.count > compiti.count {
            testo("Altre \(giornata.task.count - compiti.count) cose da fare in Life.")
        }
    }

    private func riga(_ titolo: String, _ quando: String?, tinta: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.metrics.spaceS) {
            Circle().fill(tinta).frame(width: theme.metrics.spaceS, height: theme.metrics.spaceS)
                .accessibilityHidden(true)
            Text(titolo)
                .somaFont(theme.typography.body)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .lineLimit(2)
            Spacer(minLength: theme.metrics.spaceS)
            if let quando {
                Text(quando)
                    .somaFont(theme.typography.callout)
                    .foregroundStyle(theme.colors.inkSecondary.color)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func testo(_ parole: String) -> some View {
        Text(parole)
            .somaFont(theme.typography.body)
            .foregroundStyle(theme.colors.inkSecondary.color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func tasto(_ nome: String, _ azione: @escaping () -> Void) -> some View {
        Button(nome, action: azione)
            .somaFont(theme.typography.body)
            .foregroundStyle(theme.colors.accent.color)
            .frame(minHeight: theme.metrics.minimumTapTarget)
    }
}

/// Collega o scollega Life: si incolla quello che Life copia per il suo widget.
private struct LifeCollega: View {
    @Environment(\.somaTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var life = Life.shared
    @State private var sbagliato = false

    var body: some View {
        VStack(alignment: .leading, spacing: theme.metrics.spaceL) {
            Text("Collega Life")
                .somaFont(theme.typography.title)
                .foregroundStyle(theme.colors.inkPrimary.color)
                .accessibilityAddTraits(.isHeader)
            Text("In Life apri Impostazioni, poi Widget iPhone, e copia lo script. Torna qui e incolla. L'indirizzo resta nel portachiavi di questo iPhone.")
                .somaFont(theme.typography.body)
                .foregroundStyle(theme.colors.inkSecondary.color)
                .fixedSize(horizontal: false, vertical: true)
            PasteButton(payloadType: String.self) { testi in
                Task { @MainActor in
                    if life.collega(testi.first ?? "") { dismiss() } else { sbagliato = true }
                }
            }
            if sbagliato {
                Text("Qui dentro non c'è l'indirizzo di Life. Copia di nuovo lo script.")
                    .somaFont(theme.typography.body)
                    .foregroundStyle(theme.colors.statusAlert.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if life.stato != .scollegata {
                Button("Scollega Life", role: .destructive) {
                    life.scollega()
                    dismiss()
                }
                .somaFont(theme.typography.body)
                .frame(minHeight: theme.metrics.minimumTapTarget)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.metrics.pagePadding)
        .padding(.top, theme.metrics.spaceL)
        .background(theme.colors.canvas.color.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
