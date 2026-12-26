#!/bin/bash
# I conti di Perf e il collegamento a Google provati su Linux, senza Mac: i file veri dell'app, con le poche parti di iOS imitate.
set -eo pipefail
cd "$(dirname "$0")/.."
P=${1:-/tmp/perf-linux}
rm -rf "$P"; mkdir -p "$P"/Sources/{Perf,CryptoKit,SwiftUI,HealthKit} "$P/Tests/PerfTests"
cp -R Packages/WellnessKit/Sources/HealthScoring "$P/Sources/"
cp iOS/Perf/Core/{J,Modello,Base,EtaBiologica,Registro,Google}.swift "$P/Sources/Perf/"
cp iOS/PerfTests/{Finti,ProveGoogle}.swift strumenti/linux/ProveCambio.swift "$P/Tests/PerfTests/"
cat > "$P/Package.swift" <<'S'
// swift-tools-version: 6.2
import PackageDescription
let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let package = Package(name: "p", targets: [
    .target(name: "HealthScoring", swiftSettings: [.swiftLanguageMode(.v6)]), .target(name: "CryptoKit"), .target(name: "SwiftUI"), .target(name: "HealthKit"),
    .target(name: "Perf", dependencies: ["HealthScoring", "CryptoKit", "SwiftUI", "HealthKit"], swiftSettings: v5),
    .testTarget(name: "PerfTests", dependencies: ["Perf", "HealthScoring", "CryptoKit"], swiftSettings: v5),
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
echo 'import Foundation' > "$P/Sources/HealthKit/H.swift"
echo '@_exported import Foundation' > "$P/Sources/SwiftUI/S.swift"
python3 - "$P" <<'S'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
def leggi(f): return Path(f).read_text(encoding="utf-8")
def pezzo(t, da, a):
    i = t.index(da); return t[i:t.index(a, i)]
m, s = leggi("iOS/Perf/Core/Motore.swift"), leggi("iOS/Perf/Core/Salute.swift")
conti = pezzo(m, "    nonisolated static func calcola(_ base: Base, giorno: Date", "    // MARK: In sottofondo")
base = pezzo(m, "extension Base {", "/// Il permesso di finire un lavoro") + s[s.index("enum Carico {"):]
doppi = pezzo(s, "    static func senzaDoppioni(", "    static func descrizione(")
f = leggi("strumenti/linux/Finta.swift")
for a, b in (("//SALUTE", doppi), ("//MOTORE", conti), ("//BASE", base)): f = f.replace(a, b)
(p / "Sources/Perf/Finta.swift").write_text(f, encoding="utf-8")
# Su Linux un vero o falso letto da JSON ha già il suo tipo.
j = leggi("iOS/Perf/Core/J.swift")
assert "CFGetTypeID(n) == CFBooleanGetTypeID()" in j
(p / "Sources/Perf/J.swift").write_text(j.replace("CFGetTypeID(n) == CFBooleanGetTypeID()", "String(cString: n.objCType) == \"c\""), encoding="utf-8")
# Dalle prove del telefono, quelle che non aprono pagine e non parlano con Life.
g = leggi("iOS/PerfTests/ProveGiornata.swift")
testa, corpo = g.split('@Suite("La giornata")', 1)
corpo = corpo[:corpo.index('    @Test("Il riepilogo per Claude')] + "}\n"
(p / "Tests/PerfTests/ProveGiornata.swift").write_text(testa + '@Suite("La giornata")' + corpo, encoding="utf-8")
(p / "Tests/PerfTests/ProveDati.swift").write_text(leggi("iOS/PerfTests/ProveDati.swift"), encoding="utf-8")
S
export TZ=Europe/Rome
python3 strumenti/life-finta.py 8787 > /tmp/life-finta.log 2>&1 &
FINTA=$!
trap 'kill $FINTA 2>/dev/null || true' EXIT
cd "$P"
swift test > prova.log 2>&1 && esito=0 || esito=1
grep -E "error:|✘|Test run|Fatal|crash" prova.log | sort -u | head -80 || true
grep "✘" -A3 prova.log | grep -E "↳" | head -30 || true
exit $esito
