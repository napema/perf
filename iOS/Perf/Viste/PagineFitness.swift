import LifeModuli
import SwiftUI

// Palestra, Corsa, Mobilità e Piano: i dati e i player sono quelli di Life, le pagine di Perf.

private func tempo(_ secondi: Double) -> String {
    let s = Int(secondi.rounded())
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

private func giorno(_ iso: String) -> String { Formati.daISO(iso).map { Formati.giorno($0) } ?? iso }

// Ogni pagina ha lo stesso ordine: che cosa fare, com'è andata, i dati, il resto in un elenco.

// MARK: Palestra

struct PaginaPalestra: View {
    var body: some View {
        let f = Moduli.s.foto, p = f.palestra
        let daFare = f.oggi.sedute.filter { $0.haPalestra && !$0.finita(.palestra) }
        Pagina(colori: [.arancio]) {
            if let b = f.oggi.bozza { SchedaRipresa(bozza: b) }
            if daFare.isEmpty {
                PulsantePieno(testo: "Allenamento libero", simbolo: "play.fill") { Regia.s.allenamentoLibero() }
            } else {
                ForEach(daFare) { SchedaSeduta(s: $0, parte: .palestra) }
            }
            if let a = p.attenzione { Label(a, systemImage: "bandage.fill").font(.footnote).foregroundStyle(Color.ambra).padding(.horizontal, 4) }
            Sezione(titolo: "Routine", nota: "\(p.routine.count)") {
                Elenco {
                    ForEach(p.routine) { riga($0) }
                    Button { tocco(); Regia.s.modificaRoutine(nil) } label: {
                        Label("Nuova routine", systemImage: "plus").font(.subheadline.weight(.semibold)).foregroundStyle(Color.arancio).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                }
            }
            if !p.fatte.isEmpty {
                Sezione(titolo: "Come va", nota: "28 giorni") {
                    RiquadriForza()
                    RecuperoMuscoli()
                    SchedaClaude(pagina: .palestra)
                }
                Sezione(titolo: "Ultime") {
                    Elenco {
                        ForEach(p.fatte.prefix(3)) { RigaPalestra(s: $0) }
                        if p.fatte.count > 3 {
                            NavigationLink { TuttePalestre() } label: { RigaPorta(titolo: "Tutte", coda: "\(p.fatte.count)") }
                        }
                    }
                }
            }
        }
        .navigationTitle("Palestra")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Strumenti", systemImage: "ellipsis") {
                    if !daFare.isEmpty { Button("Allenamento libero", systemImage: "play") { Regia.s.allenamentoLibero() } }
                    Button("Tutti gli esercizi", systemImage: "books.vertical") { Regia.s.apri(.esercizi) }
                    Button("Dischi, massimale e riscaldamento", systemImage: "scalemass") { Regia.s.apri(.strumenti) }
                }
            }
        }
    }

    private func riga(_ r: PonteLife.Routine) -> some View {
        HStack(spacing: 12) {
            Button { tocco(); Regia.s.modificaRoutine(r.id) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.nome).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(r.esercizi.count) esercizi, \(r.serie) serie").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            Button { tocco(); Regia.s.iniziaRoutine(r.id) } label: {
                Image(systemName: "play.fill").font(.footnote.weight(.bold)).foregroundStyle(.white).frame(width: 36, height: 36).background(Color.arancio, in: .circle)
            }
            .accessibilityLabel("Inizia \(r.nome)")
        }
    }
}

private struct RigaPalestra: View {
    let s: PonteLife.Seriata
    var body: some View {
        NavigationLink { DettaglioPalestra(s: s) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.titolo).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(giorno(s.data)), \(Formati.durata(s.minuti / 60))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                if s.record > 0 { Image(systemName: "trophy.fill").font(.caption).foregroundStyle(Color.ambra).accessibilityLabel("\(s.record) record") }
                Text("\(Formati.numero(s.chili)) kg").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
    }
}

private struct TuttePalestre: View {
    var body: some View {
        Pagina(colori: [.arancio]) { Elenco { ForEach(Moduli.s.foto.palestra.fatte) { RigaPalestra(s: $0) } } }
            .navigationTitle("Palestre fatte")
            .toolbarTitleDisplayMode(.inline)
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
            if c.stima5k > 0 { obiettivo(c) }
            Sezione(titolo: "Come va", nota: "28 giorni") {
                mese(corse)
                SchedaClaude(pagina: .corsa)
            }
            Sezione(titolo: "Ultime") {
                Elenco(rientro: 66) {
                    if corse.isEmpty { Text("Nessuna corsa in Salute.").font(.subheadline).foregroundStyle(.secondary) }
                    ForEach(corse.prefix(3)) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) } }
                    if corse.count > 3 { NavigationLink { TutteLeCorse() } label: { RigaPorta(titolo: "Tutte", coda: "\(corse.count)") } }
                }
            }
            Sezione(titolo: "Altro") {
                Elenco(rientro: 62) {
                    if !c.ritmi.isEmpty { NavigationLink { PaginaRitmi() } label: { RigaPorta(oggetto: .energia, titolo: "I tuoi ritmi", coda: c.ritmi.first?.passo) } }
                    NavigationLink { PaginaCardio() } label: { RigaPorta(oggetto: .cuore, titolo: "Cardio e zone") }
                    Button { tocco(); Regia.s.apri(.test) } label: { RigaPorta(oggetto: .attivita, titolo: "Registra un test") }
                }
            }
        }
        .refreshable { await Motore.s.aggiorna(subito: true) }
        .navigationTitle("Corsa")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Corsa nel piano", systemImage: "plus") { tocco(); Regia.s.nuovaCorsa() } }
        }
    }

    private func mese(_ corse: [Allenamento]) -> some View {
        let da = Calendar.current.date(byAdding: .day, value: -28, to: Date()) ?? Date()
        let v = corse.filter { $0.inizio >= da }
        return Vetro {
            HStack {
                Dato(nome: "Corse", valore: "\(v.count)")
                Dato(nome: "Distanza", valore: Formati.numero(v.reduce(0) { $0 + ($1.km ?? 0) }, decimali: 1), unita: "km")
                Dato(nome: "Più lunga", valore: v.compactMap(\.km).max().map { Formati.numero($0, decimali: 1) } ?? "-", unita: "km")
            }
        }
    }

    private func obiettivo(_ c: PonteLife.Corsa) -> some View {
        let manca = c.stima5k - c.traguardo
        let settimane = c.data.flatMap(Formati.daISO).map { max(0, Int($0.timeIntervalSinceNow / 604_800)) }
        return Sezione(titolo: "Obiettivo", nota: settimane.map { $0 == 1 ? "1 settimana" : "\($0) settimane" }) {
            Vetro(spazio: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(tempo(c.stima5k)).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    Text("sui 5 km, oggi").font(.subheadline).foregroundStyle(.secondary)
                }
                if c.traguardo > 0 {
                    // Piena quando la stima arriva al traguardo.
                    Barra(quota: c.traguardo / max(1, c.stima5k), colore: manca <= 0 ? .verde : .arancio)
                    HStack {
                        Text(manca <= 0 ? "Ci sei già" : "Mancano \(tempo(manca))")
                        Spacer()
                        Text("Traguardo \(tempo(c.traguardo))")
                    }
                    .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                }
                if c.stime.count > 1 {
                    Divider().opacity(0.5)
                    HStack { ForEach(c.stime) { Dato(nome: $0.nome, valore: $0.tempo) } }
                }
            }
        }
    }
}

private struct TutteLeCorse: View {
    var body: some View {
        Pagina(colori: [.arancio]) {
            Elenco(rientro: 66) {
                ForEach(Motore.s.storico.allenamenti.filter { $0.corsa && ($0.km ?? 0) > 0.5 }) { a in NavigationLink(value: a) { RigaAllenamento(a: a, conData: true) } }
            }
        }
        .navigationTitle("Le tue corse")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct PaginaRitmi: View {
    var body: some View {
        let c = Moduli.s.foto.corsa
        Pagina(colori: [.arancio]) {
            Elenco(rientro: 32) {
                ForEach(c.ritmi) { r in
                    HStack(spacing: 12) {
                        Capsule().fill(Color.esa(r.colore)).frame(width: 4, height: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.nome).font(.subheadline.weight(.semibold))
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
        .navigationTitle("I tuoi ritmi")
        .navigationSubtitle(c.daTest.map { "Dal test del \(Formati.daISO($0).map(Formati.breve) ?? $0)" } ?? "Stimati dalle corse")
        .toolbarTitleDisplayMode(.inline)
    }
}

// MARK: Mobilità

struct PaginaMobilita: View {
    var body: some View {
        let m = Moduli.s.foto.mobilita
        let corso = m.haCorso ?? (Motore.s.corsa(Date()) != nil)
        Pagina(colori: [.lilla]) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.nome).font(.title2.weight(.bold))
                        Text("\(m.minuti) min, \(m.esercizi) esercizi").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if m.fattaOggi { Label("Fatta", systemImage: "checkmark.circle.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color.verde) } else { Icona3D(oggetto: .mente, misura: 44) }
                }
                PulsantePieno(testo: m.fattaOggi ? "Rifalla" : "Inizia", simbolo: "play.fill") { Regia.s.mobilita(m.tipo) }
                HStack(spacing: 8) {
                    pillola("Oggi ho corso", corso) { Regia.s.segnaMobilita(corso: !corso, ridotta: m.ridotta) }
                    pillola("Ho due minuti", m.ridotta) { Regia.s.segnaMobilita(corso: corso, ridotta: !m.ridotta) }
                }
            }
            .padding(18)
            .background(LinearGradient(colors: [Color.lilla.opacity(0.20), .clear], startPoint: .top, endPoint: .center), in: .rect(cornerRadius: 24, style: .continuous))
            .scheda()
            Sezione(titolo: "Costanza", nota: "28 giorni") {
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
                SchedaClaude(pagina: .mobilita)
            }
            Sezione(titolo: "Altro") {
                Elenco(rientro: 62) {
                    if !m.parti.isEmpty { NavigationLink { PaginaParti() } label: { RigaPorta(oggetto: .sonno, titolo: "Esercizi di oggi", coda: "\(m.esercizi)") } }
                    if !m.volumi.isEmpty { NavigationLink { PaginaVolumi() } label: { RigaPorta(oggetto: .energia, titolo: "Tempo per gruppo", coda: "\(m.volumi.count(where: { $0.secondi >= 300 })) su \(m.volumi.count)") } }
                    NavigationLink { PaginaLife(.altro) } label: { RigaPorta(oggetto: .natura, titolo: "Programma", coda: "settimana \(m.settimana)") }
                    NavigationLink { PaginaLife(.progressi) } label: { RigaPorta(oggetto: .corpo, titolo: "Foto e bersagli") }
                    Button { tocco(); Regia.s.apri(.misure) } label: { RigaPorta(oggetto: .mente, titolo: "Misura quanto sei mobile") }
                }
            }
        }
        .navigationTitle("Mobilità")
        .toolbarTitleDisplayMode(.inline)
    }

    private func pillola(_ testo: String, _ attiva: Bool, _ azione: @escaping () -> Void) -> some View {
        Button { tocco(); withAnimation(.snappy) { azione() } } label: {
            Label(testo, systemImage: attiva ? "checkmark" : "circle")
                .font(.footnote.weight(.semibold)).lineLimit(1)
                .frame(maxWidth: .infinity).frame(height: 36)
                .foregroundStyle(attiva ? Color.white : .secondary)
                .background(attiva ? Color.lilla.opacity(0.6) : Color.primary.opacity(0.07), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(attiva ? .isSelected : [])
    }
}

private struct PaginaParti: View {
    var body: some View {
        Pagina(colori: [.lilla]) {
            Elenco {
                ForEach(Moduli.s.foto.mobilita.parti) { p in
                    RigaPorta(titolo: p.nome, sotto: p.muscoli.isEmpty ? nil : p.muscoli, coda: "\(p.minuti) min", freccia: false)
                }
            }
        }
        .navigationTitle("Esercizi di oggi")
        .toolbarTitleDisplayMode(.inline)
    }
}

private struct PaginaVolumi: View {
    var body: some View {
        Pagina(colori: [.lilla]) {
            Vetro(spazio: 14) {
                ForEach(Moduli.s.foto.mobilita.volumi) { v in
                    VStack(spacing: 6) {
                        HStack {
                            Text(v.nome).font(.subheadline)
                            Spacer()
                            Text(tempo(v.secondi)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        Barra(quota: v.secondi / 300, colore: v.secondi >= 300 ? .verde : .lilla, altezza: 6)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("Tempo per gruppo")
        .navigationSubtitle("7 giorni, ne servono 5 minuti")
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
                Vetro(spazio: 14) {
                    HStack {
                        Dato(nome: "Sedute", valore: "\(s.giorni.flatMap(\.sedute).filter { $0.finita() }.count)\(s.previste > 0 ? " di \(s.previste)" : "")")
                        Dato(nome: "Chilometri", valore: "\(Formati.numero(km(s)))\(s.kmPrevisti > 0 ? " di \(Formati.numero(s.kmPrevisti))" : "")")
                        if let g = s.giorniGara { Dato(nome: "Alla gara", valore: "\(g)", unita: "giorni") }
                    }
                    if s.kmPrevisti > 0 { Barra(quota: km(s) / s.kmPrevisti, colore: .arancio) }
                    if let n = s.nota { TestoCorto(testo: n, righe: 1) }
                }
                Elenco(rientro: 66) { ForEach(s.giorni) { riga($0) } }
                if spostamento == 0 { SchedaClaude(pagina: .piano) }
                if spostamento <= 0 { Elenco(rientro: 62) { NavigationLink(value: PaginaFitness.settimana) { RigaPorta(simbolo: "calendar.badge.checkmark", tinta: .corallo, titolo: "Com'è andata la settimana", sotto: Letture.s.settimana?.lettura.titolo ?? "Arriva la domenica sera") } } }
            }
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

    private func riga(_ g: PonteLife.Giorno) -> some View {
        let d = Formati.daISO(g.data) ?? Date()
        let oggi = Calendar.current.isDateInToday(d)
        return HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Text(d.formatted(.dateTime.weekday(.abbreviated).locale(Formati.it)).capitalized).font(.caption2.weight(.semibold))
                Text(d.formatted(.dateTime.day().locale(Formati.it))).font(.title3.weight(.bold)).fontDesign(.rounded).monospacedDigit()
            }
            .foregroundStyle(oggi ? Color.corallo : d < Date() ? .secondary : .primary)
            .frame(width: 38)
            VStack(spacing: 12) {
                if g.sedute.isEmpty { Text("Riposo").font(.subheadline).foregroundStyle(.tertiary).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading) }
                ForEach(g.sedute) { RigaSeduta(s: $0) }
            }
        }
    }
}
