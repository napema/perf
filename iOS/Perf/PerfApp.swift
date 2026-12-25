import LifeModuli
import SwiftUI

@main
struct PerfApp: App {
    @Environment(\.scenePhase) private var fase

    init() { Motore.registraCompito() }

    var body: some Scene {
        WindowGroup {
            Radice()
                .tint(.corallo)
                .environment(\.locale, Formati.it)
        }
        .onChange(of: fase) { _, nuova in
            switch nuova {
            case .active:
                Moduli.s.collega()
                Moduli.s.visibile(true)
                Coach.s.visibile(true)
                Task { await Motore.s.apri() }
            case .background:
                Moduli.s.visibile(false)
                Coach.s.visibile(false)
                Riquadro.aggiorna()
                Motore.programma()
            default: break
            }
        }
    }
}

/// Dove si è nell'app.
@MainActor
@Observable
final class Giro {
    static let s = Giro()
    enum Scheda: Hashable { case oggi, fitness, diario, biologia, registra }
    var scheda = Scheda.oggi
    var registra = false
    var chiedi = false
    var domanda: String?

    func apriChat(_ testo: String) {
        domanda = testo
        chiedi = true
    }
}

struct Radice: View {
    var body: some View {
        if Motore.s.stato == .daCollegare { Benvenuto() } else { Schede().modifier(StratoLife()) }
    }
}

struct Schede: View {
    @Bindable private var giro = Giro.s

    var body: some View {
        // Il più in basso a destra apre il foglio e lascia la tab dov'è.
        let scelta = Binding<Giro.Scheda>(
            get: { giro.scheda },
            set: { nuova in
                if nuova == .registra { giro.registra = true } else { giro.scheda = nuova }
            })
        TabView(selection: scelta) {
            Tab("Oggi", image: "soma.pulse", value: Giro.Scheda.oggi) { NavigationStack { VistaOggi() } }
            Tab("Fitness", systemImage: "figure.run", value: Giro.Scheda.fitness) { NavigationStack { VistaFitness() } }
            Tab("Diario", image: "soma.track", value: Giro.Scheda.diario) { NavigationStack { VistaDiario() } }
            Tab("Biologia", image: "soma.longevity", value: Giro.Scheda.biologia) { NavigationStack { VistaBiologia() } }
            Tab("Registra", systemImage: "plus", value: Giro.Scheda.registra, role: .prominent) { Color.clear }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { BarraChiedi() }
        .sheet(isPresented: $giro.registra) { VistaRegistra().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $giro.chiedi) { VistaChiedi() }
        .onOpenURL { u in
            switch u.host() {
            case "chiedi": giro.chiedi = true
            case "registra": giro.registra = true
            case "fitness": giro.scheda = .fitness
            case "diario": giro.scheda = .diario
            case "biologia": giro.scheda = .biologia
            default: giro.scheda = .oggi
            }
        }
    }
}

private struct BarraChiedi: View {
    var body: some View {
        Button {
            tocco()
            Giro.s.chiedi = true
        } label: {
            HStack(spacing: 10) {
                Image("soma.mark").font(.body.weight(.semibold)).foregroundStyle(Color.corallo)
                Text(Coach.s.collegato ? "Chiedi a Claude" : "Chiedi qualcosa ai tuoi dati").font(.subheadline.weight(.medium)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.circle.fill").font(.title3).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
