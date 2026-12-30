#!/bin/zsh
# Runs every test on throwaway data. Your own log and the app you have open aren't touched.
# Pictures of every screen go to the folder given as the first argument.
cd "${0:A:h}/.."
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
OUT=${1:-$W/shots}; mkdir -p "$OUT" "$W/app"
F=(-O -enable-bare-slash-regex -target $(uname -m)-apple-macos15)
# The visual tests run inside a copy of the app with its own identity.
cp -R Sources Tools build.sh "$W/app/"; [[ -d .build-cache ]] && cp -R .build-cache "$W/app/"
cp Tests/Visual.swift "$W/app/Sources/"
sed -i '' 's/local.pomochat.app/local.pomochat.test/' "$W/app/build.sh"
sed -i '' 's/_con = StateObject(wrappedValue: Console(store: s))/let k = Console(store: s); _con = StateObject(wrappedValue: k); UITests.go(k)/' "$W/app/Sources/App.swift"
swiftc $F Sources/Core.swift Sources/Dance.swift Tests/main.swift -o "$W/unit" & a=$!
swiftc $F Sources/Core.swift Sources/Dance.swift Tests/stress/main.swift -o "$W/stress" & b=$!
"$W/app/build.sh" "$W/Test.app" >"$W/build.log" 2>&1 & c=$!
bad=0
wait $a || bad=1; wait $b || bad=1; wait $c || { bad=1; grep error "$W/build.log"; }
python3 Tests/samples.py "$W" 
B="$W/Test.app/Contents/MacOS/PomoChat"; pids=()
go() { perl -e 'alarm 100; exec @ARGV' "$@" -ApplePersistenceIgnoreState YES 2> >(grep -v ApplePersistence >&2) & pids+=($!); }
go "$W/unit"; go "$W/stress"
stress=(); for l in ko_KR ar_EG; do perl -e 'alarm 100; exec @ARGV' "$W/stress" -AppleLocale $l & stress+=($!); done
TZ=America/Santiago perl -e 'alarm 100; exec @ARGV' "$W/stress" & stress+=($!)
POMOCHAT_DATA="$W/live" UITEST=live NAME=Live go "$B"; wait $pids[3] || bad=1   # needs its window uncovered
POMOCHAT_DATA="$W/normal" UITEST=1 NAME=normal SHOTS="$OUT" SIZES=500x500,640x754,900x700,1100x640 go "$B"
POMOCHAT_DATA="$W/extreme" UITEST=1 NAME=extreme SHOTS="$OUT" SIZES=500x500,640x754,1040x600 go "$B"
POMOCHAT_DATA="$W/empty" UITEST=1 NAME=empty SHOTS="$OUT" SIZES=640x754,520x1000,1500x900 go "$B"
POMOCHAT_DATA="$W/dark" UITEST=1 NAME=dark SHOTS="$OUT" SIZES=500x500,640x754,900x700,1100x640 go "$B"   # starts light, then switches
for p in $pids[1] $pids[2] $pids[4] $pids[5] $pids[6] $pids[7] $stress; do wait $p || { r=$?; bad=1; (( r > 128 )) && echo "FAIL a test program crashed (code $r)"; }; done
(( bad )) && echo "Something failed." || echo "All tests passed."
exit $bad
