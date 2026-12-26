import SwiftUI

/// Il titolo di Oggi: il giorno e la data. Si tocca e scende il calendario.
struct TitoloGiorno: View {
    @State private var aperto = false
    private var m: Motore { .s }

    private var nome: String {
        let c = Calendar.current
        if c.isDateInToday(m.giorno) { return "Oggi" }
        if c.isDateInYesterday(m.giorno) { return "Ieri" }
        if c.isDateInTomorrow(m.giorno) { return "Domani" }
        return m.giorno.formatted(.dateTime.weekday(.wide).locale(Formati.it)).primaMaiuscola
    }

    /// A quando arrivano i dati dell'orologio: così si vede se la sincronizzazione è passata.
    private var fresco: String? {
        let c = Calendar.current
        guard c.isDateInToday(m.giorno) else { return nil }
        if m.ricalcola { return "aggiorno" }
        guard let u = m.orologio?.ultimo else { return nil }
        return c.isDateInToday(u) ? "dati delle \(Formati.ora(u))" : "dati del \(Formati.breve(u))"
    }

    var body: some View {
        Button {
            tocco()
            aperto = true
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(nome).font(.system(size: 26, weight: .bold))
                HStack(spacing: 4) {
                    Text(m.giorno.formatted(.dateTime.day().month(.wide).locale(Formati.it)))
                    if let fresco { Text("· \(fresco)").monospacedDigit().contentTransition(.opacity) }
                    Image(systemName: "chevron.down").imageScale(.small).rotationEffect(.degrees(aperto ? 180 : 0))
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: aperto)
        .accessibilityLabel("\(nome), scegli il giorno")
        .popover(isPresented: $aperto) {
            CalendarioMese(aperto: $aperto).presentationCompactAdaptation(.popover)
        }
    }
}

/// Un mese alla volta: ogni giorno ha l'anello del recupero, e un punto se ti sei allenato o se è in programma.
private struct CalendarioMese: View {
    @Binding var aperto: Bool
    @State private var mese = Calendar.current.dateInterval(of: .month, for: Motore.s.giorno)?.start ?? Date()
    @State private var avanti = true
    private var m: Motore { .s }

    /// Si parte dal lunedì, qualunque sia la lingua del telefono.
    private var calendario: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }

    private var oggi: Date { calendario.startOfDay(for: Date()) }
    private var primo: Date { m.storico.giorni.first ?? oggi }
    private var ultimo: Date { calendario.date(byAdding: .day, value: 7, to: oggi) ?? oggi }

    /// Le caselle del mese, vuote prima del giorno 1.
    private var caselle: [Date?] {
        let c = calendario
        let vuote = (c.component(.weekday, from: mese) - c.firstWeekday + 7) % 7
        let giorni = c.range(of: .day, in: .month, for: mese)?.count ?? 30
        let date: [Date?] = (0..<giorni).map { c.date(byAdding: .day, value: $0, to: mese) }
        return Array(repeating: nil, count: vuote) + date
    }

    var body: some View {
        let recuperi = m.storico.serie(.recupero)
        let allenati = Set(m.storico.allenamenti.map { calendario.startOfDay(for: $0.inizio) })
        VStack(spacing: 14) {
            HStack {
                Text(mese.formatted(.dateTime.month(.wide).year().locale(Formati.it)).primaMaiuscola).font(.headline).contentTransition(.numericText())
                Spacer()
                freccia("chevron.left", "Mese prima", -1).disabled(mese <= primo)
                freccia("chevron.right", "Mese dopo", 1).disabled((calendario.date(byAdding: .month, value: 1, to: mese) ?? .distantFuture) > ultimo)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                ForEach(Array(["L", "M", "M", "G", "V", "S", "D"].enumerated()), id: \.offset) { _, g in
                    Text(g).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(Array(caselle.enumerated()), id: \.offset) { _, d in
                    if let d {
                        casella(d, recupero: recupero(d, recuperi), segno: d > oggi ? LifeDati.s.seduta(d) != nil : allenati.contains(d))
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
            .id(mese)
            .transition(.push(from: avanti ? .trailing : .leading))
        }
        .padding(18)
        .frame(width: 336)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { g in
            guard abs(g.translation.width) > 50, abs(g.translation.width) > abs(g.translation.height) else { return }
            cambia(g.translation.width < 0 ? 1 : -1)
        })
    }

    private func recupero(_ d: Date, _ serie: [Double?]) -> Int? {
        guard let i = m.storico.indice(d), serie.indices.contains(i), let v = serie[i] else { return nil }
        return Int(v)
    }

    private func cambia(_ n: Int) {
        guard let nuovo = calendario.date(byAdding: .month, value: n, to: mese), nuovo <= ultimo, n > 0 || mese > primo else { return }
        tocco()
        avanti = n > 0
        withAnimation(.snappy) { mese = nuovo }
    }

    private func freccia(_ simbolo: String, _ nome: String, _ n: Int) -> some View {
        Button { cambia(n) } label: { Image(systemName: simbolo).font(.footnote.weight(.bold)).frame(width: 32, height: 32).contentShape(Circle()) }
            .buttonStyle(.plain).accessibilityLabel(nome)
    }

    private func casella(_ d: Date, recupero: Int?, segno: Bool) -> some View {
        let scelto = calendario.isDate(d, inSameDayAs: m.giorno), eOggi = d == oggi
        let fuori = d > ultimo || d < calendario.startOfDay(for: primo)
        return Button {
            tocco()
            withAnimation(.snappy) { m.giorno = d }
            aperto = false
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    if scelto { Circle().fill(Color.primary.opacity(0.16)) }
                    if let recupero {
                        Circle().inset(by: 1.5).stroke(Livello(recupero).colore.opacity(0.2), lineWidth: 3)
                        Circle().inset(by: 1.5).trim(from: 0, to: Double(recupero) / 100).stroke(Livello(recupero).colore, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    }
                    Text(d.formatted(.dateTime.day())).font(.footnote.weight(eOggi || scelto ? .bold : .medium)).monospacedDigit().foregroundStyle(eOggi ? Color.corallo : .primary)
                }
                .frame(width: 36, height: 36)
                Circle().fill(segno ? Color.arancio : .clear).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .opacity(fuori ? 0.25 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(fuori)
        .accessibilityLabel("\(Formati.giorno(d))\(recupero.map { ", recupero \($0)" } ?? "")\(segno ? ", allenamento" : "")")
        .accessibilityAddTraits(scelto ? .isSelected : [])
    }
}
