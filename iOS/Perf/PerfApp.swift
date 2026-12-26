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
    enum Scheda: Hashable { case oggi, fitness, biologia, registra }
    var scheda = Scheda.oggi
    var registra = false
    var chiedi = false
    var diario = false
    var domanda: String?
    /// Perché una traccia GPS non è entrata.
    var erroreTraccia: String?
    /// Le pagine aperte sopra Oggi: ci arrivano i widget.
    var percorso = NavigationPath()

    /// Una traccia condivisa con Perf apre il suo allenamento.
    func traccia(_ file: URL) {
        do {
            let a = try Percorso.importa(file)
            var p = NavigationPath()
            p.append(a)
            (scheda, percorso) = (.oggi, p)
        } catch { erroreTraccia = error.localizedDescription }
    }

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
            Tab("Oggi", image: "soma.pulse", value: Giro.Scheda.oggi) { NavigationStack(path: $giro.percorso) { VistaOggi() } }
            Tab("Fitness", systemImage: "figure.run", value: Giro.Scheda.fitness) { NavigationStack { VistaFitness() } }
            Tab("Biologia", image: "soma.longevity", value: Giro.Scheda.biologia) { NavigationStack { VistaBiologia() } }
            Tab("Registra", systemImage: "plus", value: Giro.Scheda.registra, role: .prominent) { Color.clear }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { BarraChiedi() }
        .sheet(isPresented: $giro.registra) { VistaRegistra().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $giro.chiedi) { VistaChiedi() }
        .sheet(isPresented: $giro.diario) { NavigationStack { VistaDiario() } }
        .alert("Traccia non aggiunta", isPresented: Binding(get: { giro.erroreTraccia != nil }, set: { if !$0 { giro.erroreTraccia = nil } })) {} message: { Text(giro.erroreTraccia ?? "") }
        .onOpenURL { u in
            if u.isFileURL { return giro.traccia(u) }
            switch u.host() {
            case "chiedi": giro.chiedi = true
            case "registra": giro.registra = true
            case "fitness": giro.scheda = .fitness
            case "diario": giro.diario = true
            case "biologia": giro.scheda = .biologia
            case let h?:
                giro.scheda = .oggi
                var p = NavigationPath()
                if let x = Punteggio(rawValue: h) { p.append(x) } else if let x = Metrica(rawValue: h) { p.append(x) }
                giro.percorso = p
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
                Text("Chiedi a Claude").font(.subheadline.weight(.medium)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.circle.fill").font(.title3).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
