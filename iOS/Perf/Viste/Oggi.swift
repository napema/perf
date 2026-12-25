import LifeModuli
import SwiftUI

struct VistaOggi: View {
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
            } else {
                Attesa()
            }
        }
        .refreshable { await m.aggiorna(subito: true) }
        .navigationTitle(Formati.giorno(m.giorno))
        .navigationSubtitle(m.letto.map { "Dati delle \(Formati.ora($0))" } ?? "Leggo Salute")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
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

/// Gli ultimi sette giorni, con l'anello del recupero.
private struct Settimana: View {
    private var m: Motore { .s }

    var body: some View {
        let c = Calendar.current
        let oggi = c.startOfDay(for: Date())
        let indietro = max(6, c.dateComponents([.day], from: m.giorno, to: oggi).day ?? 0)
        let giorni = (0...min(29, indietro + 7)).compactMap { c.date(byAdding: .day, value: -$0, to: oggi) }.reversed()
        ScrollViewReader { lettore in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(giorni), id: \.self) { d in
                        let valore = m.storico.indice(d).flatMap { m.storico.serie(.recupero).indices.contains($0) ? m.storico.serie(.recupero)[$0] : nil }.map { Int($0) }
                        let scelto = c.isDate(d, inSameDayAs: m.giorno)
                        Button {
                            tocco()
                            withAnimation { m.giorno = d }
                        } label: {
                            VStack(spacing: 5) {
                                Text(d.formatted(.dateTime.weekday(.narrow).locale(Formati.it))).font(.caption2).foregroundStyle(.secondary)
                                Anello(valore: valore.map { Double($0) / 100 }, colore: valore == nil ? .secondary : Livello(valore).colore, misura: 32, spessore: 3.5) {
                                    Text(d.formatted(.dateTime.day())).font(.caption.weight(scelto ? .bold : .regular)).monospacedDigit()
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 7)
                            .background { if scelto { Capsule().fill(Color.primary.opacity(0.10)) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(Formati.giorno(d)), recupero \(Formati.intero(valore))")
                        .id(d)
                    }
                }
            }
            .onAppear { lettore.scrollTo(m.giorno, anchor: .trailing) }
            .onChange(of: m.giorno) { _, d in withAnimation { lettore.scrollTo(d, anchor: .center) } }
        }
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

/// Quello che Claude dice di oggi, scritto dal server di casa.
private struct SchedaClaude: View {
    let parola: Coach.Parola

    var body: some View {
        Vetro(spazio: 10) {
            HStack {
                Label(parola.titolo.isEmpty ? "Claude" : parola.titolo, systemImage: "sparkles").font(.subheadline.weight(.semibold)).foregroundStyle(Color.corallo)
                Spacer()
                Text("Claude, \(Formati.ora(parola.quando))").font(.caption).foregroundStyle(.secondary)
            }
            Text(parola.testo).font(.subheadline).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Button("Rispondi", systemImage: "arrowshape.turn.up.left") {
                tocco()
                Giro.s.chiedi = true
            }
            .font(.footnote.weight(.medium)).buttonStyle(.glass)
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

    var body: some View {
        Anelli(g: g)
        if let p = Coach.s.parola(g.giorno) { SchedaClaude(parola: p) }
        if Calendar.current.isDateInToday(g.giorno), !avvisiChiesti { InvitoAvvisi(chiesti: $avvisiChiesti) }
        HStack(spacing: 12) {
            NavigationLink(value: Punteggio.energia) { Mezza(p: .energia, v: g.energia, punti: g.curvaEnergia) }
            NavigationLink(value: Punteggio.stress) { Mezza(p: .stress, v: g.stress, punti: g.curvaStress) }
        }
        .buttonStyle(.plain)
        if Calendar.current.isDateInToday(g.giorno), g.ritmo != nil { Stasera(g: g) }
        Monitor(g: g)
        if Calendar.current.isDateInToday(g.giorno) { Sezione(titolo: "Carico") { SchedaCarico() } }
        Linea(g: g)
        Sezione(titolo: "Movimento") {
            Vetro {
                HStack {
                    ForEach([Metrica.passi, .energia, .distanza]) { x in
                        NavigationLink(value: x) { Dato(nome: x.nome, valore: x.testo(g.valore(x)), unita: x == .passi ? "" : x.unita) }.buttonStyle(.plain)
                    }
                }
            }
        }
        NavigationLink { TutteLeMisure() } label: {
            HStack {
                Label("Tutte le misure", systemImage: "square.grid.2x2").font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(16)
            .contentShape(Rectangle())
            .scheda()
        }
        .buttonStyle(.plain)
    }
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
                Consiglio(pagina: .oggi, giornata: g, riserva: "\(g.motivo) \(g.consiglioSforzo)")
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
            v.append(Voce(id: "notte", ora: n.fine, titolo: "Sveglia", sotto: "\(Formati.durata(n.dormite)) di sonno", simbolo: "moon.zzz.fill", colore: .lilla, fatto: true))
        }
        v += g.allenamenti.map { a in
            let pezzi = [Formati.durata(a.minuti / 60), a.km.map { "\(Formati.numero($0, decimali: 1)) km" }, a.fc.map { "\(Formati.numero($0)) bpm" }].compactMap { $0 }
            return Voce(id: a.id, ora: a.inizio, titolo: a.nome, sotto: pezzi.joined(separator: ", "), simbolo: a.simbolo, colore: .arancio, fatto: true, allenamento: a)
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
        Sezione(titolo: "La giornata") {
            Vetro(spazio: 14) {
                if lista.isEmpty { Text(Rete.s.connesso ? "Niente in programma." : "Ancora niente per oggi.").font(.subheadline).foregroundStyle(.secondary) }
                ForEach(mostrate) { v in
                    if let a = v.allenamento {
                        NavigationLink(value: a) { riga(v) }.buttonStyle(.plain)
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
            if v.allenamento != nil || v.daFare { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .opacity(v.fatto && v.allenamento == nil && v.id != "notte" ? 0.55 : 1)
        .contentShape(Rectangle())
    }
}
