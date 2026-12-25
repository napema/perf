#!/bin/bash
# Scarica in iOS/Life il codice di Life da cui Perf prende Allenamenti, Mobilità e gli indirizzi del
# database, e lo prepara a vivere dentro un'altra app. La repo di Life non viene toccata.
set -euo pipefail
COMMIT="$1"
cd "$(dirname "$0")/../iOS"
rm -rf Life
git init -q Life
git -C Life fetch -q --depth 1 https://github.com/napema/life-ios.git "$COMMIT"
git -C Life checkout -q FETCH_HEAD
rm -rf Life/.git

grep -q supabaseUrl Life/Life/Core/Config.swift
cp Life/Life/Core/Config.swift Perf/Core/Config.swift

python3 - <<'PY'
from pathlib import Path

def cambia(file, prima, dopo):
    p = Path("Life/Life") / file
    testo = p.read_text(encoding="utf-8")
    if testo.count(prima) != 1:
        raise SystemExit(f"{file}: Life è cambiata, non trovo una volta sola: {prima!r}")
    p.write_text(testo.replace(prima, dopo), encoding="utf-8")

# L'app è Perf: quella di Life resta un tipo qualunque.
cambia("LifeApp.swift", "@main\n", "")
# I promemoria li manda Life. Se li mettesse in coda anche Perf arriverebbero doppi.
cambia("Core/Notifiche.swift", "    func riprogramma() {\n", "    func riprogramma() {\n        if Bundle.main.bundleIdentifier?.contains(\".perf\") == true { return }\n")

# I player e i fogli che si aprono da Perf portano i colori e le forme di Perf.
def tinge(file, prima, dopo):
    p = Path("Life/Life") / file
    testo = p.read_text(encoding="utf-8")
    if prima not in testo:
        raise SystemExit(f"{file}: Life è cambiata, non trovo {prima!r}")
    p.write_text(testo.replace(prima, dopo), encoding="utf-8")

def doppio(chiaro, scuro):
    return f'Color(uiColor: UIColor {{ $0.userInterfaceStyle == .dark ? UIColor(Color(hex: "{scuro}")) : UIColor(Color(hex: "{chiaro}")) }})'

cambia("Viste/Stile.swift", "static let sfondoLife = Color(uiColor: .systemGroupedBackground)", "static let sfondoLife = " + doppio("#F2F2F6", "#0C0E17"))
cambia("Viste/Stile.swift", "static let cartaLife = Color(uiColor: .secondarySystemGroupedBackground)", "static let cartaLife = " + doppio("#FFFFFF", "#1D202E"))
cambia("Viste/Stile.swift", ".background(Color.cartaLife, in: RoundedRectangle(cornerRadius: 18, style: .continuous))\n    }\n}\n\n/// Titoletto", ".background(Color.cartaLife, in: RoundedRectangle(cornerRadius: 26, style: .continuous))\n    }\n}\n\n/// Titoletto")
ARANCIO, LILLA = "#FF8B3D", "#A58CF5"
cambia("Viste/Training/TrainingHub.swift", 'static let accento = Color(hex: "#FF453A")', f'static let accento = Color(hex: "{ARANCIO}")')
cambia("Viste/Training.swift", 'private let accentoTra = Color(hex: "#FF453A")', f'private let accentoTra = Color(hex: "{ARANCIO}")')
cambia("Viste/Mobilita.swift", 'private let accentoMob = Color(hex: "#30B0C7")', f'private let accentoMob = Color(hex: "{LILLA}")')
tinge("Viste/Training/CoachFogli.swift", "#FF453A", ARANCIO)
tinge("Viste/Training/OpenAthleteBuilder.swift", "#FF453A", ARANCIO)
tinge("Viste/Training/OpenGymScreens.swift", "#FF453A", ARANCIO)
# Il disco da 25 kg è rosso davvero.
cambia("Viste/Training/OpenGymScreens.swift", f'if kg >= 25 {{ return Color(hex: "{ARANCIO}") }}', 'if kg >= 25 { return Color(hex: "#FF453A") }')
PY
