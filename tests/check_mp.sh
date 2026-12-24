#!/usr/bin/env bash
# Offline check: text from a web page must never reach mpv or yt-dlp as an option.
# Uses stand-in yt-dlp, mpv and fzf, so nothing is downloaded or played.
set -euo pipefail

mp="${MP:-$(cd "$(dirname "$0")/.." && pwd)/mp}"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/.config/yt-dlp"

for tool in yt-dlp mpv; do
    printf '#!/bin/sh\nprintf "%%s\\n" "$@" >> "%s/%s.args"\necho stub\n' "$t" "$tool" > "$t/bin/$tool"
done
printf '#!/bin/sh\nhead -n 1\n' > "$t/bin/fzf"
chmod +x "$t/bin/"*

run() { env HOME="$t" PATH="$t/bin:$PATH" bash "$mp" "$@"; }
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
wait_for() { for _ in $(seq 50); do grep -qs -- "$1" "$2" && return 0; sleep 0.1; done; return 1; }

good='https://www.youtube.com/playlist?list=GOOD'
bad='--log-file=~/victim'
cat > "$t/.config/yt-dlp/favorites.json" <<EOF
[{"name":"titled","type":"playlist","title":"Mix url=$bad","url":"$good","uploader":"u","resume":false},
 {"name":"poisoned","type":"video","title":"x","url":"$bad","uploader":"u","resume":false}]
EOF

run fav -h play titled
wait_for 'list=GOOD' "$t/mpv.args"
run fav save saved > /dev/null
saved=$(python3 -c 'import json,sys; print([i["url"] for i in json.load(open(sys.argv[1])) if i["name"]=="saved"][0])' "$t/.config/yt-dlp/favorites.json")
check "a title cannot replace the saved link" '[ "$saved" = "$good" ]'

: > "$t/mpv.args"
run fav -h play poisoned
wait_for 'log-file' "$t/mpv.args"
check "mpv gets the link after --" 'grep -B1 -xF -- "$bad" "$t/mpv.args" | head -n 1 | grep -qxF -- "--"'

: > "$t/yt-dlp.args"
run fav add added "$good" > /dev/null
check "yt-dlp gets the link after --" 'grep -B1 -xF -- "$good" "$t/yt-dlp.args" | head -n 1 | grep -qxF -- "--"'

exit "$fail"
