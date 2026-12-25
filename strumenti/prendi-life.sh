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
PY
