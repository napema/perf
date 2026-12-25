#!/bin/bash
# Compila, poi su due simulatori insieme prova l'app e ne fotografa le schermate
# con dati finti. Le foto finiscono in foto/.
set -euo pipefail
rm -rf foto /tmp/perf-foto prove-*.log; mkdir -p foto
OPZIONI=(-project App/Prism.xcodeproj -scheme Prism -configuration Debug -derivedDataPath build-prove
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=-)

read -r SIM TIPO SISTEMA < <(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
t = [(x["name"] == "iPhone 18 Pro", k, x["udid"], x["deviceTypeIdentifier"])
     for k in d if "iOS-27" in k for x in d[k] if x["name"].startswith("iPhone")]
_, sistema, udid, tipo = sorted(t)[-1]
print(udid, tipo, sistema)')
SIM2=$(xcrun simctl create "Perf 2" "$TIPO" "$SISTEMA")

# I simulatori si accendono mentre si compila.
accendi() {
  xcrun simctl boot "$1" || true
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 || true
}
accendi "$SIM" & A=$!
accendi "$SIM2" & B=$!
# I test dei punteggi non dipendono dall'app: girano intanto che si compila.
(cd Packages/WellnessKit && swift test --jobs 4) > punteggi.log 2>&1 & P=$!

INIZIO=$SECONDS
if ! xcodebuild build-for-testing "${OPZIONI[@]}" -destination "platform=iOS Simulator,id=$SIM" > foto.log 2>&1; then
  echo "NON COMPILA"
  grep -E "error:" foto.log | sort -u | head -60
  exit 1
fi
echo "Compilato in $((SECONDS - INIZIO)) s"
python3 strumenti/mancanti.py > mancanti.txt || true
wait $A $B || true

prova() {
  local nome=$1 sim=$2; shift 2
  xcodebuild test-without-building "${OPZIONI[@]}" -destination "platform=iOS Simulator,id=$sim" \
    -parallel-testing-enabled NO -resultBundlePath "build-prove/$nome.xcresult" "$@" > "prove-$nome.log" 2>&1
}
INIZIO=$SECONDS
STATO=0
prova uno "$SIM" -only-testing:PrismUITests/FotoUITests/testFotoPiene & A=$!
prova due "$SIM2" -only-testing:PrismTests -only-testing:PrismUITests/FotoUITests/testFotoVuote \
  -only-testing:PrismUITests/FotoUITests/testFotoScure -only-testing:PrismUITests/FotoUITests/testFotoPrimoAvvio & B=$!
wait $A || STATO=$?
wait $B || STATO=$?
echo "Provato in $((SECONDS - INIZIO)) s"
wait $P || { STATO=1; echo "PUNTEGGI FALLITI"; }
grep -E "error:|✘|Test run with|Executed" punteggi.log | sort -u | head -30 || true
grep -hE "error:|✘|Test run with|Test Case.*(passed|failed)|TEST EXECUTE|crashed" prove-*.log | sort -u | head -80 || true

ls /tmp/perf-foto/*.png | xargs -P 4 -I{} sh -c 'sips -Z 1100 -s format jpeg -s formatOptions 75 "$1" --out "foto/$(basename "$1" .png).jpg" > /dev/null' _ {}
swift strumenti/fogli.swift foto || echo "Fogli non riusciti"
ls foto | wc -l
exit $STATO
