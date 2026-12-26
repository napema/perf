import Charts
import SwiftUI

/// La pagina di un punteggio: quanto è, perché, come va nel tempo.
struct VistaPunteggio: View {
    let punteggio: Punteggio
    private var m: Motore { .s }

    var body: some View {
        let g = m.giornata(m.giorno)
        let v = g?.punteggio(punteggio)
        Pagina(colori: [punteggio.colore(v), punteggio.colore(v).opacity(0.5)]) {
            if let g {
                switch punteggio {
                case .stress: Quadrante(valore: v, giudizio: punteggio.giudizio(v))
                case .energia: riserva(g)
                default: testa(g, v)
                }
                if punteggio != .stress { SchedaClaude(pagina: Intelligenza.Pagina(rawValue: punteggio.rawValue) ?? .oggi, giornata: g) }
                switch punteggio {
                case .sonno: DettaglioSonno(g: g)
                case .recupero: DettaglioRecupero(g: g)
                case .sforzo: DettaglioSforzo(g: g)
                case .energia: DettaglioEnergia(g: g)
                case .stress: DettaglioStress(g: g)
                }
            }
            switch punteggio {
            // La banca del sonno ha già la sua scheda più in alto.
            case .sonno: ElencoTrend(voci: Tendenza.sonno.filter { $0 != .banca })
            case .recupero: ElencoTrend(voci: Tendenza.recupero)
            case .sforzo: ElencoTrend(voci: Tendenza.sforzo.filter { $0 != .cardio })
            case .energia, .stress: ElencoTrend(voci: Tendenza.energia)
            }
            Domanda(testo: domanda)
        }
        .navigationTitle(punteggio.nome)
        .navigationSubtitle(Formati.giorno(m.giorno))
        .toolbarTitleDisplayMode(.inline)
    }

    private var domanda: String {
        switch punteggio {
        case .sonno: "Come posso dormire meglio, guardando le ultime due settimane?"
        case .recupero: "Che cosa sta tenendo basso o alto il mio recupero?"
        case .sforzo: "Quanto dovrei allenarmi nei prossimi giorni?"
        case .energia: "Quando avrò più energia oggi e come la uso?"
        case .stress: "Quando sono stato più sotto stress e che cosa posso fare?"
        }
    }

    private func testa(_ g: Giornata, _ v: Int?) -> some View {
        var fascia: ClosedRange<Double>?
        if punteggio == .sforzo, let a = g.obiettivoDa, let b = g.obiettivoA, a < b { fascia = Double(a) / 100...Double(b) / 100 }
        return VStack(spacing: 14) {
            Anello(valore: v.map { Double($0) / 100 }, colore: punteggio.colore(v), misura: 188, spessore: 17, fascia: fascia) {
                VStack(spacing: 1) {
                    Icona3D(oggetto: punteggio.oggetto, misura: 32)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(Formati.intero(v)).font(.system(size: 50, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                        if v != nil { Text("%").font(.title3.weight(.semibold)).foregroundStyle(.secondary) }
                    }
                    Text(punteggio.giudizio(v)).font(.subheadline.weight(.medium)).foregroundStyle(punteggio.colore(v))
                }
            }
            .padding(.top, 8)
            Text(frase(g)).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            HStack(spacing: 12) { ForEach(numeri(g), id: \.nome) { x in NavigationLink { VistaTendenza(x.voce) } label: { riquadro(x) }.buttonStyle(.plain) } }
        }
        .frame(maxWidth: .infinity)
    }

    private struct Numero {
        var nome: String
        var valore: String
        var unita = ""
        var voce: Tendenza
    }

    private func numeri(_ g: Giornata) -> [Numero] {
        switch punteggio {
        case .sonno:
            return [Numero(nome: "Tempo a letto", valore: Formati.durata(g.notte?.aLetto), voce: .efficienza), Numero(nome: "Durata del sonno", valore: Formati.durata(g.notte?.dormite), voce: .durata)]
        case .recupero:
            return [Numero(nome: "HRV", valore: Metrica.hrv.testo(g.valore(.hrv)), unita: g.valore(.hrv) == nil ? "" : "ms", voce: .metrica(.hrv)),
                    Numero(nome: "Battito a riposo", valore: Metrica.riposo.testo(g.valore(.riposo)), unita: "bpm", voce: .metrica(.riposo))]
        default:
            return [Numero(nome: "In allenamento", valore: Formati.durata(g.allenamenti.reduce(0) { $0 + $1.minuti } / 60), voce: .metrica(.esercizio)),
                    Numero(nome: "Energia attiva", valore: Metrica.energia.testo(g.valore(.energia)), unita: "kcal", voce: .metrica(.energia))]
        }
    }

    private func riquadro(_ x: Numero) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(x.valore).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                if !x.unita.isEmpty { Text(x.unita).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            Text(x.nome).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 14).padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .scheda(22, viva: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func riserva(_ g: Giornata) -> some View {
        let c = g.carica
        return VStack(spacing: 14) {
            Batteria(valore: g.energia).padding(.top, 14)
            if let u = g.ultimaCarica {
                Text("Ultima carica al \(Formati.numero(u.valore))% alle \(Formati.ora(u.ora))").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(g.energia == nil ? "Senza la notte la riserva non si può calcolare." : "Si carica dormendo e si consuma con movimento e stress.").font(.subheadline).foregroundStyle(.secondary)
            }
            if let c {
                HStack(spacing: 12) {
                    saldo("+\(c.ricaricato)%", "Carica totale", .verde)
                    saldo("\u{2212}\(c.consumato)%", "Consumo totale", .corallo)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func saldo(_ valore: String, _ nome: String, _ colore: Color) -> some View {
        VStack(spacing: 3) {
            Text(valore).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit().foregroundStyle(colore)
            Text(nome).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .scheda(22)
        .accessibilityElement(children: .combine)
    }

    private func frase(_ g: Giornata) -> String {
        switch punteggio {
        case .sonno: fraseSonno(g)
        case .recupero: g.motivo
        default: g.consiglioSforzo
        }
    }

    private func fraseSonno(_ g: Giornata) -> String {
        guard let n = g.notte else { return "Non vedo la notte. Se hai dormito con l'orologio, apri Garmin Connect per sincronizzarlo." }
        let manca = n.bisogno - n.dormite
        return manca > 0.25 ? "Hai dormito \(Formati.durata(n.dormite)): ne mancano \(Formati.durata(manca))." : "Hai dormito \(Formati.durata(n.dormite)): ti è bastato."
    }
}

/// Porta la domanda nella conversazione.
struct Domanda: View {
    let testo: String
    var body: some View {
        Button {
            tocco()
            Giro.s.apriChat(testo)
        } label: {
            HStack(spacing: 10) {
                Image("soma.mark").foregroundStyle(Color.corallo)
                Text(testo).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(16)
            .contentShape(Rectangle())
            .scheda(viva: true)
        }
        .buttonStyle(.plain)
    }
}

// MARK: Sonno

private struct DettaglioSonno: View {
    let g: Giornata

    var body: some View {
        if let n = g.notte {
            Sezione(titolo: "La notte", nota: "\(Formati.ora(n.inizio)) a \(Formati.ora(n.fine))") {
                Vetro {
                    if n.fasi.count > 1 { Ipnogramma(notte: n) }
                    ForEach(Notte.Fase.Stadio.allCases, id: \.self) { x in
                        let ore = n.ore(x)
                        switch x {
                        case .rem: NavigationLink { VistaTendenza(.rem) } label: { fase(x, ore, n, tocca: true) }.buttonStyle(.plain)
                        case .profondo: NavigationLink { VistaTendenza(.profondo) } label: { fase(x, ore, n, tocca: true) }.buttonStyle(.plain)
                        default: fase(x, ore, n, tocca: false)
                        }
                    }
                }
            }
            Vetro {
                HStack {
                    NavigationLink { VistaTendenza(.efficienza) } label: { Dato(nome: "Efficienza", valore: n.efficienza.map { "\(Formati.numero($0))%" } ?? "-") }
                    Dato(nome: "Risvegli", valore: "\(n.risvegli)")
                    NavigationLink { VistaTendenza(.calo) } label: { Dato(nome: "Calo battito", valore: n.calo.map { "\(Formati.numero($0))%" } ?? "-") }
                }
                .buttonStyle(.plain)
            }
            if !n.parti.isEmpty {
                Sezione(titolo: "Da dove viene il punteggio") {
                    Vetro {
                        ForEach(n.parti) { p in
                            VStack(spacing: 5) {
                                HStack {
                                    Text(p.nome).font(.subheadline)
                                    Spacer()
                                    Text("\(Formati.numero(p.punti)) su \(Formati.numero(p.quota))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                                }
                                Barra(quota: p.quota > 0 ? p.punti / p.quota : 0, colore: .lilla, altezza: 6)
                            }
                        }
                    }
                }
            }
            if n.battito.count > 3 {
                Sezione(titolo: "Battito nel sonno", nota: n.battitoMinimo.map { "minimo \(Formati.numero($0))" }) {
                    Vetro { GraficoLinea(punti: n.battito, colore: .corallo, unita: "bpm", aOre: true, altezza: 140) }
                }
            }
        }
        if g.ritmo != nil { Sezione(titolo: "Stanotte") { Vetro { OrologioNotte(g: g) } } }
        BancaSonno()
    }

    private func fase(_ x: Notte.Fase.Stadio, _ ore: Double, _ n: Notte, tocca: Bool) -> some View {
        HStack(spacing: 10) {
            Circle().fill(x.colore).frame(width: 9, height: 9)
            Text(x.nome).font(.subheadline).frame(width: 74, alignment: .leading)
            Barra(quota: n.aLetto > 0 ? ore / n.aLetto : 0, colore: x.colore, altezza: 6)
            Text(n.aLetto > 0 ? "\(Formati.numero(ore / n.aLetto * 100))%" : "").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 34, alignment: .trailing)
            Text(Formati.durata(ore)).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(width: 72, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary).opacity(tocca ? 1 : 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Quanto sonno devi al corpo, o quanto ne hai da parte.
struct BancaSonno: View {
    var body: some View {
        let voce = Tendenza.banca, s = voce.serie(), u = s.ultimo
        Sezione(titolo: "Banca del sonno", nota: "due settimane") {
            NavigationLink { VistaTendenza(voce) } label: {
                Vetro(spazio: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(u?.valore.map { Formati.durata($0) } ?? "-").font(.system(size: 38, weight: .bold, design: .rounded)).monospacedDigit()
                        Spacer(minLength: 6)
                        if let x = voce.stato(u) { Label(x.testo, systemImage: x.simbolo).font(.subheadline.weight(.semibold)).foregroundStyle(x.colore) }
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    LineaTrend(voce: voce, giorni: Array(s.giorni.suffix(30)), altezza: 92)
                    Text(consiglio(u?.valore)).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func consiglio(_ v: Double?) -> String {
        guard let v else { return "Arriva dopo qualche notte con l'orologio." }
        if v > -0.5 { return v > 0.5 ? "Hai dormito più del necessario: sei coperto." : "Sei in pari: basta dormire quanto ti serve." }
        // Un'ora in più a notte è il massimo che si riesce davvero a tenere.
        let notti = max(2, Int((-v / 0.75).rounded(.up)))
        return notti <= 7 ? "Con 45 minuti in più a notte torni in pari in \(notti) notti." : "È parecchio: 45 minuti in più a notte per due settimane, senza cercare di recuperare tutto insieme."
    }
}

struct Ipnogramma: View {
    let notte: Notte

    var body: some View {
        Chart(notte.fasi) { f in
            RectangleMark(xStart: .value("Inizio", f.inizio), xEnd: .value("Fine", f.fine),
                          yStart: .value("Riga", Double(f.stadio.riga) + 0.12), yEnd: .value("Riga", Double(f.stadio.riga) + 0.88))
                .foregroundStyle(f.stadio.colore)
                .cornerRadius(4)
        }
        .chartYScale(domain: 0...4)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).locale(Formati.it))
            }
        }
        .frame(height: 130)
        .accessibilityLabel("Fasi del sonno")
    }
}

// MARK: Recupero

private struct DettaglioRecupero: View {
    let g: Giornata

    var body: some View {
        if !g.termini.isEmpty {
            Sezione(titolo: "Che cosa lo muove") {
                Vetro(spazio: 14) {
                    ForEach(g.termini) { t in
                        HStack(spacing: 12) {
                            Image(systemName: t.punti >= 0 ? "arrow.up" : "arrow.down").font(.footnote.weight(.bold))
                                .foregroundStyle(t.punti >= 0 ? Color.verde : .arancio).frame(width: 28, height: 28)
                                .background((t.punti >= 0 ? Color.verde : .arancio).opacity(0.16), in: .circle)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.nome).font(.subheadline.weight(.medium))
                                Text(t.dettaglio).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(t.punti >= 0 ? "+" : "")\(Formati.numero(t.punti))").font(.body.weight(.semibold)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("Si parte da 50 e si aggiunge o si toglie.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if !g.parametri.isEmpty {
            Sezione(titolo: "Parametri della notte") {
                Vetro(spazio: 14) {
                    ForEach(g.parametri) { p in NavigationLink(value: p.metrica) { RigaFascia(parametro: p) }.buttonStyle(.plain) }
                    if !g.parametri.contains(where: { $0.metrica == .hrv }) {
                        Text("Manca la HRV: Garmin non la passa a Salute. Se la scrivi tu da Registra entra nel recupero, altrimenti contano battito a riposo e sonno.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

// MARK: Sforzo

private struct DettaglioSforzo: View {
    let g: Giornata

    var body: some View {
        if let a = g.obiettivoDa, let b = g.obiettivoA {
            Sezione(titolo: "Sforzo ottimale", nota: "da \(a) a \(b)%") {
                Vetro {
                    GeometryReader { geo in
                        let l = geo.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.arancio.opacity(0.14))
                            Capsule().fill(Color.verde.opacity(0.35)).frame(width: l * Double(max(1, b - a)) / 100).offset(x: l * Double(a) / 100)
                            Circle().fill(Color.arancio).frame(width: 18, height: 18).offset(x: (l - 18) * Double(g.sforzo ?? 0) / 100)
                        }
                    }
                    .frame(height: 18)
                    Text(g.consiglioSforzo).font(.subheadline)
                    if g.obiettivoStimato { Text("Manca il recupero di oggi: questo obiettivo viene dal carico delle ultime settimane.").font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        SchedaCarico()
        if g.zone.reduce(0, +) > 0 { Sezione(titolo: "Zone del battito") { Vetro { ZoneBattito(zone: g.zone) } } }
        if !g.allenamenti.isEmpty {
            Sezione(titolo: "Che cosa ha pesato") {
                Vetro(spazio: 16) { ForEach(g.allenamenti) { a in NavigationLink(value: a) { RigaAttivita(a: a) }.buttonStyle(.plain) } }
            }
        }
        if g.battito.count > 3 {
            Sezione(titolo: "Battito della giornata") {
                Vetro { GraficoLinea(punti: g.battito, colore: .corallo, unita: "bpm", aOre: true) }
            }
        }
    }
}

struct RigaAllenamento: View {
    let a: Allenamento
    var conData = false
    /// Nella pagina dello sforzo conta quanto ha pesato, non quanto era lungo.
    var conSforzo = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: a.simbolo).font(.body.weight(.semibold)).foregroundStyle(a.tinta)
                .frame(width: 38, height: 38).background(a.tinta.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.nome).font(.subheadline.weight(.semibold))
                Text(conData ? "\(Formati.giorno(a.inizio)), \(Formati.ora(a.inizio))" : "\(Formati.ora(a.inizio)), \(a.fonte)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(conSforzo ? "+\(Carico.sforzo(a.carico, forma: Carico.quadro(Motore.s.storico.carico).formaOggi))%" : a.km.map { "\(Formati.numero($0, decimali: 2)) km" } ?? Formati.durata(a.minuti / 60)).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(conSforzo ? Formati.durata(a.minuti / 60) : a.passo ?? a.fc.map { "\(Formati.numero($0)) bpm" } ?? "").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: Energia e respiro

private struct DettaglioEnergia: View {
    let g: Giornata

    var body: some View {
        if g.curvaEnergia.count > 1 {
            Sezione(titolo: "La giornata") { Vetro { GraficoRiserva(g: g) } }
            consumo
        }
        if let r = g.ritmo {
            Sezione(titolo: "I momenti giusti", nota: "dal tuo ritmo") {
                Vetro {
                    HStack {
                        Dato(nome: "Più lucido", valore: Formati.ora(r.picco))
                        Dato(nome: "Per allenarti", valore: r.allenamentoDa == nil ? "-" : "\(Formati.ora(r.allenamentoDa))")
                        Dato(nome: "Ultimo caffè", valore: Formati.ora(r.ultimoCaffe))
                    }
                }
            }
        }
    }

    /// Che cosa ha dato e che cosa ha tolto energia, dal più recente.
    private var consumo: some View {
        func cambio(_ da: Date, _ a: Date) -> Double? { g.energia(alle: da).flatMap { x in g.energia(alle: a).map { $0 - x } } }
        func testo(_ v: Double?) -> String? { v.map { "\($0 < -0.5 ? "\u{2212}" : $0 > 0.5 ? "+" : "")\(Formati.numero(abs($0)))%" } }
        let attivita = g.allenamenti.map { ($0, cambio($0.inizio, $0.fine)) }
        let notte = g.notte.flatMap { cambio($0.inizio, $0.fine) }
        let ora = g.curvaEnergia.last?.ora ?? Date()
        // Quello che resta è la giornata normale: stare in piedi, lavorare, lo stress.
        let resto = g.notte.flatMap { cambio($0.fine, ora) }.map { $0 - attivita.compactMap(\.1).reduce(0, +) }
        return Sezione(titolo: "Consumo di energia") {
            Vetro(spazio: 16) {
                ForEach(attivita.reversed(), id: \.0.id) { a, d in
                    NavigationLink(value: a) { RigaAttivita(a: a, coda: testo(d), tintaCoda: (d ?? 0) < 0 ? .corallo : .verde) }.buttonStyle(.plain)
                }
                if let resto { voce("figure.stand", .azzurro, "Resto della giornata", "Movimento leggero e stress", testo(resto), resto) }
                if let n = g.notte { voce("moon.zzz.fill", .lilla, "Sonno", "\(Formati.durata(n.dormite)), \(Formati.ora(n.inizio)) a \(Formati.ora(n.fine))", testo(notte), notte ?? 0) }
            }
        }
    }

    private func voce(_ simbolo: String, _ colore: Color, _ nome: String, _ sotto: String, _ coda: String?, _ d: Double) -> some View {
        HStack(spacing: 12) {
            Image(systemName: simbolo).font(.body.weight(.semibold)).foregroundStyle(colore).frame(width: 42, height: 42).background(colore.opacity(0.17), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(nome).font(.subheadline.weight(.semibold))
                Text(sotto).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if let coda { Text(coda).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(d < 0 ? Color.corallo : .verde) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Quattro secondi dentro, sei fuori.
struct Respiro: View {
    @State private var attivo = false
    @State private var dentro = false
    @Environment(\.accessibilityReduceMotion) private var fermo

    var body: some View {
        HStack(spacing: 18) {
            Circle().fill(Color.azzurro.gradient).frame(width: 64, height: 64)
                .scaleEffect(fermo ? 0.8 : attivo ? (dentro ? 1 : 0.5) : 0.6)
                .animation(.easeInOut(duration: dentro ? 4 : 6), value: dentro)
                .frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 8) {
                Text(attivo ? (dentro ? "Inspira" : "Espira piano") : "Due minuti di respiro lento").font(.headline).contentTransition(.opacity)
                Button(attivo ? "Ferma" : "Inizia") {
                    tocco()
                    attivo.toggle()
                }
                .buttonStyle(.glass)
            }
        }
        .task(id: attivo) {
            guard attivo else { dentro = false; return }
            for _ in 0..<12 {
                dentro = true
                tocco()
                try? await Task.sleep(for: .seconds(4))
                if Task.isCancelled { return }
                dentro = false
                try? await Task.sleep(for: .seconds(6))
                if Task.isCancelled { return }
            }
            toccoRiuscito()
            attivo = false
        }
    }
}

// MARK: Una misura

struct VistaMetrica: View {
    let metrica: Metrica
    var body: some View { VistaTendenza(.metrica(metrica)) }
}
