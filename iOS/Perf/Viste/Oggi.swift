import LifeModuli
import SwiftUI

struct VistaOggi: View {
    @State private var calendario = false
    private var m: Motore { .s }

    private var colori: [Color] {
        guard let g = m.giornata(m.giorno) else { return [.lilla, .corallo] }
        return [Punteggio.recupero.colore(g.recupero), .lilla, .arancio]
    }

    var body: some View {
        Pagina(colori: colori) {
            Settimana()
            if let o = m.orologio, o.fermo, Calendar.current.isDateInToday(m.giorno) { AvvisoOrologio(orologio: o) }
            if let g = m.giornata(m.giorno), !g.vuota {
                Corpo(g: g)
            } else if m.giorno > Date() {
                GiornoFuturo(giorno: m.giorno)
            } else {
                Attesa()
            }
        }
        .refreshable { await m.aggiorna(subito: true) }
        .navigationTitle(Formati.giorno(m.giorno))
        .navigationSubtitle(m.letto.map { "Dati delle \(Formati.ora($0))" } ?? "Leggo Salute")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            if !Calendar.current.isDateInToday(m.giorno) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Oggi") { tocco(); withAnimation(.snappy) { m.giorno = Calendar.current.startOfDay(for: Date()) } }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Scegli il giorno", systemImage: "calendar") { tocco(); calendario = true }
                    .popover(isPresented: $calendario) { SceltaGiorno(aperta: $calendario) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { VistaImpostazioni() } label: { Image(systemName: "person.crop.circle") }
                    .accessibilityLabel("Profilo e impostazioni")
            }
        }
        .navigationDestination(for: Punteggio.self) { VistaPunteggio(punteggio: $0) }
        .navigationDestination(for: Metrica.self) { VistaMetrica(metrica: $0) }
        .navigationDestination(for: Allenamento.self) { VistaAllenamento(a: $0) }
        .task(id: m.giorno) { await m.carica(m.giorno) }
    }
}

/// Un mese alla volta, per tornare a un giorno lontano.
private struct SceltaGiorno: View {
    @Binding var aperta: Bool

    var body: some View {
        let c = Calendar.current, oggi = c.startOfDay(for: Date())
        let scelta = Binding<Date>(get: { Motore.s.giorno }, set: { d in
            tocco()
            withAnimation { Motore.s.giorno = c.startOfDay(for: d) }
            aperta = false
        })
        DatePicker("Giorno", selection: scelta, in: (c.date(byAdding: .day, value: -89, to: oggi) ?? oggi)...oggi, displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden()
            .frame(width: 320).padding(12)
            .presentationCompactAdaptation(.popover)
    }
}

/// I giorni in fila, con quello scelto sempre al centro: a sinistra com'è andata, a destra che cosa viene.
private struct Settimana: View {
    private var m: Motore { .s }

    var body: some View {
        let c = Calendar.current
        let oggi = c.startOfDay(for: Date())
        // Se dal calendario si torna più indietro, la fila arriva fin lì.
        let indietro = c.dateComponents([.day], from: m.giorno, to: oggi).day ?? 0
        let giorni = (-max(32, indietro + 4)...10).compactMap { c.date(byAdding: .day, value: $0, to: oggi) }
        let recuperi = m.storico.serie(.recupero)
        ScrollViewReader { lettore in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(giorni, id: \.self) { d in
                        cella(d, oggi: oggi, recupero: m.storico.indice(d).flatMap { recuperi.indices.contains($0) ? recuperi[$0] : nil }.map { Int($0) })
                            // Sette per volta: tre prima, tre dopo.
                            .containerRelativeFrame(.horizontal, count: 7, spacing: 0)
                            .id(d)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .onAppear { lettore.scrollTo(m.giorno, anchor: .center) }
            // Alla prima apertura le misure arrivano un attimo dopo.
            .task { lettore.scrollTo(m.giorno, anchor: .center) }
            .onChange(of: m.giorno) { _, d in withAnimation(.snappy) { lettore.scrollTo(d, anchor: .center) } }
        }
        .padding(.vertical, 6)
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .scheda()
    }

    private func cella(_ d: Date, oggi: Date, recupero: Int?) -> some View {
        let c = Calendar.current
        let scelto = c.isDate(d, inSameDayAs: m.giorno), eOggi = d == oggi, futuro = d > oggi
        let seduta = futuro ? LifeDati.s.seduta(d) : nil
        let lontano = (c.dateComponents([.day], from: oggi, to: d).day ?? 0) > 7
        return Button {
            tocco()
            withAnimation(.snappy) { m.giorno = d }
        } label: {
            VStack(spacing: 5) {
                Text(eOggi ? "Oggi" : d.formatted(.dateTime.weekday(.narrow).locale(Formati.it)))
                    .font(.caption2.weight(eOggi ? .bold : .medium)).foregroundStyle(eOggi ? Color.corallo : .secondary).lineLimit(1).fixedSize()
                Anello(valore: recupero.map { Double($0) / 100 }, colore: recupero == nil ? .secondary : Livello(recupero).colore, misura: 34, spessore: 3.5) {
                    Text(d.formatted(.dateTime.day())).font(.footnote.weight(scelto ? .bold : .medium)).monospacedDigit()
                }
                .opacity(futuro ? 0.6 : 1)
                Circle().fill(seduta == nil ? Color.clear : .arancio).frame(width: 4, height: 4)
            }
            .padding(.top, 8).padding(.bottom, 5)
            .frame(maxWidth: .infinity)
            .background { if scelto { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.12)).padding(.horizontal, 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(lontano)
        .accessibilityLabel(futuro ? "\(Formati.giorno(d)), \(seduta?.titolo ?? "niente in programma")" : "\(Formati.giorno(d)), recupero \(Formati.intero(recupero))")
        .accessibilityAddTraits(scelto ? .isSelected : [])
    }
}

/// Un giorno che deve ancora venire: gli impegni e che cosa dice Claude della seduta.
private struct GiornoFuturo: View {
    let giorno: Date

    var body: some View {
        let voci = LifeDati.s.del(giorno)
        Sezione(titolo: "In programma", nota: Rete.s.connesso ? nil : "Life non è collegata") {
            Vetro(spazio: 16) {
                if voci.isEmpty { Text("Niente in programma.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(voci) { v in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Text(v.tuttoIlGiorno ? "Giorno" : Formati.ora(v.inizio)).font(.caption).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(v.titolo).font(.subheadline.weight(.medium))
                                if let d = v.dettaglio, !d.isEmpty { Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                            }
                            Spacer(minLength: 0)
                            if v.tipo == .allenamento, Moduli.s.pronti {
                                Button("Apri", systemImage: "chevron.right") { tocco(); Regia.s.dettaglio(id(v)) }.labelStyle(.iconOnly).font(.caption.weight(.semibold)).buttonStyle(.glass)
                            }
                        }
                        if v.tipo == .allenamento { ConsiglioSeduta(id: id(v)) }
                    }
                }
            }
        }
    }

    private func id(_ v: Impegno) -> String { v.id.hasPrefix("seduta|") ? String(v.id.dropFirst(7)) : v.id }
}

private struct Attesa: View {
    private var m: Motore { .s }

    var body: some View {
        Vetro {
            switch m.stato {
            case .legge:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Leggo i dati di Salute. La prima volta può servire qualche secondo.").font(.subheadline)
                }
            case .vuoto:
                Intestazione(oggetto: .cuore, titolo: "Salute non mi dà dati")
                Text("Controlla due cose:\n1. Apri Garmin Connect, cerca nelle impostazioni le app collegate, poi Apple Salute, e attivala.\n2. In Impostazioni, Salute, Accesso dati e dispositivi, Perf, attiva tutto.")
                    .font(.subheadline)
                PulsantePieno(testo: "Riprova", simbolo: "arrow.clockwise") { Task { await m.aggiorna(subito: true) } }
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
            Text("Il recupero al mattino, l'ora di andare a letto, i consigli di Claude e quando l'orologio si ferma.").font(.footnote).foregroundStyle(.secondary)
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
            Button { tocco(); Giro.s.diario = true } label: { porta("Diario", "book") }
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
        case energia, stasera, monitor, carico, sequenza, movimento
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .energia: "Energia e stress"
            case .stasera: "Per dormire bene stanotte"
            case .monitor: "Monitor della salute"
            case .carico: "Carico"
            case .sequenza: "Sequenza della giornata"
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
        ordine = letti + Pezzo.allCases.filter { !letti.contains($0) }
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

/// Il monitor della salute: ogni misura della notte contro la sua norma.
private struct Monitor: View {
    let g: Giornata

    var body: some View {
        let s = Motore.s.storico
        let letti = g.parametri.compactMap(\.posizione)
        // Le ore dormite si confrontano come le altre misure.
        let fine = s.indice(g.giorno) ?? s.dormite.count
        let fascia = Parametro.fascia(Array(s.dormite.prefix(fine).suffix(30)), margine: 0.5)
        let sonno = Parametro(metrica: .esercizio, valore: g.notte?.dormite, basso: fascia?.0, alto: fascia?.1)
        Sezione(titolo: "Monitor della salute", nota: letti.isEmpty ? nil : "\(letti.filter { $0 == .dentro }.count) su \(letti.count) nella norma") {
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
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Circle().fill(g.livello.colore).frame(width: 9, height: 9)
                    Text(g.livello.titolo).font(.headline)
                }
                TestoClaude(pagina: .oggi, giornata: g, riserva: "\(g.motivo) \(g.consiglioSforzo)")
                if g.inTaratura {
                    Text("Punteggi in taratura: \(g.notti) notti su \(Giornata.nottiPerTarare).").font(.caption).foregroundStyle(.secondary)
                }
            }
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
        let mostrate = tutto ? lista : Array(fatte.suffix(2)) + Array(prossime.prefix(3))
        Sezione(titolo: "Sequenza della giornata", nota: lista.count == 1 ? "1 evento" : lista.isEmpty ? nil : "\(lista.count) eventi") {
            Vetro(spazio: 14) {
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
                    Button(tutto ? "Mostra meno" : "Mostra tutto (\(lista.count))") { withAnimation { tutto.toggle() } }.font(.footnote.weight(.medium))
                }
                if !Rete.s.connesso {
                    NavigationLink { Accesso() } label: {
                        Label("Collega Life per vedere impegni e allenamenti in programma", systemImage: "link").font(.footnote)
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
