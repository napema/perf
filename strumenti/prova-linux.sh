#!/bin/bash
# I conti di Perf e il collegamento a Google provati su Linux, senza Mac: i file veri dell'app, con le poche parti di iOS imitate.
set -eo pipefail
cd "$(dirname "$0")/.."
P=${1:-/tmp/perf-linux}
rm -rf "$P"; mkdir -p "$P"/Sources/{Perf,CryptoKit,SwiftUI,HealthKit,Apple,UIKit,UserNotifications,WidgetKit,BackgroundTasks,LifeModuli} "$P/Tests/PerfTests"
cp -R Packages/WellnessKit/Sources/HealthScoring "$P/Sources/"
cp iOS/Perf/Core/{J,Modello,Base,EtaBiologica,Registro,Google,Coach,LifeDati,Letture,Lavori,Invio,Diario,UsoTelefono,Momenti,Avvisi,Riquadro,Tendenza,Traccia}.swift "$P/Sources/Perf/"
cp iOS/PerfTests/{Finti,ProveGoogle,ProveUsoTelefono}.swift strumenti/linux/{ProveCambio,ProveTraccia,ProveVita,FintaLife}.swift "$P/Tests/PerfTests/"
cat > "$P/Package.swift" <<'S'
// swift-tools-version: 6.2
import PackageDescription
let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let package = Package(name: "p", targets: [
    .target(name: "HealthScoring", swiftSettings: [.swiftLanguageMode(.v6)]), .target(name: "CryptoKit"), .target(name: "SwiftUI"), .target(name: "HealthKit"),
    .target(name: "Apple", swiftSettings: v5), .target(name: "UIKit", dependencies: ["Apple"]), .target(name: "UserNotifications", dependencies: ["Apple"]), .target(name: "WidgetKit", dependencies: ["Apple"]), .target(name: "BackgroundTasks", dependencies: ["Apple"]),
    .target(name: "LifeModuli", swiftSettings: v5),
    .target(name: "Perf", dependencies: ["HealthScoring", "CryptoKit", "SwiftUI", "HealthKit", "UIKit", "UserNotifications", "WidgetKit", "BackgroundTasks", "LifeModuli"], swiftSettings: v5),
    .testTarget(name: "PerfTests", dependencies: ["Perf", "HealthScoring", "CryptoKit", "LifeModuli", "UserNotifications", "UIKit", "WidgetKit", "BackgroundTasks"], swiftSettings: v5),
])
S
cat > "$P/Sources/CryptoKit/C.swift" <<'S'
@_exported import Foundation
#if canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
/// Non è una vera impronta: qui conta solo che il segreto non esca com'è.
public enum SHA256 { public static func hash(data: Data) -> [UInt8] { Array(data.reversed().prefix(32)).map { $0 ^ 0x5A } } }
S
cp strumenti/linux/Apple.swift "$P/Sources/Apple/"
for m in UIKit UserNotifications WidgetKit BackgroundTasks; do echo '@_exported import Apple' > "$P/Sources/$m/A.swift"; done
cat > "$P/Sources/HealthKit/H.swift" <<'S'
import Foundation
public struct HKQuantityType: Hashable, Sendable {
    public enum Nome: Sendable { case distanceWalkingRunning, stepCount, runningPower }
    public var nome: Nome
    public init(_ n: Nome) { nome = n }
}
public struct HKUnit: Sendable { public static func meter() -> HKUnit { .init() }; public static func count() -> HKUnit { .init() }; public static func watt() -> HKUnit { .init() } }
S
printf '@_exported import Foundation\npublic struct Color: Hashable, Sendable { public init() {} }\n' > "$P/Sources/SwiftUI/S.swift"
python3 - "$P" <<'S'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
def leggi(f): return Path(f).read_text(encoding="utf-8")
def pezzo(t, da, a):
    i = t.index(da); return t[i:t.index(a, i)]
m, s = leggi("iOS/Perf/Core/Motore.swift"), leggi("iOS/Perf/Core/Salute.swift")
base = s[s.index("enum Carico {"):]
# Il motore è quello vero, intero. Le prove devono poterlo guardare dentro.
(p / "Sources/Perf/Motore.swift").write_text(m[:m.index("/// File sul telefono, cifrati")].replace("private(set) ", "").replace("private ", ""), encoding="utf-8")
doppi = pezzo(s, "    static func senzaDoppioni(", "    static func descrizione(")
f = leggi("strumenti/linux/Finta.swift")
def da(file, inizio, fine): return pezzo(leggi("iOS/Perf/" + file), inizio, fine)
pezzi = {"SALUTE": doppi, "BASE": base,
         "PAGINA": da("Core/Intelligenza.swift", "    enum Pagina: String", "\n"),
         "OROLOGIO": da("Core/Fonti.swift", "    struct Orologio:", "    private static let tipi"),
         "SEDUTA": da("Core/Moduli.swift", "    var sedutaDiOggi:", "    /// A ogni cambio"),
         "GIUDIZIO": "extension Punteggio {\n" + da("Viste/Stile.swift", "    func giudizio(", "extension Livello {"),
         "FINITA": da("Viste/Fitness.swift", "extension PonteLife.Seduta {", "/// Una scheda grande")}
for a, b in pezzi.items():
    assert "//" + a in f, a
    f = f.replace("//" + a, b)
(p / "Sources/Perf/Finta.swift").write_text(f, encoding="utf-8")
# La strada: tutto tranne la domanda a Salute.
v = leggi("iOS/Perf/Core/Percorso.swift")
v = v.replace(pezzo(v, "    private static func daSalute(", "    /// Un file GPX"), "    private static func daSalute(_ a: Allenamento) async -> [Grezzo] { [] }\n\n")
v = v.replace("import CoreLocation", "import FoundationXML").replace("import HealthKit\n", "").replace("file.startAccessingSecurityScopedResource()", "false").replace("if aperto { file.stopAccessingSecurityScopedResource() }", "_ = aperto")
v = "\n".join(x for x in v.split("\n") if "CLLocationCoordinate2D" not in x)
(p / "Sources/Perf/Percorso.swift").write_text(v, encoding="utf-8")
for n in ("Google",):
    x = p / f"Sources/Perf/{n}.swift"; x.write_text(x.read_text(encoding="utf-8").replace("private(set) ", ""), encoding="utf-8")
# Su Linux un vero o falso letto da JSON ha già il suo tipo.
j = leggi("iOS/Perf/Core/J.swift")
assert "CFGetTypeID(n) == CFBooleanGetTypeID()" in j
(p / "Sources/Perf/J.swift").write_text(j.replace("CFGetTypeID(n) == CFBooleanGetTypeID()", "String(cString: n.objCType) == \"c\""), encoding="utf-8")
j2 = (p / "Sources/Perf/J.swift").read_text(encoding="utf-8")
# Di Life solo i tipi: che cosa sa di sedute e pasti, senza il motore JavaScript.
let, pas, pon = leggi("iOS/Ponte/Lettura.swift"), leggi("iOS/Ponte/Pasti.swift"), leggi("iOS/Ponte/Ponte.swift")
tipi = "import Foundation\n\npublic enum PonteLife {\n" + pezzo(pon, "    public struct Zone:", "    public private(set) static var pronto") + "}\n\n" + let[let.index("public extension PonteLife {"):let.index("    // MARK: Letture")] + "}\n\n"
tipi += pas[pas.index("public extension PonteLife {"):pas.index("    // MARK: Leggere")] + "}\n\npublic enum Regia { public enum Parte: Sendable { case tutta, corsa, palestra } }\n"
# Perf non costruisce mai questi tipi, le prove sì.
(p / "Sources/LifeModuli/Tipi.swift").write_text(tipi, encoding="utf-8")
(p / "Sources/LifeModuli/J.swift").write_text(j2, encoding="utf-8")
r = leggi("iOS/Perf/Core/Rete.swift")
(p / "Sources/Perf/Rete.swift").write_text(r[:r.index("/// Gli accessi stanno solo qui")].replace("        c.waitsForConnectivity = false\n", "").replace("import Security", "import CryptoKit\nimport FoundationNetworking"), encoding="utf-8")
# Le frasi divise da iOS qui non ci sono: si taglia al punto.
le = leggi("iOS/Perf/Core/Letture.swift"); i = le.index("            analisi.enumerateSubstrings"); z = le.index("            return stride(from: 0, to: frasi.count", i)
(p / "Sources/Perf/Letture.swift").write_text(le[:i] + '            frasi = analisi.components(separatedBy: ". ").filter { !$0.isEmpty }\n' + le[z:], encoding="utf-8")
w = leggi("iOS/Comune/FotoWidget.swift").replace(", .completeFileProtectionUntilFirstUserAuthentication", "")
i = w.index("        return FileManager.default.containerURL"); w = w[:i] + '        return FileManager.default.temporaryDirectory.appending(path: "\\(app).widget.json")' + w[w.index("\n", i):]
(p / "Sources/Perf/FotoWidget.swift").write_text(w, encoding="utf-8")
# Dalle prove del telefono, quelle che non aprono pagine e non parlano con Life.
g = leggi("iOS/PerfTests/ProveGiornata.swift")
def senza(t, *titoli):
    """Toglie le prove che aprono pagine o leggono file di traccia."""
    for x in titoli:
        i = t.index('    @Test("' + x); f = t.find('\n    @Test("', i + 5); z = t.index("\n}\n", i) + 1
        t = t[:i] + (t[f + 1:] if f != -1 and f < z else t[z:])
    return t
(p / "Tests/PerfTests/ProveGiornata.swift").write_text(senza(g, "Ogni indirizzo perf://"), encoding="utf-8")
(p / "Tests/PerfTests/ProveDati.swift").write_text(leggi("iOS/PerfTests/ProveDati.swift"), encoding="utf-8")
S
CASA=$PWD
FINTA=
trap 'kill $FINTA 2>/dev/null || true' EXIT
finta() { kill $FINTA 2>/dev/null || true; python3 "$CASA/strumenti/life-finta.py" 8787 > /tmp/life-finta.log 2>&1 & FINTA=$!; for _ in $(seq 30); do python3 -c "import urllib.request as u; u.urlopen('http://127.0.0.1:8787/rest/v1/stato')" 2>/dev/null && return; sleep .2; done; }
esito=0
cd "$P"
export TZ=Europe/Rome
finta
swift test --no-parallel > prova.log 2>&1 || esito=1
# Gli avvisi, i consigli e il widget cambiano con l'ora: si rifanno come se fossero le 2, le 7, le 10, le 13, le 17, le 20 e le 23.
if [ $esito = 0 ]; then
    for h in 2 7 10 13 17 20 23; do
        s=$(( (h - 10#$(date -u +%H) + 36) % 24 - 12 ))
        export TZ="Etc/GMT$([ $s -ge 0 ] && echo -$s || echo +$(( -s )))"
        finta
        swift test --no-parallel --skip-build --filter 'ProveVita|ProveTesti' > ora.log 2>&1 || esito=1
        echo "== alle $h, $TZ"; grep -E "Test run|✘|↳|Fatal|^ALLE" ora.log | sort -u | head -40
    done
fi
grep -E "error:|✘|Test run|Fatal|crash" prova.log | sort -u | head -80 || true
grep "✘" -A3 prova.log | grep -E "↳" | head -30 || true
exit $esito
