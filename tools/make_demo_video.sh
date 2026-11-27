#!/bin/zsh
# Records the scripted tour of the real app with fictional demo data and renders docs/demo.mp4.
#   ./tools/make_demo_video.sh ["footer text"]                        music + sound effects
#   VOICE="Ava (Premium)" ./tools/make_demo_video.sh ["footer text"]  adds narration from tools/narration.json
# VOICE is any voice listed by `say -v '?'`.
# Needs nothing but Xcode's command line tools. Your real data is never touched.
set -e
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
./build.sh >/dev/null
mkdir -p "$WORK/data" docs
python3 -W ignore tools/demo_data.py "$WORK/data" >/dev/null
mkdir -p "$WORK/vo"
NARRATION='{}'
if [ -n "$VOICE" ]; then
echo "Recording narration…"
NARRATION=$(python3 - "$WORK/vo" "$VOICE" <<'PY'
import json, re, subprocess, sys
out, voice = sys.argv[1], sys.argv[2]
lines = json.load(open("tools/narration.json"))
durations = {}
for key, text in lines.items():
    path = f"{out}/{key}.aiff"
    subprocess.run(["say", "-v", voice, "-r", "176", "-o", path, text], check=True)
    info = subprocess.run(["afinfo", path], capture_output=True, text=True).stdout
    durations[key] = float(re.search(r"estimated duration: ([\d.]+)", info).group(1))
print(json.dumps(durations))
PY
)
fi
echo "Recording tour (slow motion)…"
BUDGETPLANNER_DATA_DIR="$WORK/data" MILEAGE_DEMO_TOUR=1 MILEAGE_DEMO_LOG="$WORK/marks.json" \
  MILEAGE_DEMO_SLOWMO=2.5 MILEAGE_DEMO_NARRATION="$NARRATION" \
  MILEAGE_DEMO_CAPTURE="$WORK/raw.mov" MILEAGE_WINDOW=1440x900 ./Mileage.app/Contents/MacOS/Mileage >/dev/null 2>&1
echo "Composing video…"
cp tools/compose.swift "$WORK/main.swift"
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos14.0 "$WORK/main.swift" tools/audio.swift \
  Sources/Logo.swift Sources/Theme.swift Sources/Scale.swift Sources/Models.swift -o "$WORK/compose"
"$WORK/compose" "$WORK/raw.mov" "$WORK/marks.json" docs/demo.mp4 "$WORK/vo" "${1:-Built with Swift, SwiftUI & Swift Charts}"
rm -rf "$WORK"
