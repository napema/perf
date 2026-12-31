import QuartzCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// I 120 Hz, con lo stesso motore di Life (là si chiama Ritmo). Finché tocchi, scorri o qualcosa si anima,
/// un orologio chiede allo schermo il ritmo pieno: da solo iOS ne dà spesso 60 o 80. Quando è tutto fermo si spegne, così non costa batteria.
/// Conta anche i fotogrammi persi: si leggono in Profilo, Fluidità.
@MainActor
final class Fluidita: NSObject {
    static let s = Fluidita()

    /// La schermata aperta, per sapere dove si perdono i fotogrammi.
    var dove = "Oggi"
    private var orologio: CADisplayLink?
    private var finoA: CFTimeInterval = 0
    private var ultimo: CFTimeInterval = 0
    private var dita = false
    private var conti: [String: (fotogrammi: Int, persi: Int, tempo: Double)] = [:]

    /// Da chiamare sul thread principale, quando la finestra c'è.
    func installa() {
        guard orologio == nil else { return }
        let o = CADisplayLink(target: self, selector: #selector(batti))
        o.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        o.isPaused = true
        o.add(to: .main, forMode: .common)
        orologio = o
        for scena in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for f in scena.windows where f.windowLevel == .normal { f.addGestureRecognizer(SentinellaDita(target: nil, action: nil).prepara()) }
        }
    }

    /// Ritmo pieno per un po': prima di un'animazione che non parte dal dito.
    func sveglia(_ durata: Double = 1) {
        guard let orologio else { return }
        finoA = max(finoA, CACurrentMediaTime() + durata)
        if orologio.isPaused {
            ultimo = 0
            orologio.isPaused = false
        }
    }

    fileprivate func tocca(_ giu: Bool) {
        dita = giu
        sveglia(1.6)
    }

    @objc private func batti(_ o: CADisplayLink) {
        if ultimo > 0 {
            let passato = o.timestamp - ultimo
            let atteso = 1 / Double(max(60, UIScreen.main.maximumFramesPerSecond))
            // Oltre il mezzo secondo non è uno scatto: l'app era in pausa
            if passato > 0, passato < 0.5 {
                var c = conti[dove] ?? (0, 0, 0)
                c.fotogrammi += 1
                c.persi += max(0, Int((passato / atteso).rounded()) - 1)
                c.tempo += passato
                conti[dove] = c
            }
        }
        ultimo = o.timestamp
        if !dita, CACurrentMediaTime() > finoA { o.isPaused = true }
    }

    var rapporto: String {
        var r = "Fluidità (schermo fino a \(UIScreen.main.maximumFramesPerSecond) Hz, risparmio energetico \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "ACCESO: iOS si ferma a 60" : "spento")):\n"
        for (nome, c) in conti.sorted(by: { $0.value.tempo > $1.value.tempo }) where c.tempo > 1 {
            r += "\(nome): \(Int((Double(c.fotogrammi) / c.tempo).rounded())) al secondo, persi \(c.persi) su \(c.fotogrammi + c.persi)\n"
        }
        return r
    }
}

/// Guarda le dita senza mai prendersi un tocco.
private final class SentinellaDita: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var giu = 0

    func prepara() -> SentinellaDita {
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
        return self
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith altro: UIGestureRecognizer) -> Bool { true }
    override func canPrevent(_ altro: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by altro: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) {
        giu += t.count
        Fluidita.s.tocca(true)
    }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { via(t.count) }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { via(t.count) }
    override func reset() {
        super.reset()
        giu = 0
        Fluidita.s.tocca(false)
    }

    private func via(_ n: Int) {
        giu -= n
        guard giu <= 0 else { return }
        Fluidita.s.tocca(false)
        state = .failed
    }
}

/// Quanti fotogrammi al secondo ha fatto davvero questo iPhone, pagina per pagina.
struct VistaFluidita: View {
    @State private var testo = Fluidita.s.rapporto

    var body: some View {
        List {
            Section {
                Button("Copia il rapporto", systemImage: "doc.on.doc") {
                    testo = Fluidita.s.rapporto
                    UIPasteboard.general.string = testo
                }
                Button("Aggiorna", systemImage: "arrow.clockwise") { testo = Fluidita.s.rapporto }
            } footer: {
                Text("Usa Perf un minuto, scorrendo le pagine, poi torna qui.")
            }
            .listRowBackground(Color("Scheda").opacity(0.7))
            Section { Text(testo).font(.subheadline.monospacedDigit()).textSelection(.enabled) }
                .listRowBackground(Color("Scheda").opacity(0.7))
        }
        .scrollContentBackground(.hidden)
        .background { SfondoVivo(colori: [.lilla]) }
        .navigationTitle("Fluidità")
        .toolbarTitleDisplayMode(.inline)
    }
}
