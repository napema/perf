import LifeModuli
import SwiftUI

// Palestra, Corsa, Mobilità e Piano: i dati e i player sono quelli di Life, le pagine di Perf.

private func tempo(_ secondi: Double) -> String {
    let s = Int(secondi.rounded())
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

private func giorno(_ iso: String) -> String { Formati.daISO(iso).map { Formati.giorno($0) } ?? iso }

// MARK: Palestra

struct PaginaPalestra: View {
    var body: some View {
        let f = Moduli.s.foto, p = f.palestra
        Pagina(colori: [.arancio]) {
            if let b = f.oggi.bozza { SchedaRipresa(bozza: b) }
            SchedaClaude(pagina: .palestra)
            ForEach(f.oggi.sedute.filter { $0.haPalestra && !$0.fattaPalestra && $0.stato == .daFare }) { SchedaSeduta(s: $0, parte: .palestra) }
            if let a = p.attenzione { Label(a, systemImage: "bandage").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4) }
            Sezione(titolo: "Routine", nota: "tocca per modificare") {
                ForEach(p.routine) { r in
                    HStack(spacing: 12) {
                        Button { Regia.s.modificaRoutine(r.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(r.nome).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text(r.esercizi.map(\.nome).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                Text("\(r.esercizi.count) esercizi, \(r.serie) serie").font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button { tocco(); Regia.s.iniziaRoutine(r.id) } label: {
                            Image(systemName: "play.fill").font(.body.weight(.semibold)).frame(width: 26, height: 30)
                        }
                        .buttonStyle(.glassProminent).buttonBorderShape(.circle)
                        .accessibilityLabel("Inizia \(r.nome)")
                    }
                    .padding(16)
                    .scheda()
                }
                HStack(spacing: 10) {
                    Button { Regia.s.allenamentoLibero() } label: { Text("Allenamento libero").frame(maxWidth: .infinity).frame(height: 28) }
                    Button { Regia.s.modificaRoutine(nil) } label: { Text("Nuova routine").frame(maxWidth: .infinity).frame(height: 28) }
                }
                .font(.subheadline.weight(.medium)).buttonStyle(.glass)
            }
            progressi(p)
            SchedaMuscoli()
            Sezione(titolo: "Fatte", nota: p.fatte.isEmpty ? nil : "ultime \(p.fatte.count)") {
                Vetro(spazio: 14) {
                    if p.fatte.isEmpty { Text("La prima palestra che registri compare qui, serie per serie.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(p.fatte) { s in
                        NavigationLink { DettaglioPalestra(s: s) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text("\(giorno(s.data)), \(Formati.durata(s.minuti / 60))").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 6)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(Formati.numero(s.chili)) kg").font(.subheadline.weight(.semibold)).monospacedDigit()
                                    if s.record > 0 { Label("\(s.record) record", systemImage: "trophy.fill").font(.caption2).foregroundStyle(Color.ambra) }
                                }
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Domanda(testo: "Come sta andando la mia palestra e cosa cambio?")
        }
        .navigationTitle("Palestra")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Strumenti", systemImage: "ellipsis") {
                    Button("Tutti gli esercizi", systemImage: "books.vertical") { Regia.s.apri(.esercizi) }
                    Button("Dischi, massimale e riscaldamento", systemImage: "scalemass") { Regia.s.apri(.strumenti) }
                }
            }
        }
    }

    @ViewBuilder private func progressi(_ p: PonteLife.Palestra) -> some View {
        let da = Date().addingTimeInterval(-28 * 86_400)
        let mese = p.fatte.filter { (Formati.daISO($0.data) ?? .distantPast) >= da }
        let punti = p.fatte.reversed().compactMap { s in Formati.daISO(s.data).map { Punto(ora: $0, valore: s.chili) } }.filter { $0.valore > 0 }
        if !p.fatte.isEmpty {
            Sezione(titolo: "Come va", nota: "ultimi 28 giorni") {
                Vetro {
                    HStack {
                        Dato(nome: "Sedute", valore: "\(mese.count)")
                        Dato(nome: "Sollevati", valore: Formati.numero(mese.reduce(0) { $0 + $1.chili }), unita: "kg")
                        Dato(nome: "Record", valore: "\(mese.reduce(0) { $0 + $1.record })")
                    }
                    if punti.count > 2 {
                        Text("Chili per seduta").font(.caption).foregroundStyle(.secondary)
                        GraficoLinea(punti: Array(punti), colore: .arancio, unita: "kg", altezza: 120)
                    }
                }
            }
        }
    }
}

private struct DettaglioPalestra: View {
    let s: PonteLife.Seriata
    var body: some View {
        Pagina(colori: [.arancio]) {
            Vetro {
                Text(s.titolo).font(.title2.weight(.bold))
                HStack {
                    Dato(nome: "Durata", valore: Formati.durata(s.minuti / 60))
                    Dato(nome: "Sollevati", valore: Formati.numero(s.chili), unita: "kg")
                    Dato(nome: "Record", valore: "\(s.record)")
                }
            }
            ForEach(Array(s.righe.enumerated()), id: \.offset) { _, r in
                Vetro(spazio: 8) {
                    HStack {
                        Text(r.nome).font(.subheadline.weight(.semibold))
                        Spacer()
                        if r.record { Image(systemName: "trophy.fill").font(.caption).foregroundStyle(Color.ambra).accessibilityLabel("Record") }
                    }
                    ForEach(Array(r.serie.enumerated()), id: \.offset) { i, x in
                        HStack {
                            Text("\(i + 1)").foregroundStyle(.secondary).frame(width: 22, alignment: .leading)
                            Text(x)
                        }
                        .font(.subheadline).monospacedDigit()
                    }
                }
            }
        }
        .navigationTitle(giorno(s.data))
        .toolbarTitleDisplayMode(.inline)
    }
}

// MARK: Corsa

struct PaginaCorsa: View {
    var body: some View {
        let f = Moduli.s.foto, c = f.corsa
        let corse = Motore.s.storico.allenamenti.filter { $0.corsa && ($0.km ?? 0) > 0.5 }
        Pagina(colori: [.arancio]) {
            ForEach(f.oggi.sedute.filter(\.haCorsa)) { SchedaSeduta(s: $0, parte: .corsa) }
            SchedaClaude(pagina: .corsa)
            if c.stima5k > 0 { obiettivo(c) }
            Cardio()
            if !c.ritmi.isEmpty {
                Sezione(titolo: "I tuoi ritmi", nota: c.daTest.map { "dal test del \(Formati.daISO($0).map(Formati.breve) ?? $0)" } ?? "stimati dalle corse") {
                    Vetro(spazio: 14) {
                        ForEach(c.ritmi) { r in
                            HStack(spacing: 12) {
                                Capsule().fill(Color.esa(r.colore)).frame(width: 4, height: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.nome).font(.subheadline.weight(.medium))
                                    Text(r.nota).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text(r.passo).font(.subheadline.weight(.semibold)).monospacedDigit()
                                    Text("\(Formati.numero(r.kmh, decimali: 1)) km/h").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            Sezione(titolo: "Le tue corse", nota: "\(corse.count) in 7 mesi") {
                Vetro(spazio: 14) {
                    if corse.isEmpty { Text("Nessuna corsa in Salute. Apri Garmin Connect per farle arrivare.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(corse.prefix(12)) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) }.buttonStyle(.plain) }
                }
            }
            Domanda(testo: "Come stanno andando le mie corse?")
        }
        .refreshable { await Motore.s.aggiorna(subito: true) }
        .navigationTitle("Corsa")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Nuovo", systemImage: "plus") {
                    Button("Corsa nel piano", systemImage: "calendar.badge.plus") { Regia.s.nuovaCorsa() }
                    Button("Risultato di un test", systemImage: "stopwatch") { Regia.s.apri(.test) }
                }
            }
        }
    }

    private func obiettivo(_ c: PonteLife.Corsa) -> some View {
        let manca = c.stima5k - c.traguardo
        let settimane = c.data.flatMap(Formati.daISO).map { max(0, Int($0.timeIntervalSinceNow / 604_800)) }
        return Sezione(titolo: "Obiettivo", nota: settimane.map { $0 == 1 ? "1 settimana" : "\($0) settimane" }) {
            Vetro {
                Text(c.obiettivo).font(.subheadline.weight(.semibold))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tempo(c.stima5k)).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("sui 5 km, oggi").font(.subheadline).foregroundStyle(.secondary)
                }
                if c.traguardo > 0 {
                    Text(manca <= 0 ? "Sei già sotto \(tempo(c.traguardo))." : "Mancano \(tempo(manca)) per arrivare a \(tempo(c.traguardo)).")
                        .font(.subheadline.weight(.medium)).foregroundStyle(manca <= 0 ? Color.verde : .primary)
                }
                if c.stime.count > 1 {
                    Divider().opacity(0.5)
                    HStack { ForEach(c.stime) { Dato(nome: $0.nome, valore: $0.tempo) } }
                }
            }
        }
    }
}

// MARK: Mobilità

struct PaginaMobilita: View {
    var body: some View {
        let m = Moduli.s.foto.mobilita
        let corso = m.haCorso ?? (Motore.s.corsa(Date()) != nil)
        Pagina(colori: [.lilla]) {
            Vetro(spazio: 14) {
                HStack(spacing: 12) {
                    Icona3D(oggetto: .mente, misura: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.nome).font(.title3.weight(.bold))
                        Text("\(m.minuti) min, \(m.esercizi) esercizi").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if m.fattaOggi { Label("Fatta", systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color.verde) }
                }
                Text(m.spiegazione).font(.subheadline)
                PulsantePieno(testo: m.fattaOggi ? "Rifalla" : "Inizia", simbolo: "play.fill") { Regia.s.mobilita(m.tipo) }
                Divider().opacity(0.5)
                Toggle("Oggi ho corso", isOn: Binding(get: { corso }, set: { Regia.s.segnaMobilita(corso: $0, ridotta: m.ridotta) })).font(.subheadline)
                Toggle("Ho solo due minuti", isOn: Binding(get: { m.ridotta }, set: { Regia.s.segnaMobilita(corso: corso, ridotta: $0) })).font(.subheadline)
            }
            SchedaClaude(pagina: .mobilita)
            Sezione(titolo: "Costanza", nota: "ultimi 28 giorni") {
                Vetro(spazio: 14) {
                    HStack {
                        Dato(nome: "Di fila", valore: "\(m.diFila)", unita: m.diFila == 1 ? "giorno" : "giorni")
                        Dato(nome: "Questo mese", valore: "\(m.giorni.filter(\.si).count)")
                        Dato(nome: "In tutto", valore: "\(m.totali)")
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 14), spacing: 6) {
                        ForEach(m.giorni) { g in
                            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(g.si ? Color.lilla : Color.primary.opacity(0.08)).aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Fatta \(m.giorni.filter(\.si).count) giorni su 28")
                }
            }
            if !m.parti.isEmpty {
                Sezione(titolo: "Dentro la sessione") {
                    Vetro(spazio: 14) {
                        ForEach(m.parti) { p in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.nome).font(.subheadline.weight(.medium))
                                    if !p.muscoli.isEmpty { Text(p.muscoli).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                                }
                                Spacer(minLength: 8)
                                Text("\(p.minuti) min").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }
            }
            if !m.volumi.isEmpty {
                Sezione(titolo: "Tempo per gruppo", nota: "7 giorni, ne servono 5 minuti") {
                    Vetro(spazio: 12) {
                        ForEach(m.volumi) { v in
                            VStack(spacing: 5) {
                                HStack {
                                    Text(v.nome).font(.subheadline)
                                    Spacer()
                                    Text(tempo(v.secondi)).font(.subheadline.weight(.medium)).monospacedDigit()
                                }
                                Barra(quota: v.secondi / 300, colore: v.secondi >= 300 ? .verde : .lilla, altezza: 6)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            Vetro(spazio: 16) {
                NavigationLink { PaginaLife(.progressi) } label: { Intestazione(oggetto: .corpo, titolo: "Foto e bersagli", freccia: true) }
                NavigationLink { PaginaLife(.altro) } label: { Intestazione(oggetto: .natura, titolo: "Programma", coda: "settimana \(m.settimana)", freccia: true) }
                Button { Regia.s.apri(.misure) } label: { Intestazione(oggetto: .mente, titolo: "Misura quanto sei mobile", freccia: true) }
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("Mobilità")
        .toolbarTitleDisplayMode(.inline)
    }
}

// MARK: Piano

struct PaginaPiano: View {
    @State private var spostamento = 0

    var body: some View {
        let _ = Moduli.s.versione
        let s = PonteLife.settimana(spostamento)
        Pagina(colori: [.ambra]) {
            HStack {
                freccia("chevron.left", "Settimana prima") { spostamento -= 1 }
                Spacer()
                VStack(spacing: 1) {
                    Text(titolo).font(.headline)
                    if let s, let da = Formati.daISO(s.dal), let a = Formati.daISO(s.al) { Text("\(Formati.breve(da)) a \(Formati.breve(a))").font(.caption).foregroundStyle(.secondary) }
                }
                .onTapGesture { withAnimation { spostamento = 0 } }
                Spacer()
                freccia("chevron.right", "Settimana dopo") { spostamento += 1 }
            }
            if let s {
                Vetro {
                    HStack {
                        Dato(nome: "Sedute", valore: "\(s.giorni.flatMap(\.sedute).filter { fatta($0) }.count)/\(s.previste)")
                        Dato(nome: "Chilometri", valore: "\(Formati.numero(km(s), decimali: 1))/\(Formati.numero(s.kmPrevisti, decimali: 1))")
                        if let g = s.giorniGara { Dato(nome: "Alla gara", valore: "\(g)", unita: "giorni") }
                    }
                    if s.kmPrevisti > 0 { Barra(quota: km(s) / s.kmPrevisti, colore: .arancio) }
                    if let b = s.blocco { Text("Blocco: \(b)").font(.footnote).foregroundStyle(.secondary) }
                    if let n = s.nota { Label(n, systemImage: "quote.bubble").font(.subheadline) }
                }
                if spostamento == 0 {
                    SchedaCheck()
                    SchedaClaude(pagina: .piano)
                }
                ForEach(s.giorni) { riga($0) }
            }
            Domanda(testo: "Questa settimana del piano va bene per come sto?")
        }
        .navigationTitle("Piano")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Gestisci il piano", systemImage: "ellipsis") {
                    Button("Aggiungi una corsa", systemImage: "plus") { Regia.s.nuovaCorsa() }
                    Button("Importa un piano", systemImage: "square.and.arrow.down") { Regia.s.apri(.importa) }
                    Button("Check-in della settimana", systemImage: "heart.text.square") { Regia.s.apri(.checkin) }
                    Divider()
                    Button("Note e modifiche del coach", systemImage: "clock.arrow.circlepath") { Regia.s.apri(.registro) }
                    Button("Copia il riepilogo", systemImage: "doc.on.doc") { Regia.s.copiaReport() }
                    Divider()
                    Button("Invio all'orologio", systemImage: "applewatch") { Regia.s.apri(.orologio) }
                    Button("Impostazioni", systemImage: "gearshape") { Regia.s.apri(.impostazioni) }
                }
            }
        }
    }

    private var titolo: String {
        switch spostamento {
        case 0: "Questa settimana"
        case 1: "Settimana prossima"
        case -1: "Settimana scorsa"
        default: spostamento > 0 ? "Fra \(spostamento) settimane" : "\(-spostamento) settimane fa"
        }
    }

    private func freccia(_ simbolo: String, _ nome: String, _ azione: @escaping () -> Void) -> some View {
        Button { tocco(); withAnimation(.snappy) { azione() } } label: { Image(systemName: simbolo).font(.footnote.weight(.bold)).frame(width: 22, height: 26) }
            .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(nome)
    }

    /// Le corse vere arrivano da Salute: contano anche se Life non le ha ancora viste.
    private func km(_ s: PonteLife.Settimana) -> Double {
        guard let da = Formati.daISO(s.dal), let a = Formati.daISO(s.al) else { return s.kmFatti }
        let veri = Motore.s.storico.allenamenti.filter { $0.corsa && $0.inizio >= da && $0.inizio < a.addingTimeInterval(86_400) }.reduce(0) { $0 + ($1.km ?? 0) }
        return max(veri, s.kmFatti)
    }

    private func fatta(_ s: PonteLife.Seduta) -> Bool {
        if s.stato == .fatta || s.stato == .minima { return true }
        return s.haCorsa && !s.haPalestra && Formati.daISO(s.data).flatMap { Motore.s.corsa($0) } != nil
    }

    private func riga(_ g: PonteLife.Giorno) -> some View {
        let d = Formati.daISO(g.data) ?? Date()
        let oggi = Calendar.current.isDateInToday(d)
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text(d.formatted(.dateTime.weekday(.abbreviated).locale(Formati.it)).capitalized).font(.caption2.weight(.medium))
                Text(d.formatted(.dateTime.day().locale(Formati.it))).font(.title3.weight(.bold)).fontDesign(.rounded).monospacedDigit()
            }
            .foregroundStyle(oggi ? Color.corallo : .primary)
            .frame(width: 38)
            .padding(.top, 10)
            VStack(spacing: 8) {
                if g.sedute.isEmpty {
                    Text("Riposo").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                }
                ForEach(g.sedute) { s in
                    Button { tocco(); Regia.s.dettaglio(s.id) } label: { seduta(s) }.buttonStyle(.plain)
                    if s.stato == .daFare, !fatta(s) { ConsiglioSeduta(id: s.id).padding(.horizontal, 6) }
                }
            }
        }
    }

    private func seduta(_ s: PonteLife.Seduta) -> some View {
        let eFatta = fatta(s)
        return HStack(spacing: 12) {
            Capsule().fill(Color.esa(s.colore)).frame(width: 4, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text([s.categoria, s.minuti > 0 ? Formati.durata(s.minuti / 60) : nil, s.km > 0 ? "\(Formati.numero(s.km, decimali: 1)) km" : nil, s.ora].compactMap { $0 }.joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if eFatta {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.verde).accessibilityLabel("Fatta")
            } else if s.stato == .saltata {
                Text("Saltata").font(.caption).foregroundStyle(.secondary)
            } else {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .scheda(20, viva: true)
        .contentShape(Rectangle())
    }
}
