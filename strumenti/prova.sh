#!/bin/bash
# Compila Perf per un iPhone simulato e la prova con dati inventati.
set -eo pipefail
cd "$(dirname "$0")/.."
command -v xcodegen >/dev/null 2>&1 || brew install -q xcodegen
xcodebuild -version
LIFE=$(sed -n 's/.*LIFE_COMMIT: \([0-9a-f]*\).*/\1/p' codemagic.yaml)
bash strumenti/prendi-life.sh "$LIFE"
# Il Mac di GitHub ha ancora l'SDK di iOS 26.
SDK=$(xcrun --sdk iphonesimulator --show-sdk-version)
[ "${SDK%%.*}" -ge 27 ] || sed -i '' 's/iOS: "27.0"/iOS: "26.0"/' iOS/project.yml
(cd iOS && xcodegen generate -q)
xcodebuild -project iOS/Perf.xcodeproj -scheme Perf -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build ARCHS=arm64 -IDEBuildingContinueBuildingAfterErrors=YES \
  CODE_SIGNING_ALLOWED=NO build 2>&1 | tee build.log | { grep -E "error:|BUILD|\*\*" | sort -u | head -80 || true; }
grep -q "BUILD SUCCEEDED" build.log
