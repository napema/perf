import Charts
import SwiftUI

/// La pagina di un punteggio: quanto è, perché, come va nel tempo.
struct VistaPunteggio: View {
    let punteggio: Punteggio
    @State private var periodo = 30
    private var m: Motore { .s }

    var body: some View {
        let g = m.giornata(m.giorno)
        let v = g?.punteggio(punteggio)
        Pagina(colori: [punteggio.colore(v), punteggio.colore(v).opacity(0.5)]) {
            if let g {
                if punteggio == .stress {
                    Quadrante(valore: v, giudizio: punteggio.giudizio(v))
                } else {
                    testa(g, v)
                    SchedaClaude(pagina: Intelligenza.Pagina(rawValue: punteggio.rawValue) ?? .oggi, giornata: g)
                }
                switch punteggio {
                case .sonno: DettaglioSonno(g: g)
                case .recupero: DettaglioRecupero(g: g)
                case .sforzo: DettaglioSforzo(g: g)
                case .energia: DettaglioEnergia(g: g)
                case .stress: DettaglioStress(g: g)
                }
            }
            Sezione(titolo: "Andamento") {
                Vetro {
                    SceltaPeriodo(giorni: $periodo)
                    GraficoLinea(punti: m.storico.punti(m.storico.serie(punteggio), ultimi: periodo), colore: punteggio.colore, scala: 0...100)
                    if let x = Storico.media(Array(m.storico.serie(punteggio).suffix(periodo))) {
                        Text("Media di \(periodo) giorni: \(Formati.numero(x))").font(.footnote).foregroundStyle(.secondary)
                    }
                }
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
        return Vetro {
            HStack(spacing: 18) {
                Anello(valore: v.map { Double($0) / 100 }, colore: punteggio.colore(v), misura: 118, spessore: 12, fascia: fascia) {
                    VStack(spacing: 0) {
                        Icona3D(oggetto: punteggio.oggetto, misura: 30)
                        Text(Formati.intero(v)).font(.largeTitle.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(punteggio.giudizio(v)).font(.title3.weight(.semibold))
                    switch punteggio {
                    case .sonno: Text(fraseSonno(g)).font(.subheadline)
                    case .recupero: Text(g.motivo).font(.subheadline)
                    case .sforzo: Text(g.consiglioSforzo).font(.subheadline)
                    case .energia: Text("Si carica dormendo e si consuma con movimento e stress.").font(.subheadline)
                    case .stress: EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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
    private var s: Storico { Motore.s.storico }

    var body: some View {
        if let n = g.notte {
            Sezione(titolo: "La notte", nota: "\(Formati.ora(n.inizio)) a \(Formati.ora(n.fine))") {
                Vetro {
                    if n.fasi.count > 1 { Ipnogramma(notte: n) }
                    ForEach(Notte.Fase.Stadio.allCases, id: \.self) { x in
                        let ore = n.ore(x)
                        HStack(spacing: 10) {
                            Circle().fill(x.colore).frame(width: 9, height: 9)
                            Text(x.nome).font(.subheadline)
                            Barra(quota: n.aLetto > 0 ? ore / n.aLetto : 0, colore: x.colore, altezza: 6)
                            Text(Formati.durata(ore)).font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 72, alignment: .trailing)
                        }
                    }
                }
            }
            Vetro {
                HStack {
                    Dato(nome: "Dormite", valore: Formati.durata(n.dormite))
                    Dato(nome: "Efficienza", valore: n.efficienza.map { "\(Formati.numero($0))%" } ?? "-")
                    Dato(nome: "Risvegli", valore: "\(n.risvegli)")
                }
                HStack {
                    Dato(nome: "Servivano", valore: Formati.durata(n.bisogno))
                    Dato(nome: "Debito", valore: Formati.durata(n.debito), colore: (n.debito ?? 0) > 5 ? .arancio : nil)
                    Dato(nome: "Calo battito", valore: n.calo.map { "\(Formati.numero($0))%" } ?? "-")
                }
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
        if let r = g.ritmo {
            Sezione(titolo: "Stanotte") {
                Vetro {
                    HStack {
                        Dato(nome: "A letto entro", valore: Formati.ora(g.aLettoEntro))
                        Dato(nome: "Sonno che serve", valore: Formati.durata(g.bisognoStanotte))
                        Dato(nome: "Sveglia solita", valore: Formati.ora(r.sveglia))
                    }
                }
            }
        }
        Sezione(titolo: "Ore dormite", nota: "ultimi 14 giorni") {
            Vetro { GraficoBarre(punti: s.punti(s.dormite, ultimi: 14), colore: .lilla) }
        }
        Sezione(titolo: "Debito di sonno") {
            Vetro {
                GraficoLinea(punti: s.punti(s.debito, ultimi: 30), colore: .arancio, decimali: 1, unita: "ore", altezza: 130)
                Text("Le ore perse nelle ultime due settimane. Si recupera con qualche notte più lunga, non con una sola.").font(.footnote).foregroundStyle(.secondary)
            }
        }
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
        Vetro {
            HStack {
                Dato(nome: "In allenamento", valore: Formati.durata(g.allenamenti.reduce(0) { $0 + $1.minuti } / 60))
                Dato(nome: "Calorie attive", valore: Metrica.energia.testo(g.valore(.energia)), unita: "kcal")
                Dato(nome: "Passi", valore: Metrica.passi.testo(g.valore(.passi)))
            }
        }
        SchedaCarico()
        if g.zone.reduce(0, +) > 0 { Sezione(titolo: "Zone del battito") { Vetro { ZoneBattito(zone: g.zone) } } }
        if !g.allenamenti.isEmpty {
            Sezione(titolo: "Che cosa ha pesato") {
                Vetro(spazio: 14) { ForEach(g.allenamenti) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conSforzo: true) }.buttonStyle(.plain) } }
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
            Image(systemName: a.simbolo).font(.body.weight(.semibold)).foregroundStyle(Color.arancio)
                .frame(width: 38, height: 38).background(Color.arancio.opacity(0.16), in: .circle)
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
        if let c = g.carica {
            let (da, a) = TintaRiserva.colori(g.energia)
            Sezione(titolo: "Riserva", nota: "ultima carica al \(c.ultima)%") {
                Vetro {
                    BarraRiserva(quota: g.energia.map { Double($0) / 100 }, da: da, a: a, altezza: 44)
                    PilloleRiserva(ricaricato: c.ricaricato, consumato: c.consumato)
                    Text("Verde quanto hai ricaricato da quando sei andato a letto, rosso quanto hai speso.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if g.curvaEnergia.count > 1 {
            Sezione(titolo: "La giornata") { Vetro { GraficoLinea(punti: g.curvaEnergia, colore: .ambra, aOre: true) } }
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
    @State private var periodo = 30
    private var s: Storico { Motore.s.storico }

    var body: some View {
        let serie = s.serie(metrica)
        let ultimo = s.ultimo(metrica)
        let fascia = metrica.somma ? nil : Parametro.fascia(Array(serie.dropLast().suffix(30)), margine: metrica.margine)
        Pagina(colori: [.corallo, .lilla]) {
            Vetro {
                HStack(alignment: .center, spacing: 14) {
                    Icona3D(oggetto: metrica.oggetto, misura: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(metrica.testo(ultimo?.valore)).font(.largeTitle.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                            Text(metrica.unita).foregroundStyle(.secondary)
                        }
                        Text(ultimo.map { Formati.giorno($0.giorno) } ?? "Nessuna misura").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Text(metrica.spiegazione).font(.subheadline)
                if metrica == .vo2, s.vo2Stimato == true {
                    Text("Garmin non lo passa a Salute: qui è una stima, dal passo e dal battito delle tue corse.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let t = Letture.s.misura(metrica, Date()) { FraseClaude(testo: t) }
            Vetro {
                SceltaPeriodo(giorni: $periodo)
                GraficoLinea(punti: s.punti(serie, ultimi: periodo), colore: .corallo, decimali: metrica.decimali, unita: metrica.unita, fascia: fascia, altezza: 200)
            }
            let valori = serie.suffix(periodo).compactMap { $0 }
            if let min = valori.min(), let max = valori.max(), let media = Storico.media(valori) {
                Vetro {
                    HStack {
                        Dato(nome: "Media", valore: metrica.testo(media))
                        Dato(nome: "Minimo", valore: metrica.testo(min))
                        Dato(nome: "Massimo", valore: metrica.testo(max))
                    }
                }
            }
            Domanda(testo: "Come sta andando la mia misura di \(metrica.nome.lowercased())?")
        }
        .navigationTitle(metrica.nome)
        .toolbarTitleDisplayMode(.inline)
    }
}
