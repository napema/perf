import LifeModuli
import SwiftUI

struct VistaOggi: View {
    @AppStorage("perf.hrvRimandata") private var hrvRimandata = false
    private var m: Motore { .s }

    private var colori: [Color] {
        guard let g = m.giornata(m.giorno) else { return [.lilla, .corallo] }
        return [Punteggio.recupero.colore(g.recupero), .lilla, .arancio]
    }

    var body: some View {
        Pagina(colori: colori) {
            if let o = m.orologio, o.fermo, Calendar.current.isDateInToday(m.giorno) { AvvisoOrologio(orologio: o) }
            if Rete.s.daRifare { AvvisoAccesso() }
            if Google.s.daRifare { AvvisoGoogle() }
            if let b = Bracciale.s.batteria ?? Google.s.dati.dispositivo?.batteria, b <= 20 {
                NavigationLink { PaginaFonti() } label: {
                    Vetro {
                        HStack {
                            Label("Batteria Fitbit al \(b)%", systemImage: "battery.25percent").font(.subheadline.weight(.semibold)).foregroundStyle(Color.arancio)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if let bpm = Bracciale.s.battito {
                NavigationLink { PaginaFonti() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill").foregroundStyle(Color.verde)
                        Text("\(bpm) bpm in diretta").font(.subheadline.weight(.semibold)).monospacedDigit()
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .scheda(viva: true)
                }
                .buttonStyle(.plain)
            }
            if m.orologio?.app == AppOrologio.google.rawValue, !Google.s.collegato, !hrvRimandata { InvitoFitbit(rimandata: $hrvRimandata) }
            if let g = m.giornata(m.giorno), !g.vuota {
                Corpo(g: g)
            } else if m.giorno > Date() {
                GiornoFuturo(giorno: m.giorno)
            } else {
                Attesa()
                // Gli impegni non dipendono dall'orologio.
                if m.stato == .pronto { GiornoFuturo(giorno: m.giorno) }
            }
        }
        .refreshable { await m.aggiorna(subito: true) }
        .navigationTitle(Formati.giorno(m.giorno))
        .toolbarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { TitoloGiorno() }.sharedBackgroundVisibility(.hidden)
            if !Calendar.current.isDateInToday(m.giorno) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Oggi") { tocco(); withAnimation(.snappy) { m.giorno = Calendar.current.startOfDay(for: Date()) } }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { VistaImpostazioni() } label: { Image(systemName: "person.crop.circle") }
                    .accessibilityLabel("Profilo e impostazioni")
            }
        }
        // Un avviso può aprire una misura mentre se ne guarda un'altra: senza identità resterebbe la prima.
        .navigationDestination(for: Punteggio.self) { VistaPunteggio(punteggio: $0).id($0) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0).id($0) }
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0).id($0.id) }
        .task(id: m.giorno) { await m.carica(m.giorno) }
    }
}

/// Un giorno che deve ancora venire: gli impegni.
private struct GiornoFuturo: View {
    let giorno: Date

    var body: some View {
        let voci = LifeDati.s.del(giorno)
        Sezione(titolo: "In programma", nota: Rete.s.connesso ? nil : "Life non è collegata") {
            Elenco(rientro: 68) {
                if voci.isEmpty { Text("Niente in programma.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(voci) { v in
                    if v.tipo == .allenamento, Moduli.s.pronti {
                        Button { tocco(); Regia.s.dettaglio(v.id.hasPrefix("seduta|") ? String(v.id.dropFirst(7)) : v.id) } label: { riga(v, freccia: true) }
                    } else { riga(v, freccia: false) }
                }
            }
        }
    }

    private func riga(_ v: Impegno, freccia: Bool) -> some View {
        HStack(spacing: 12) {
            Text(v.tuttoIlGiorno ? "Giorno" : Formati.ora(v.inizio)).font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(v.titolo).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                if let d = v.dettaglio, !d.isEmpty { Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if freccia { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .contentShape(Rectangle())
    }
}

private struct Attesa: View {
    private var m: Motore { .s }

    var body: some View {
        Vetro {
            switch m.stato {
            case .legge:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Leggo i dati di Salute.").font(.subheadline)
                }
            case .vuoto:
                Intestazione(oggetto: .cuore, titolo: "Salute non mi dà dati")
                Text("Controlla due cose:\n1. Apri \(Preferenze.appOrologio), cerca Apple Salute tra le app collegate, e attivala.\n2. In Impostazioni, Salute, Accesso dati e dispositivi, Perf, attiva tutto.")
                    .font(.subheadline)
                PulsantePieno(testo: "Riprova", simbolo: "arrow.clockwise") { Task { await m.aggiorna(subito: true, tutto: true) } }
            default:
                Text("Per questo giorno non c'è nessun dato.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Si chiede una volta sola, e solo dopo che ci sono dei numeri da mandare.
private struct InvitoAvvisi: View {
    @Binding var chiesti: Bool

    var body: some View {
        Vetro(spazio: 10) {
            Label("Vuoi gli avvisi?", systemImage: "bell.badge").font(.subheadline.weight(.semibold))
            HStack {
                Button("Attiva") { scegli(true) }.buttonStyle(.glassProminent)
                Button("No, grazie") { scegli(false) }.buttonStyle(.glass)
            }
            .font(.subheadline)
        }
    }

    private func scegli(_ si: Bool) {
        tocco()
        Task {
            _ = await Avvisi.accendi(si)
            withAnimation { chiesti = true }
        }
    }
}

private struct Corpo: View {
    let g: Giornata
    @State private var avvisiChiesti = Avvisi.chiesti
    @State private var modifica = false
    private var ordine: OrdineOggi { .s }

    var body: some View {
        Anelli(g: g)
        if Calendar.current.isDateInToday(g.giorno), !avvisiChiesti { InvitoAvvisi(chiesti: $avvisiChiesti) }
        ForEach(ordine.visibili) { pezzo($0) }
        VStack(spacing: 12) {
            if ordine.nascosti.contains(.abitudini) {
                Button { tocco(); Giro.s.apriDiario() } label: { porta("Diario", "book") }
            }
            NavigationLink { TutteLeMisure() } label: { porta("Tutte le categorie", "square.grid.2x2") }
            Button { tocco(); modifica = true } label: { porta("Modifica Oggi", "slider.horizontal.3") }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $modifica) { ModificaOggi() }
    }

    @ViewBuilder private func pezzo(_ p: OrdineOggi.Pezzo) -> some View {
        let oggi = Calendar.current.isDateInToday(g.giorno)
        switch p {
        case .energia:
            HStack(spacing: 12) {
                NavigationLink(value: Punteggio.energia) { Mezza(p: .energia, v: g.energia, punti: g.curvaEnergia) }
                NavigationLink(value: Punteggio.stress) { Mezza(p: .stress, v: g.stress, punti: g.curvaStress) }
            }
            .buttonStyle(.plain)
        case .abitudini: SchedaAbitudini(giorno: g.giorno)
        case .stasera: if oggi, g.ritmo != nil { Stasera(g: g) }
        case .monitor: Monitor(g: g)
        case .carico: if oggi { Sezione(titolo: "Carico") { SchedaCarico() } }
        case .sequenza: Linea(g: g)
        case .movimento:
            Sezione(titolo: "Movimento") {
                Vetro {
                    HStack {
                        ForEach([Metrica.passi, .energia, .distanza]) { x in
                            NavigationLink(value: x) { Dato(nome: x.nome, valore: x.testo(g.valore(x)), unita: x == .passi ? "" : x.unita) }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

/// Che cosa si vede in Oggi e in che ordine.
@MainActor
@Observable
final class OrdineOggi {
    static let s = OrdineOggi()

    enum Pezzo: String, CaseIterable, Identifiable {
        case energia, abitudini, stasera, monitor, carico, sequenza, movimento
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .energia: "Energia e stress"
            case .abitudini: "Abitudini ed effetti"
            case .stasera: "Per dormire bene stanotte"
            case .monitor: "Monitor della salute"
            case .carico: "Carico"
            case .sequenza: "Giornata"
            case .movimento: "Movimento"
            }
        }
    }

    var ordine: [Pezzo] { didSet { salva() } }
    var nascosti: Set<Pezzo> { didSet { salva() } }
    var visibili: [Pezzo] { ordine.filter { !nascosti.contains($0) } }

    private init() {
        let d = UserDefaults.standard
        let letti = (d.stringArray(forKey: "perf.oggi.ordine") ?? []).compactMap(Pezzo.init)
        if letti.isEmpty {
            ordine = Pezzo.allCases
        } else {
            var completo = letti
            for p in Pezzo.allCases where !completo.contains(p) {
                if p == .abitudini, let i = completo.firstIndex(of: .energia) {
                    completo.insert(p, at: i + 1)
                } else {
                    completo.append(p)
                }
            }
            ordine = completo
        }
        nascosti = Set((d.stringArray(forKey: "perf.oggi.nascosti") ?? []).compactMap(Pezzo.init))
    }

    private func salva() {
        UserDefaults.standard.set(ordine.map(\.rawValue), forKey: "perf.oggi.ordine")
        UserDefaults.standard.set(nascosti.map(\.rawValue), forKey: "perf.oggi.nascosti")
    }
}

private struct ModificaOggi: View {
    @Bindable private var o = OrdineOggi.s
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(o.ordine) { p in
                        Toggle(p.nome, isOn: Binding(get: { !o.nascosti.contains(p) }, set: { si in if si { o.nascosti.remove(p) } else { o.nascosti.insert(p) } }))
                    }
                    .onMove { da, a in o.ordine.move(fromOffsets: da, toOffset: a) }
                } footer: { Text("Trascina per cambiare l'ordine, spegni quello che non guardi mai.") }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Modifica Oggi")
            .toolbarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto", systemImage: "checkmark") { chiudi() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private func porta(_ nome: String, _ simbolo: String) -> some View {
    HStack {
        Label(nome, systemImage: simbolo).font(.subheadline.weight(.semibold))
        Spacer()
        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
    }
    .padding(16)
    .contentShape(Rectangle())
    .scheda(viva: true)
}

/// Le abitudini e i loro effetti più evidenti, subito in Home.
private struct SchedaAbitudini: View {
    let giorno: Date

    var body: some View {
        let tutti = Diario.s.effetti(Motore.s.storico)
        let pronti = tutti.filter(\.pronto)
        let chiari = pronti.filter(\.chiaro)
        let incerti = pronti.filter { !$0.chiaro }
        let inArrivo = tutti.filter { !$0.pronto && $0.si + $0.no > 0 }.sorted { min($0.si, 5) + min($0.no, 5) > min($1.si, 5) + min($1.no, 5) }
        let segnate = Diario.s.segnate(giorno)
        let oggi = Calendar.current.isDateInToday(giorno)
        let nota = chiari.isEmpty ? nil : chiari.count == 1 ? "1 effetto chiaro" : "\(chiari.count) effetti chiari"

        Sezione(titolo: "Abitudini ed effetti", nota: nota) {
            Vetro(spazio: 14) {
                Button {
                    tocco()
                    Giro.s.apriDiario(effetti: true)
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Intestazione(
                            oggetto: .natura,
                            titolo: !chiari.isEmpty ? "Che cosa sposta i tuoi dati" : !incerti.isEmpty ? "Effetti ancora incerti" : "Effetti in arrivo",
                            freccia: true
                        )
                        if !chiari.isEmpty {
                            ForEach(chiari.prefix(3)) { rigaChiara($0) }
                        } else if !incerti.isEmpty {
                            ForEach(incerti.prefix(2)) { rigaIncerta($0) }
                            Text("Gli scarti finora possono essere un caso.").font(.caption).foregroundStyle(.secondary)
                        } else if !inArrivo.isEmpty {
                            ForEach(inArrivo.prefix(2)) { rigaArrivo($0) }
                        } else {
                            Text("Segna le tue abitudini ogni giorno per vedere come spostano recupero, sonno, HRV e battito.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().opacity(0.45)

                HStack(spacing: 10) {
                    Text(oggi ? (segnate == 0 ? "Oggi non hai segnato nulla" : segnate == 1 ? "Oggi: 1 abitudine segnata" : "Oggi: \(segnate) abitudini segnate") : "Segnate: \(segnate)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    Button {
                        tocco()
                        Giro.s.apriDiario(effetti: false)
                    } label: {
                        Label(oggi ? (segnate == 0 ? "Segna oggi" : "Segna") : "Apri", systemImage: "checklist")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.verde)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color.verde.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func rigaChiara(_ e: Effetto) -> some View {
        let p = e.principale
        let tinta = p.map { colore($0) } ?? Color.verde
        return HStack(spacing: 10) {
            Image(systemName: e.simbolo).font(.caption.weight(.semibold)).foregroundStyle(tinta)
                .frame(width: 30, height: 30).background(tinta.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.nome).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(e.si) sì, \(e.no) no").font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 6)
            if let p { pillola(p, tinta: tinta) }
        }
    }

    private func rigaIncerta(_ e: Effetto) -> some View {
        HStack(spacing: 10) {
            Image(systemName: e.simbolo).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .frame(width: 30, height: 30).background(Color.primary.opacity(0.08), in: .circle)
            Text(e.nome).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 6)
            if let p = e.principale { pillola(p, tinta: .secondary) }
        }
    }

    private func rigaArrivo(_ e: Effetto) -> some View {
        let si = min(e.si, Effetto.minimo), no = min(e.no, Effetto.minimo)
        let frazione = Double(si + no) / Double(Effetto.minimo * 2)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(e.nome, systemImage: e.simbolo).font(.subheadline).lineLimit(1)
                Spacer(minLength: 6)
                Text("\(si)/5 sì, \(no)/5 no").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule().fill(Color.verde.opacity(0.85)).frame(width: max(4, g.size.width * frazione))
                }
            }
            .frame(height: 5)
        }
    }

    private func colore(_ s: Effetto.Segnale) -> Color {
        let v = s.scarto.valore
        guard s.scarto.chiaro, abs(v) >= s.sogliaPiccolo else { return .secondary }
        let buono = s.meglioSu ? (v > 0) : (v < 0)
        return buono ? .verde : .arancio
    }

    private func pillola(_ s: Effetto.Segnale, tinta: Color) -> some View {
        let v = s.scarto.valore
        let icona = !s.scarto.chiaro ? "plusminus" : abs(v) < s.sogliaPiccolo ? "equal" : v > 0 ? "arrow.up.right" : "arrow.down.right"
        let dec = s.meglioSu ? 0 : 1
        return HStack(spacing: 4) {
            Image(systemName: icona).font(.caption2.weight(.bold))
            Text("\(s.nome) \(v > 0 ? "+" : "")\(Formati.numero(v, decimali: dec))\(s.unita)").font(.caption.weight(.semibold)).monospacedDigit()
        }
        .foregroundStyle(tinta)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tinta.opacity(0.14), in: .capsule)
        .lineLimit(1)
    }
}

/// Il monitor della salute: ogni misura della notte contro la sua norma.
private struct Monitor: View {
    let g: Giornata

    var body: some View {
        let s = Motore.s.storico
        // Le ore dormite si confrontano come le altre misure.
        let fine = s.indice(g.giorno) ?? s.dormite.count
        let fascia = Parametro.fascia(Array(s.dormite.prefix(fine).suffix(30)), margine: 0.5)
        let sonno = Parametro(metrica: .esercizio, valore: g.notte?.dormite, basso: fascia?.0, alto: fascia?.1)
        let letti = ([sonno] + g.parametri).compactMap(\.posizione)
        Sezione(titolo: "Monitor della salute", nota: letti.isEmpty ? nil : "\(letti.filter { $0 == .dentro }.count) su \(letti.count) in norma") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                NavigationLink(value: Punteggio.sonno) {
                    SchedaMonitor(nome: "Sonno", oggetto: .sonno, valore: g.notte.map { Formati.durata($0.dormite) }, norma: Norma(sonno.valore, fascia), su: true, frazione: sonno.frazione)
                }
                ForEach(g.parametri) { p in
                    NavigationLink(value: p.metrica) {
                        SchedaMonitor(nome: p.metrica == .riposo ? "A riposo" : p.metrica == .polso ? "Temp. polso" : p.metrica == .temperatura ? "Temperatura" : p.metrica.nome, oggetto: p.metrica.oggetto,
                                      valore: p.valore.map { p.metrica.testo($0) }, unita: p.metrica.unita,
                                      norma: Norma(p.valore, p.basso.flatMap { b in p.alto.map { (b, $0) } }), su: p.metrica.megliosu, frazione: p.frazione)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// I tre anelli: si tocca per aprire, si scorre di lato per cambiare giorno.
private struct Anelli: View {
    let g: Giornata

    var body: some View {
        Vetro(spazio: 16) {
            HStack(alignment: .top) {
                anello(.sforzo)
                Spacer(minLength: 4)
                anello(.recupero)
                Spacer(minLength: 4)
                anello(.sonno)
            }
            Divider().opacity(0.5)
            if Calendar.current.isDateInToday(g.giorno) { Adesso(g: g) } else { LineaClaude(giornata: g) }
            if g.inTaratura { Text("In taratura: \(g.notti) notti su \(Giornata.nottiPerTarare)").font(.caption).foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { d in
            guard abs(d.translation.width) > 60, abs(d.translation.width) > abs(d.translation.height) * 1.8 else { return }
            sposta(d.translation.width > 0 ? -1 : 1)
        })
    }

    private func sposta(_ n: Int) {
        let c = Calendar.current
        guard let nuovo = c.date(byAdding: .day, value: n, to: g.giorno), nuovo <= Date(), Motore.s.storico.indice(nuovo) != nil else { return }
        tocco()
        withAnimation { Motore.s.giorno = c.startOfDay(for: nuovo) }
    }

    private func anello(_ p: Punteggio) -> some View {
        let v = g.punteggio(p)
        var fascia: ClosedRange<Double>?
        if p == .sforzo, let a = g.obiettivoDa, let b = g.obiettivoA, a < b { fascia = Double(a) / 100...Double(b) / 100 }
        return NavigationLink(value: p) {
            VStack(spacing: 9) {
                Anello(valore: v.map { Double($0) / 100 }, colore: p.colore(v), fascia: fascia) {
                    VStack(spacing: 0) {
                        Icona3D(oggetto: p.oggetto, misura: 24)
                        Text(Formati.intero(v)).font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit().contentTransition(.numericText())
                    }
                }
                VStack(spacing: 1) {
                    Text(p.nome).font(.subheadline.weight(.semibold))
                    Text(p.giudizio(v)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.nome) \(Formati.intero(v)) su 100, \(p.giudizio(v))")
        .accessibilityAddTraits(.isButton)
    }
}

private struct Mezza: View {
    let p: Punteggio
    let v: Int?
    let punti: [Punto]

    var body: some View {
        Vetro(spazio: 8) {
            Intestazione(oggetto: p.oggetto, titolo: p.nome, freccia: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Formati.intero(v)).font(.title.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                Text(p.giudizio(v)).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            if punti.count > 1 { Lineetta(punti: punti, colore: p.colore) } else { Color.clear.frame(height: 44) }
        }
        .contentShape(Rectangle())
    }
}

private struct Stasera: View {
    let g: Giornata

    var body: some View {
        Vetro {
            Intestazione(oggetto: .sonno, titolo: "Per dormire bene stanotte")
            HStack {
                Dato(nome: "A letto entro", valore: Formati.ora(g.aLettoEntro))
                Dato(nome: "Ti servono", valore: Formati.durata(g.bisognoStanotte))
                Dato(nome: "Ultimo caffè", valore: Formati.ora(g.ritmo?.ultimoCaffe))
            }
        }
    }
}

/// La giornata in ordine: sonno, allenamenti fatti, impegni di Life.
private struct Linea: View {
    let g: Giornata
    @State private var tutto = false

    private struct Voce: Identifiable {
        var id: String
        var ora: Date?
        var titolo: String
        var sotto: String
        var simbolo: String
        var colore: Color
        var fatto: Bool
        var allenamento: Allenamento?
        var daFare = false
        var quando: Date { ora ?? .distantPast }
    }

    private var voci: [Voce] {
        var v: [Voce] = []
        if let n = g.notte {
            v.append(Voce(id: "notte", ora: n.fine, titolo: "Sonno", sotto: "\(Formati.durata(n.dormite))\(g.sonno.map { ", punteggio \($0)" } ?? "")", simbolo: "moon.zzz.fill", colore: .lilla, fatto: true))
        }
        v += g.allenamenti.map { a in
            let pezzi = ["sforzo \(a.sforzo)%", a.km.map { "\(Formati.numero($0, decimali: 1)) km" }, a.kcal.map { "\(Formati.numero($0)) kcal" }].compactMap { $0 }
            return Voce(id: a.id, ora: a.inizio, titolo: a.nome, sotto: pezzi.joined(separator: ", "), simbolo: a.simbolo, colore: a.tinta, fatto: true, allenamento: a)
        }
        let adesso = Date()
        v += LifeDati.s.del(g.giorno).map { i in
            let passato = (i.fine ?? i.inizio) < adesso && !i.tuttoIlGiorno
            return Voce(id: i.id, ora: i.tuttoIlGiorno ? nil : i.inizio, titolo: i.titolo, sotto: i.dettaglio ?? (i.tipo == .compito ? "Da fare" : ""),
                        simbolo: i.tipo == .allenamento ? "figure.run" : i.tipo == .compito ? "checklist" : "calendar",
                        colore: i.tipo == .allenamento ? .arancio : .azzurro, fatto: i.fatto || passato, daFare: i.tipo == .allenamento && !i.fatto)
        }
        return v.sorted { $0.quando < $1.quando }
    }

    var body: some View {
        let lista = voci
        // Come in Bevel: gli ultimi due fatti e quello che viene.
        let fatte = lista.filter(\.fatto), prossime = lista.filter { !$0.fatto }
        let mostrate = tutto ? lista : Array(fatte.suffix(2)) + Array(prossime.prefix(2))
        Sezione(titolo: "Giornata", nota: lista.count == 1 ? "1 evento" : lista.isEmpty ? nil : "\(lista.count) eventi") {
            Elenco(rientro: 110) {
                if lista.isEmpty { Text(Rete.s.connesso ? "Niente in programma." : "Ancora niente per oggi.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(mostrate) { v in
                    if let a = v.allenamento {
                        NavigationLink(value: a) { riga(v) }.buttonStyle(.plain)
                    } else if v.id == "notte" {
                        NavigationLink(value: Punteggio.sonno) { riga(v) }.buttonStyle(.plain)
                    } else if v.daFare, Calendar.current.isDateInToday(g.giorno) {
                        Button {
                            tocco()
                            // La scheda della seduta si apre qui, senza cambiare pagina.
                            if Moduli.s.pronti, v.id.hasPrefix("seduta|") { Regia.s.dettaglio(String(v.id.dropFirst(7))) } else { Giro.s.scheda = .fitness }
                        } label: { riga(v) }
                            .buttonStyle(.plain)
                    } else { riga(v) }
                }
                if lista.count > mostrate.count || tutto && lista.count > 5 {
                    Button(tutto ? "Mostra meno" : "Mostra tutto (\(lista.count))") { withAnimation { tutto.toggle() } }.font(.footnote.weight(.semibold)).foregroundStyle(Color.corallo)
                }
                if !Rete.s.connesso {
                    NavigationLink { Accesso() } label: {
                        Label("Collega Life per gli impegni", systemImage: "link").font(.footnote)
                    }
                }
            }
        }
    }

    private func riga(_ v: Voce) -> some View {
        HStack(spacing: 12) {
            Text(v.ora.map { Formati.ora($0) } ?? "Giorno").font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
            Image(systemName: v.simbolo).font(.footnote.weight(.semibold)).foregroundStyle(v.colore)
                .frame(width: 30, height: 30).background(v.colore.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(v.titolo).font(.subheadline.weight(.medium)).lineLimit(2)
                if !v.sotto.isEmpty { Text(v.sotto).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if v.allenamento != nil || v.daFare || v.id == "notte" { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .opacity(v.fatto && v.allenamento == nil && v.id != "notte" ? 0.55 : 1)
        .contentShape(Rectangle())
    }
}
