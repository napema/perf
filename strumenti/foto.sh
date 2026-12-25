#!/bin/bash
# Fotografa ogni schermata nel simulatore, con dati finti. Le foto finiscono in foto/.
set -euo pipefail
rm -rf foto /tmp/perf-foto; mkdir -p foto
SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
t = [(k, x["name"], x["udid"]) for k in d if "iOS-27" in k for x in d[k] if x["name"].startswith("iPhone")]
t.sort(key=lambda x: (x[1] == "iPhone 18 Pro", x[0]))
print(t[-1][2])')
xcrun simctl boot "$SIM" || true
xcrun simctl bootstatus "$SIM" -b > /dev/null
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 || true
STATO=0
xcodebuild test -project App/Prism.xcodeproj -scheme Prism -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build-prove \
  -only-testing:PrismUITests/FotoUITests -only-testing:PrismTests -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- \
  > foto.log 2>&1 || STATO=$?
grep -E "error:|✘|Test run with|Test Case.*(passed|failed)|TEST (SUCCEEDED|FAILED)|crashed" foto.log | sort -u | head -60 || true
for f in /tmp/perf-foto/*.png; do sips -Z 1100 -s format jpeg -s formatOptions 75 "$f" --out "foto/$(basename "${f%.png}").jpg" > /dev/null; done
swift strumenti/fogli.swift foto || echo "Fogli non riusciti"
ls foto | wc -l
python3 strumenti/mancanti.py > mancanti.txt || true
exit $STATO
