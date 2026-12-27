#!/bin/bash
# Prova Perf su un iPhone simulato, con giorni inventati e una Life finta. Non tocca i dati veri e non crea nessuna app.
set -eo pipefail
cd "$(dirname "$0")/.."
passo() { echo "[$(date +%H:%M:%S)] $1"; }
export HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_AUTO_UPDATE=1
command -v xcodegen >/dev/null 2>&1 || brew install -q xcodegen
xcodebuild -version
LIFE=$(sed -n 's/.*LIFE_COMMIT: \([0-9a-f]*\).*/\1/p' codemagic.yaml)
bash strumenti/prendi-life.sh "$LIFE"

# L'app delle prove parla solo con la Life finta: l'indirizzo di quella vera non entra nemmeno nella compilazione.
PORTA=8787
for f in iOS/Perf/Core/Config.swift iOS/Life/Life/Core/Config.swift; do
  perl -pi -e 's{(supabaseUrl\s*=\s*)"[^"]*"}{$1"http://127.0.0.1:'$PORTA'"}; s{(supabaseKey\s*=\s*)"[^"]*"}{$1"prova"}' "$f"
  grep -q "127.0.0.1:$PORTA" "$f"
done
# Le prove delle pagine vivono sempre verso le tre del pomeriggio, a qualunque ora girino: di notte la giornata è vuota.
N=$((15 - 10#$(date -u +%H))); [ $N -le 14 ] || N=14
if [ $N -ge 0 ]; then ORA="Etc/GMT-$N"; else ORA="Etc/GMT+$((-N))"; fi
TZ=$ORA python3 strumenti/life-finta.py $PORTA > life-finta.log 2>&1 &
FINTA=$!
trap 'kill $FINTA 2>/dev/null || true' EXIT

# Su un Mac con l'SDK di iOS 26 si prova lì: meglio che niente.
SDK=$(xcrun --sdk iphonesimulator --show-sdk-version)
if [ "${SDK%%.*}" -lt 27 ]; then
  perl -pi -e 's/iOS: "27.0"/iOS: "26.0"/' iOS/project.yml
  # Il tasto in evidenza nella barra c'è solo da iOS 27.
  perl -pi -e 's/, role: \.prominent//' iOS/Perf/PerfApp.swift
fi
(cd iOS && xcodegen generate -q)
# Senza questo iOS non lascia parlare con un indirizzo senza https.
/usr/libexec/PlistBuddy -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsLocalNetworking bool true" iOS/Perf/Info.plist

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
v = sorted((tuple(int(x) for x in r.split("iOS-")[1].split("-")), x["name"], x["udid"]) for r in d if "iOS-" in r for x in d[r] if x["name"].startswith("iPhone") and "Pro" in x["name"] and "Max" not in x["name"])
print(v[-1][2])')
# Si accende mentre si compila.
passo "iPhone simulato $UDID"
xcrun simctl bootstatus "$UDID" -b > prova-accensione.log 2>&1 &
ACCENDE=$!
passo "Compilo"
COMUNI=(-project iOS/Perf.xcodeproj -scheme Perf -configuration Debug -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath build-prova
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=-
  # I Mac gratuiti sono lenti: senza più tempo il compilatore rinuncia sulle righe lunghe.
  'OTHER_SWIFT_FLAGS=$(inherited) -Xfrontend -solver-expression-time-threshold=900')
xcodebuild "${COMUNI[@]}" -IDEBuildingContinueBuildingAfterErrors=YES build-for-testing > prova-compila.log 2>&1 || { grep -E "error:" prova-compila.log | sort -u | head -60; exit 1; }
passo "Compilata, aspetto l'iPhone"
wait $ACCENDE || true

mkdir -p foto-prova
passo "Prove della logica"
export TEST_RUNNER_ORA=$ORA TEST_RUNNER_FOTO="$PWD/foto-prova" TEST_RUNNER_TZ=Europe/Rome
esito=0
xcodebuild "${COMUNI[@]}" -only-testing:PerfTests -parallel-testing-enabled NO test-without-building > prova-logica.log 2>&1 || esito=1
grep -E "✘|✔ Test |error:|Test run|crash" prova-logica.log | grep -v "✔ Test " | sort -u | head -60 || true
echo "Riuscite: $(grep -c '✔ Test ' prova-logica.log || true)"
# QUALI: vuoto per tutte le pagine, "logica" per nessuna, oppure i nomi (ProveGiro ProveUso/testChat).
SOLO=()
for q in ${QUALI:-}; do SOLO+=("-only-testing:PerfUITests/$q"); done
[ ${#SOLO[@]} -gt 0 ] || SOLO=(-only-testing:PerfUITests)
if [ "${QUALI:-}" = logica ]; then exit $esito; fi
passo "Prove delle pagine"
# MINUTI: dopo quanto smettere, tenendo le foto fatte fin lì. Dove i minuti si contano.
if [ -n "${MINUTI:-}" ]; then (sleep $((MINUTI * 60)); echo "Tempo finito"; pkill -INT xcodebuild) & fi
xcodebuild "${COMUNI[@]}" "${SOLO[@]}" -parallel-testing-enabled NO -resultBundlePath prova.xcresult test-without-building 2>&1 \
  | tee prova-pagine.log | grep --line-buffered -iE "error: -|test case.*(passed|failed)|Executed|crash" || esito=1
# Il motivo e la riga di una prova che non passa: li sa solo l'archivio.
xcrun xcresulttool get test-results summary --path prova.xcresult --compact > prova-esiti.log 2>&1 || true
python3 - <<'PY' || true
import json
d = json.load(open("prova-esiti.log"))
print("Pagine:", d.get("passedTests"), "passate,", d.get("failedTests"), "fallite")
for f in d.get("testFailures", []): print("✘", f.get("testName"), "|", f.get("failureText", "")[:600])
PY
xcrun xcresulttool get test-results tests --path prova.xcresult --compact 2>/dev/null | grep -oE '"name":"[^"]*\.swift:[0-9]+:[^"]*"' | tee -a prova-esiti.log || true
curl -s "http://127.0.0.1:$PORTA/rest/v1/stato"; echo
xcrun simctl spawn "$UDID" log show --last 30m --style compact --predicate 'process == "Perf" AND messageType >= 16' 2>/dev/null | grep -vE "CoreAnalytics|WebKit" | tail -200 > prova-errori.log || true
# Le volte che le pagine non hanno risposto, con l'ora: si confronta con quella delle foto.
xcrun simctl spawn "$UDID" log show --last 70m --style compact --predicate 'subsystem == "perf.prova"' 2>/dev/null | grep FERMA > prova-ferma.log || true
echo "Pagine ferme: $(wc -l < prova-ferma.log) secondi"; tail -40 prova-ferma.log
ls ~/Library/Logs/DiagnosticReports/*Perf* 2>/dev/null && cp ~/Library/Logs/DiagnosticReports/*Perf* . || true
(cd foto-prova && zip -q0r ../foto-prova.zip .) || true
exit $esito
