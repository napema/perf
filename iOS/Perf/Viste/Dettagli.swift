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
                testa(g, v)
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
        Vetro(tinta: punteggio.colore(v)) {
            HStack(spacing: 18) {
                Anello(valore: v.map { Double($0) / 100 }, colore: punteggio.colore(v), misura: 118, spessore: 12) {
                    VStack(spacing: 0) {
                        Icona3D(oggetto: punteggio.oggetto, misura: 30)
                        Text(Formati.intero(v)).font(.largeTitle.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(punteggio.giudizio(v)).font(.title3.weight(.semibold))
                    switch punteggio {
                    case .sonno: Consiglio(pagina: .sonno, giornata: g, riserva: fraseSonno(g))
                    case .recupero: Consiglio(pagina: .recupero, giornata: g, riserva: g.motivo)
                    case .sforzo: Consiglio(pagina: .sforzo, giornata: g, riserva: g.consiglioSforzo)
                    case .energia: Text("Si carica dormendo e si consuma con movimento e stress.").font(.subheadline)
                    case .stress: Text("Quanto il cuore lavora più del necessario mentre sei fermo. Sonno e allenamenti non contano.").font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func fraseSonno(_ g: Giornata) -> String {
        guard let n = g.notte else { return "Non vedo la notte. Se hai dormito con il bracciale, apri Google Health per sincronizzarlo." }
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
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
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
                Vetro(tinta: .lilla) {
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
                        Text("La HRV non arriva: Google Health non la passa a Salute. Il recupero per ora usa battito a riposo e sonno.").font(.caption).foregroundStyle(.secondary)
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
            Sezione(titolo: "Obiettivo di oggi", nota: "da \(a) a \(b)") {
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
                }
            }
        }
        if g.zone.reduce(0, +) > 0 { Sezione(titolo: "Zone del battito") { Vetro { ZoneBattito(zone: g.zone) } } }
        if !g.allenamenti.isEmpty {
            Sezione(titolo: "Allenamenti") {
                Vetro(spazio: 14) { ForEach(g.allenamenti) { a in NavigationLink(value: a) { RigaAllenamento(a: a) }.buttonStyle(.plain) } }
            }
        }
        if g.battito.count > 3 {
            Sezione(titolo: "Battito della giornata") {
                Vetro { GraficoLinea(punti: g.battito, colore: .corallo, unita: "bpm", aOre: true) }
            }
        }
    }
}

struct ZoneBattito: View {
    let zone: [Double]
    private let nomi = ["Riposo", "Zona 1, molto facile", "Zona 2, facile", "Zona 3, medio", "Zona 4, duro", "Zona 5, massimo"]
    private let colori: [Color] = [.secondary, .azzurro, .verde, .ambra, .arancio, .corallo]

    var body: some View {
        // Il riposo riempie sempre la giornata: si guarda da uno in su.
        let massimo = max(1, zone.dropFirst().max() ?? 1)
        ForEach(Array(zone.indices.dropFirst().reversed()), id: \.self) { i in
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(nomi[i]).font(.subheadline)
                    Barra(quota: zone[i] / massimo, colore: colori[i], altezza: 6)
                }
                Text(Formati.durata(zone[i] / 3600)).font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 72, alignment: .trailing)
            }
        }
    }
}

struct RigaAllenamento: View {
    let a: Allenamento
    var conData = false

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
                Text(a.km.map { "\(Formati.numero($0, decimali: 2)) km" } ?? Formati.durata(a.minuti / 60)).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(a.passo ?? a.fc.map { "\(Formati.numero($0)) bpm" } ?? "").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct VistaAllenamento: View {
    let a: Allenamento
    @State private var battito: [Punto] = []
    @State private var zone: [Double] = []

    var body: some View {
        Pagina(colori: [.arancio, .corallo]) {
            Vetro(tinta: .arancio) {
                HStack {
                    Dato(nome: "Durata", valore: Formati.durata(a.minuti / 60))
                    if let km = a.km { Dato(nome: "Distanza", valore: Formati.numero(km, decimali: 2), unita: "km") }
                    if let p = a.passo { Dato(nome: "Passo", valore: p.replacingOccurrences(of: " /km", with: ""), unita: "/km") }
                }
                HStack {
                    Dato(nome: "Battito medio", valore: a.fc.map { Formati.numero($0) } ?? "-", unita: "bpm")
                    Dato(nome: "Battito massimo", valore: a.fcMax.map { Formati.numero($0) } ?? "-", unita: "bpm")
                    Dato(nome: "Calorie", valore: a.kcal.map { Formati.numero($0) } ?? "-", unita: "kcal")
                }
                HStack {
                    Dato(nome: "Carico", valore: Formati.numero(a.carico))
                    Dato(nome: "Registrato da", valore: a.fonte)
                }
            }
            if battito.count > 2 {
                Sezione(titolo: "Battito") { Vetro { GraficoLinea(punti: battito, colore: .corallo, unita: "bpm", aOre: true) } }
                Sezione(titolo: "Zone") { Vetro { ZoneBattito(zone: zone) } }
            }
            Domanda(testo: "Com'è andata la mia ultima seduta di \(a.nome.lowercased()) rispetto alle altre?")
        }
        .navigationTitle(a.nome)
        .navigationSubtitle("\(Formati.giorno(a.inizio)), \(Formati.ora(a.inizio))")
        .toolbarTitleDisplayMode(.inline)
        .task {
            let letti = await Salute.campioni(.battito, da: a.inizio, a: a.fine)
            battito = Motore.sfoltisci(letti, minuti: a.minuti > 90 ? 2 : 0.5)
            zone = Motore.zone(letti, fcMassima: Preferenze.fcMassima(eta: Motore.s.storico.eta))
        }
    }
}

// MARK: Energia e stress

private struct DettaglioEnergia: View {
    let g: Giornata

    var body: some View {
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

private struct DettaglioStress: View {
    let g: Giornata

    var body: some View {
        if g.curvaStress.count > 1 {
            let alto = g.curvaStress.filter { $0.valore >= 60 }.count, medio = g.curvaStress.filter { $0.valore >= 30 && $0.valore < 60 }.count
            Sezione(titolo: "La giornata") {
                Vetro {
                    GraficoLinea(punti: g.curvaStress, colore: .azzurro, scala: 0...100, aOre: true)
                    HStack {
                        Dato(nome: "Alto", valore: Formati.durata(Double(alto) / 2))
                        Dato(nome: "Medio", valore: Formati.durata(Double(medio) / 2))
                        Dato(nome: "Calmo", valore: Formati.durata(Double(g.curvaStress.count - alto - medio) / 2))
                    }
                }
            }
        }
        Sezione(titolo: "Calmati adesso") { Vetro { Respiro() } }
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
            }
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
