import Charts
import SwiftUI

// I pezzi che le schermate si dividono: quadrante, schede con la fascia abituale, monitor.

extension Norma {
    var simbolo: String {
        switch self {
        case .sotto: "arrowtriangle.down.square.fill"
        case .dentro: "checkmark.circle.fill"
        case .sopra: "arrowtriangle.up.square.fill"
        }
    }

    func colore(su: Bool?) -> Color { buono(su: su) ? .verde : .arancio }
}

/// "Nella norma", con icona e colore. Senza abbastanza giorni lo dice.
struct EtichettaNorma: View {
    var norma: Norma?
    var su: Bool?
    var assente = "Norma in arrivo"

    var body: some View {
        HStack(spacing: 4) {
            if let norma { Image(systemName: norma.simbolo) }
            Text(norma?.testo ?? assente)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(norma.map { $0.colore(su: su) } ?? Color.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

/// Il quadrante a tacche, da calmo a teso.
struct Quadrante: View {
    var valore: Int?
    var giudizio: String
    var misura: CGFloat = 220
    private static let tacche = 61

    static func colore(_ q: Double) -> Color {
        q < 0.5 ? Color.verde.mix(with: .ambra, by: q * 2) : Color.ambra.mix(with: .corallo, by: (q - 0.5) * 2)
    }

    var body: some View {
        let quota = valore.map { min(1, max(0, Double($0) / 100)) }
        ZStack {
            Canvas { contesto, spazio in
                let centro = CGPoint(x: spazio.width / 2, y: spazio.height / 2)
                let raggio = spazio.width / 2 - 14
                for i in 0..<Self.tacche {
                    let q = Double(i) / Double(Self.tacche - 1)
                    let angolo = (135 + 270 * q) * .pi / 180
                    let acceso = quota.map { q <= $0 + 0.001 } ?? false
                    var tacca = Path()
                    tacca.move(to: CGPoint(x: centro.x + cos(angolo) * (raggio - 11), y: centro.y + sin(angolo) * (raggio - 11)))
                    tacca.addLine(to: CGPoint(x: centro.x + cos(angolo) * raggio, y: centro.y + sin(angolo) * raggio))
                    contesto.stroke(tacca, with: .color(Self.colore(q).opacity(acceso ? 1 : 0.28)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
            }
            Image(systemName: "arrowtriangle.up.fill")
                .font(.system(size: 13))
                .foregroundStyle(Self.colore(quota ?? 0))
                .offset(y: -(misura / 2 - 37))
                .rotationEffect(.degrees(-135 + 270 * (quota ?? 0)))
            VStack(spacing: 0) {
                Icona3D(oggetto: .mente, misura: 34)
                Text(Formati.intero(valore)).font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text(giudizio).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                Text("0")
                Spacer()
                Text("100")
            }
            .font(.caption2).foregroundStyle(.secondary)
            .frame(width: misura * 0.52)
            .offset(y: misura * 0.38)
        }
        .frame(width: misura, height: misura)
        .glassEffect(.regular, in: .circle)
        .frame(maxWidth: .infinity)
        .animation(.spring(duration: 0.7), value: valore)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Formati.intero(valore)) su 100, \(giudizio)")
    }
}

/// La linea piccola con la fascia abituale dietro e l'ultimo valore segnato.
struct LineaFascia: View {
    let punti: [Punto]
    var colore: Color
    var fascia: (Double, Double)?
    var altezza: CGFloat = 54

    var body: some View {
        let valori = punti.map(\.valore) + (fascia.map { [$0.0, $0.1] } ?? [])
        let a = valori.min() ?? 0, b = valori.max() ?? 1
        let margine = max((b - a) * 0.15, 0.2)
        Chart {
            if let fascia, let da = punti.first?.ora, let fine = punti.last?.ora {
                RectangleMark(xStart: .value("Da", da), xEnd: .value("A", fine), yStart: .value("Basso", fascia.0), yEnd: .value("Alto", fascia.1))
                    .foregroundStyle(Color.primary.opacity(0.08))
            }
            ForEach(punti) { p in
                LineMark(x: .value("Giorno", p.ora), y: .value("Valore", p.valore))
                    .foregroundStyle(colore)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let u = punti.last {
                PointMark(x: .value("Giorno", u.ora), y: .value("Valore", u.valore)).foregroundStyle(colore).symbolSize(50)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: (a - margine)...(b + margine))
        .frame(height: altezza)
        .accessibilityHidden(true)
    }
}

/// Una misura nel tempo: valore e giudizio a sinistra, linea con la norma a destra.
struct SchedaMisura: View {
    let nome: String
    var oggetto: Oggetto
    /// Un valore al giorno, l'ultimo è oggi.
    let serie: [Double?]
    var decimali = 0
    var unita = ""
    var su: Bool?
    var margine = 3.0
    /// Le quantità che si sommano non si giudicano a metà giornata.
    var giudica = true
    var formato: ((Double) -> String)?
    var freccia = true

    var body: some View {
        let s = Motore.s.storico
        let punti = s.punti(serie, ultimi: 30)
        let oggi = serie.last ?? nil
        let ultimo = punti.last
        let fascia = Storico.fascia(serie, margine: margine)
        let norma = giudica ? Norma(oggi, fascia) : nil
        Vetro(spazio: 10) {
            Intestazione(oggetto: oggetto, titolo: nome, freccia: freccia)
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(ultimo.map { formato?($0.valore) ?? Formati.numero($0.valore, decimali: decimali) } ?? "-")
                            .font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                        if ultimo != nil { Text(unita).font(.caption).foregroundStyle(.secondary) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                    if let ultimo, oggi == nil {
                        Text(Formati.giorno(ultimo.ora)).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    } else if giudica || ultimo == nil {
                        EtichettaNorma(norma: norma, su: su, assente: ultimo == nil ? "Nessun dato" : "Norma in arrivo")
                    } else {
                        Text("Finora oggi").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 122, alignment: .leading)
                if punti.count > 2 {
                    LineaFascia(punti: punti, colore: norma?.colore(su: su) ?? .azzurro, fascia: fascia)
                } else {
                    Spacer(minLength: 0)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Il cursore verticale del monitor: verde al centro, il pallino è oggi.
struct Cursore: View {
    /// Da 0 a 1, con la norma nel terzo centrale.
    var frazione: Double?
    var colore: Color

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            ZStack(alignment: .top) {
                Capsule().fill(Color.primary.opacity(0.09))
                if let frazione {
                    Capsule().fill(Color.verde.opacity(0.35)).frame(height: h / 3).offset(y: h / 3)
                    Circle().fill(colore).frame(width: 12, height: 12).offset(y: (h - 12) * (1 - frazione))
                }
            }
        }
        .frame(width: 12, height: 74)
        .accessibilityHidden(true)
    }
}

struct SchedaMonitor: View {
    let nome: String
    var oggetto: Oggetto
    var valore: String?
    var unita = ""
    var norma: Norma?
    var su: Bool?
    var frazione: Double?

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Icona3D(oggetto: oggetto, misura: 22)
                    Text(nome).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(valore ?? "-").font(.title2.weight(.bold)).fontDesign(.rounded).monospacedDigit()
                    if valore != nil { Text(unita).font(.caption2).foregroundStyle(.secondary) }
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                EtichettaNorma(norma: norma, su: su, assente: valore == nil ? "Nessun dato" : "Norma in arrivo")
            }
            Spacer(minLength: 0)
            Cursore(frazione: frazione, colore: norma?.colore(su: su) ?? .secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Una riga di ripartizione: nome, barra, percentuale, durata.
struct RigaQuota: View {
    let nome: String
    var sotto: String?
    let quota: Double
    let coda: String
    let colore: Color

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(nome).font(.subheadline.weight(.medium))
                if let sotto { Text(sotto).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
                Spacer(minLength: 4)
                Text("\(Formati.numero(quota * 100))%").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Text(coda).font(.subheadline.weight(.semibold)).monospacedDigit().frame(minWidth: 62, alignment: .trailing)
            }
            Barra(quota: quota, colore: colore, altezza: 7)
        }
        .accessibilityElement(children: .combine)
    }
}
