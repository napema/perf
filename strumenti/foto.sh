#!/bin/bash
# Compila, poi su due simulatori insieme prova l'app e ne fotografa le schermate
# con dati finti. Le foto finiscono in foto/.
set -euo pipefail
rm -rf foto /tmp/perf-foto prove-*.log; mkdir -p foto
OPZIONI=(-project App/Prism.xcodeproj -scheme Prism -configuration Debug -derivedDataPath build-prove
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=-)

# Un battito ogni mezzo minuto: dice a che punto è, così un blocco si vede.
(
  while sleep 30; do
    echo "[$SECONDS s] compilati $(grep -cE '^SwiftCompile|^CompileC|^CompileMetal' foto.log 2>/dev/null), foto $(ls /tmp/perf-foto 2>/dev/null | wc -l | tr -d ' '), $(tail -1 foto.log 2>/dev/null | cut -c1-110)"
  done
) & BATTITO=$!
trap 'kill $BATTITO 2>/dev/null || true' EXIT

read -r SIM TIPO SISTEMA < <(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
t = [(x["name"] == "iPhone 18 Pro", k, x["udid"], x["deviceTypeIdentifier"])
     for k in d if "iOS-27" in k for x in d[k] if x["name"].startswith("iPhone")]
_, sistema, udid, tipo = sorted(t)[-1]
print(udid, tipo, sistema)')
echo "Simulatore $TIPO, $SISTEMA"
SIM2=$(xcrun simctl create "Perf 2" "$TIPO" "$SISTEMA")


INIZIO=$SECONDS
if ! xcodebuild build-for-testing "${OPZIONI[@]}" -destination "generic/platform=iOS Simulator" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO > foto.log 2>&1; then
  echo "NON COMPILA"
  grep -E "error:" foto.log | sort -u | head -60
  exit 1
fi
echo "Compilato in $((SECONDS - INIZIO)) s"
python3 strumenti/mancanti.py > mancanti.txt || true

# I test dei punteggi non dipendono dall'app: girano mentre i simulatori si accendono.
(cd Packages/WellnessKit && swift test --jobs 4) > punteggi.log 2>&1 & P=$!
accendi() {
  xcrun simctl boot "$1" || true
  perl -e 'alarm 300; exec @ARGV' xcrun simctl bootstatus "$1" -b > /dev/null || echo "Avvio lento: $1"
  xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 || true
}
accendi "$SIM" & A=$!
accendi "$SIM2" & B=$!
wait $A $B || true
echo "Simulatori accesi a $SECONDS s"

APP=build-prove/Build/Products/Debug-iphonesimulator/Prism.app
ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
mkdir -p /tmp/perf-foto

# Apre l'app su una pagina, la scatta, e segnala se è caduta. I test di
# interfaccia di Apple aspettano la fine delle animazioni, e qui non finiscono.
scatta() {
  local sim=$1 nome=$2; shift 2
  xcrun simctl launch --terminate-running-process "$sim" "$ID" "$@" \
    -checkin.quiet YES -AppleLanguages "(it)" -AppleLocale it_IT > /dev/null || echo "NON PARTE $nome"
  sleep 5
  xcrun simctl io "$sim" screenshot "/tmp/perf-foto/$nome.png" > /dev/null 2>&1 || echo "SENZA FOTO $nome"
  xcrun simctl spawn "$sim" launchctl list | grep -q "$ID" || echo "CADUTA $nome"
}

# Ogni pagina: nome, quante schermate in giù, argomenti.
PAGINE="oggi 4 -app.tab pulse
tendenze 2 -app.tab pulse -pulse.section trends
scopri 1 -app.tab pulse -pulse.section explore
sonno 3 -app.tab pulse -pulse.score sleep
recupero 2 -app.tab pulse -pulse.score recovery
sforzo 2 -app.tab pulse -pulse.score strain
stress 1 -app.tab pulse -pulse.score stress
energia 1 -app.tab pulse -pulse.score energy
corpo 3 -app.tab longevity
mente 1 -app.tab longevity -longevity.section mind
ambiente 1 -app.tab longevity -longevity.section environment
diario 1 -app.tab track
rituali 1 -app.tab track -track.section rituals
claude 0 -app.tab ask"

giro() {
  local sim=$1 tipo=$2 filtro=$3; shift 3
  echo "$PAGINE" | grep -E "$filtro" | while read -r nome giu argomenti; do
    for ((passo = 0; passo <= giu; passo++)); do
      # shellcheck disable=SC2086
      scatta "$sim" "$tipo-$nome-$passo" "$@" $argomenti -onboarding.completed YES -foto.scroll $((passo * 650)) < /dev/null
    done
  done
}

INIZIO=$SECONDS
STATO=0
(
  perl -e 'alarm 720; exec @ARGV' xcodebuild test-without-building "${OPZIONI[@]}" -destination "platform=iOS Simulator,id=$SIM" \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 120 \
    -only-testing:PrismTests > prove-app.log 2>&1
) & A=$!
(
  xcrun simctl install "$SIM2" "$APP"
  giro "$SIM2" pieno '.' -health.fixture YES
  giro "$SIM2" vuoto '^(oggi|corpo|claude) ' -health.empty YES
  xcrun simctl ui "$SIM2" appearance dark
  giro "$SIM2" scuro '^oggi ' -health.fixture YES
  xcrun simctl ui "$SIM2" appearance light
  n=0
  for passo in focus about connect ready; do
    scatta "$SIM2" "avvio-$n-$passo" -health.empty YES -onboarding.completed NO -onboarding.step $passo
    n=$((n + 1))
  done
) & B=$!
wait $A || STATO=$?
echo "Test finiti dopo $((SECONDS - INIZIO)) s"
wait $B || STATO=$?
echo "Provato in $((SECONDS - INIZIO)) s"
wait $P || { STATO=1; echo "PUNTEGGI FALLITI"; }
grep -E "error:|✘|Test run with|Executed" punteggi.log | sort -u | head -30 || true
grep -hE "error:|✘|Test run with|Test Case.*(passed|failed)|TEST EXECUTE|crashed" prove-*.log | sort -u | head -80 || true

ls /tmp/perf-foto/*.png | xargs -P 4 -I{} sh -c 'sips -Z 1100 -s format jpeg -s formatOptions 75 "$1" --out "foto/$(basename "$1" .png).jpg" > /dev/null' _ {}
swift strumenti/fogli.swift foto || echo "Fogli non riusciti"
ls foto | wc -l
exit $STATO
