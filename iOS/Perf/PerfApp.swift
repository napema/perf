import LifeModuli
import SwiftUI

@main
struct PerfApp: App {
    @Environment(\.scenePhase) private var fase

    init() {
        #if DEBUG
        if Prova.attiva, !ProcessInfo.processInfo.arguments.contains("-resta"), let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: URL.applicationSupportDirectory)
        }
        Prova.sorveglia()
        #endif
        Motore.registraCompito()
        Avvisi.prepara()
        // Anche quando è Salute a svegliare Perf, senza nessuna pagina aperta: se qui non si ascolta, il dato nuovo si perde.
        Motore.s.avvia()
    }

    var body: some Scene {
        WindowGroup {
            Radice()
                .tint(.corallo)
                .environment(\.locale, Formati.it)
            #if DEBUG
                .preferredColorScheme(Prova.aspetto)
            #endif
        }
        .onChange(of: fase) { _, nuova in
            switch nuova {
            case .active:
                UsoTelefono.s.segna(origine: "perf")
                Moduli.s.collega()
                Moduli.s.visibile(true)
                Coach.s.visibile(true)
                Task { await Motore.s.apri() }
            case .background:
                UsoTelefono.s.segna(origine: "perf.chiusa")
                Bracciale.s.ferma()
                Moduli.s.visibile(false)
                Coach.s.visibile(false)
                Riquadro.aggiorna()
                Motore.programma()
            default: break
            }
        }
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
            Tab("Oggi", image: "soma.pulse", value: Giro.Scheda.oggi) { NavigationStack(path: $giro.percorso) { VistaOggi() }.id(giro.radici) }
            Tab("Fitness", systemImage: "figure.run", value: Giro.Scheda.fitness) { NavigationStack(path: $giro.percorsoFitness) { VistaFitness() }.id(giro.radici) }
            Tab("Pasti", systemImage: "fork.knife", value: Giro.Scheda.pasti) { NavigationStack { VistaPasti() }.id(giro.radici) }
            Tab("Biologia", image: "soma.longevity", value: Giro.Scheda.biologia) { NavigationStack { VistaBiologia() }.id(giro.radici) }
            Tab("Registra", systemImage: "plus", value: Giro.Scheda.registra, role: .prominent) { Color.clear }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { BarraChiedi() }
        .sheet(isPresented: $giro.registra) { VistaRegistra().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $giro.chiedi) { VistaChiedi() }
        .sheet(isPresented: $giro.diario) { NavigationStack { VistaDiario(iniziale: giro.paginaDiario) } }
        .alert("Traccia non aggiunta", isPresented: Binding(get: { giro.erroreTraccia != nil }, set: { if !$0 { giro.erroreTraccia = nil } })) {} message: { Text(giro.erroreTraccia ?? "") }
        .onOpenURL { giro.apri($0) }
        .onAppear { Fluidita.s.installa() }
        .onChange(of: giro.scheda) { _, nuova in
            Fluidita.s.dove = nome(nuova)
            Fluidita.s.sveglia()
        }
    }

    private func nome(_ s: Giro.Scheda) -> String {
        switch s {
        case .oggi: "Oggi"
        case .fitness: "Fitness"
        case .pasti: "Pasti"
        case .biologia: "Biologia"
        case .registra: "Registra"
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
                SegnoClaude(misura: 28)
                Text("Chiedi a Claude").font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 10).padding(.trailing, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
