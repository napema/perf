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
                let batteriaBassa = (Bracciale.s.batteria ?? Google.s.dati.dispositivo?.batteria).map { $0 <= 20 } == true
                NavigationLink { VistaImpostazioni() } label: {
                    Image(systemName: "person.crop.circle")
                        .overlay(alignment: .topTrailing) {
                            if batteriaBassa {
                                Circle().fill(Color.arancio).frame(width: 7, height: 7).offset(x: 2, y: -1)
                            }
                        }
                }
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
        Elenco(rientro: 48) {
            if ordine.nascosti.contains(.abitudini) {
                Button { tocco(); Giro.s.apriDiario() } label: {
                    RigaPorta(simbolo: "book", tinta: .verde, titolo: "Diario")
                }
            }
            NavigationLink { TutteLeMisure() } label: {
                RigaPorta(simbolo: "square.grid.2x2", tinta: .azzurro, titolo: "Tutte le categorie")
            }
            Button { tocco(); modifica = true } label: {
                RigaPorta(simbolo: "slider.horizontal.3", tinta: .secondary, titolo: "Modifica Oggi")
            }
        }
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
        if d.object(forKey: "perf.oggi.nascosti") == nil {
            nascosti = [.carico]
        } else {
            nascosti = Set((d.stringArray(forKey: "perf.oggi.nascosti") ?? []).compactMap(Pezzo.init))
        }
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

/// Le abitudini e i loro effetti più evidenti, in una scheda unica pulita senza riquadri annidati.
private struct SchedaAbitudini: View {
    let giorno: Date

    var body: some View {
        let storico = Motore.s.storico
        let tutti = Diario.s.effetti(storico)
        let pronti = tutti.filter(\.pronto)
        let chiari = pronti.filter(\.chiaro)
        let incerti = pronti.filter { !$0.chiaro }
        let attive = tutti.filter { !$0.pronto && ($0.si + $0.no > 0 || $0.daLife) }
            .sorted { min($0.si, 5) + min($0.no, 5) > min($1.si, 5) + min($1.no, 5) }
        let segnate = Diario.s.segnate(giorno)
        let oggi = Calendar.current.isDateInToday(giorno)
        let autoNotte = UsoTelefono.s.ultimaNotte(storico)
        let autoAttiva = UsoTelefono.s.automazioneAttiva
        let nota = chiari.isEmpty ? nil : chiari.count == 1 ? "1 effetto chiaro" : "\(chiari.count) effetti chiari"

        Sezione(titolo: "Abitudini ed effetti", nota: nota) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        tocco()
                        Giro.s.apriDiario(effetti: true)
                    } label: {
                        HStack(spacing: 10) {
                            Icona3D(oggetto: .natura, misura: 24)
                            Text(!chiari.isEmpty ? "Cosa sposta i tuoi dati" : "Impatto sui tuoi dati")
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        tocco()
                        Giro.s.apriDiario(effetti: false)
                    } label: {
                        Label(oggi ? (segnate == 0 ? "Segna" : "Segna (\(segnate))") : "Apri", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.verde)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.verde.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                if let autoNotte {
                    Divider().opacity(0.35).padding(.leading, 56)
                    let tinta: Color = autoNotte.rispettata ? .verde : .corallo
                    Button {
                        tocco()
                        Giro.s.apriDiario(effetti: false)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: autoNotte.rispettata ? "iphone.slash" : "iphone")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(tinta)
                                .frame(width: 28, height: 28)
                                .background(tinta.opacity(0.14), in: .circle)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(autoNotte.rispettata ? "No telefono stanotte" : "Telefono prima di dormire")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let m = autoNotte.minutiPrima {
                                    Text("Ultimo uso \(m) min prima del sonno")
                                        .font(.caption)
                                        .foregroundStyle(tinta)
                                        .monospacedDigit()
                                }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if !autoAttiva {
                    Divider().opacity(0.35).padding(.leading, 56)
                    Button {
                        tocco()
                        Giro.s.apriDiario(effetti: false)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "iphone.slash")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.ambra)
                                .frame(width: 28, height: 28)
                                .background(Color.ambra.opacity(0.14), in: .circle)
                            Text("No telefono prima di dormire")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("Attiva")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.ambra)
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                if !chiari.isEmpty {
                    ForEach(chiari.prefix(3)) { e in
                        Divider().opacity(0.35).padding(.leading, 56)
                        Button {
                            tocco()
                            Giro.s.apriDiario(effetti: true)
                        } label: { rigaChiara(e) }
                            .buttonStyle(.plain)
                    }
                } else if !incerti.isEmpty {
                    ForEach(incerti.prefix(2)) { e in
                        Divider().opacity(0.35).padding(.leading, 56)
                        Button {
                            tocco()
                            Giro.s.apriDiario(effetti: true)
                        } label: { rigaIncerta(e) }
                            .buttonStyle(.plain)
                    }
                } else if !attive.isEmpty {
                    ForEach(attive.prefix(3)) { e in
                        Divider().opacity(0.35).padding(.leading, 56)
                        Button {
                            tocco()
                            Giro.s.apriDiario(effetti: true)
                        } label: { rigaArrivo(e) }
                            .buttonStyle(.plain)
                    }
                } else {
                    Divider().opacity(0.35).padding(.horizontal, 16)
                    Text("Segna le tue abitudini per scoprire cosa alza recupero, sonno e HRV.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                }

                Divider().opacity(0.35)
                Button {
                    tocco()
                    Giro.s.apriDiario(effetti: true)
                } label: {
                    HStack {
                        Text("Apri impatti e diario")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .scheda(viva: true)
        }
    }

    @ViewBuilder private func badgeIcona(_ e: Effetto, tinta: Color) -> some View {
        if let em = e.emoji, !em.isEmpty {
            Text(em)
                .font(.footnote)
                .frame(width: 28, height: 28)
                .background(tinta.opacity(0.14), in: .circle)
        } else {
            Image(systemName: e.simbolo)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tinta)
                .frame(width: 28, height: 28)
                .background(tinta.opacity(0.14), in: .circle)
        }
    }

    private func rigaChiara(_ e: Effetto) -> some View {
        let p = e.principale
        let tinta: Color = (e.positivo ?? true) ? .verde : .corallo
        return HStack(spacing: 12) {
            badgeIcona(e, tinta: tinta)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(e.nome).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    if let g = e.gruppo, g != "Life" && g != "Auto" {
                        Text(g).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
                Text(e.sintesi).font(.caption).foregroundStyle(tinta).lineLimit(1)
            }
            Spacer(minLength: 6)
            if let p {
                miniBarra(p, tinta: tinta)
                Text("\(p.testoScarto()) \(nomeCorto(p))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tinta)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private func rigaIncerta(_ e: Effetto) -> some View {
        HStack(spacing: 12) {
            badgeIcona(e, tinta: .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.nome).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Text("Tendenza iniziale: servono altri giorni").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if let p = e.principale {
                Text(p.testoScarto()).font(.caption.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
            }
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    private func rigaArrivo(_ e: Effetto) -> some View {
        let si = min(e.si, Effetto.minimo), no = min(e.no, Effetto.minimo)
        let frazione = Double(si + no) / Double(Effetto.minimo * 2)
        return HStack(spacing: 12) {
            badgeIcona(e, tinta: e.daLife ? .lilla : .verde)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(e.nome).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                    if let g = e.gruppo, g != "Life" && g != "Auto" {
                        Text(g).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill((e.daLife ? Color.lilla : Color.verde).opacity(0.8)).frame(width: max(si + no == 0 ? 0 : 4, g.size.width * frazione))
                    }
                }
                .frame(height: 4)
            }
            Spacer(minLength: 6)
            Text("\(si)/5 sì")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func miniBarra(_ seg: Effetto.Segnale, tinta: Color) -> some View {
        let scalaMax: Double = seg.nome == "A riposo" ? 6 : 18
        let orientato = seg.meglioSu ? seg.scarto.valore : -seg.scarto.valore
        let quota = min(1, abs(orientato) / scalaMax)
        return GeometryReader { g in
            let meta = g.size.width / 2
            let w = max(4, meta * quota)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.09)).frame(height: 5)
                Rectangle().fill(Color.primary.opacity(0.28)).frame(width: 1, height: 9).offset(x: meta - 0.5)
                Capsule().fill(tinta).frame(width: w, height: 5).offset(x: orientato >= 0 ? meta : meta - w)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(width: 44, height: 10)
    }

    private func nomeCorto(_ s: Effetto.Segnale) -> String {
        switch s.nome {
        case "Recupero": "Rec"
        case "A riposo": "RHR"
        default: s.nome
        }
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
        Vetro(spazio: 14) {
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
