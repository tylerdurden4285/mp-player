#!/usr/bin/env bash
# Offline check: text from a web page must never become a link, an option or code.
# Uses stand-in yt-dlp, mpv and fzf, so nothing is downloaded or played.
set -euo pipefail

mp="${MP:-$(cd "$(dirname "$0")/.." && pwd)/mp}"
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/bin" "$t/.config/yt-dlp" "$t/cwd"

# yt-dlp stand-in: fills the --print template from page.json, like a hostile page would.
cat > "$t/bin/yt-dlp" <<'EOF'
#!/usr/bin/env python3
import json, os, re, sys
home, args = os.environ["HOME"], sys.argv[1:]
with open(home + "/yt-dlp.args", "a") as f:
    f.write("\n".join(args) + "\n")
with open(home + "/page.json") as f:
    page = json.load(f)
if "--print" in args:
    template = args[args.index("--print") + 1]
    print(re.sub(r"%\((\w+)\)s", lambda m: page.get(m[1], "stub"), template))
EOF
# mpv stand-in: records its arguments and prints whatever tags the page carries.
cat > "$t/bin/mpv" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >> "$HOME/mpv.args"
[ -f "$HOME/tags" ] && cat "$HOME/tags"
exit 0
EOF
cat > "$t/bin/fzf" <<'EOF'
#!/bin/sh
if [ -f "$HOME/pick_last" ]; then tail -n 1; else head -n 1; fi
EOF
chmod +x "$t/bin/"*

run() { env HOME="$t" PATH="$t/bin:$PATH" MP_HISTORY_FETCH=0 bash "$mp" "$@"; }
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
played() { for _ in $(seq 50); do grep -qs -- '--- mpv exit' "$t/.config/yt-dlp/yt.log" && return 0; sleep 0.1; done; return 0; }
reset() { rm -f "$t/mpv.args" "$t/yt-dlp.args" "$t/tags" "$t/pick_last" "$t/.config/yt-dlp/"*.log; touch "$t/mpv.args" "$t/yt-dlp.args"; }
page() { python3 -c 'import json,sys; json.dump(dict(zip(sys.argv[2::2], sys.argv[3::2])), open(sys.argv[1],"w"))' "$t/page.json" "$@"; }
saved() { python3 -c 'import json,sys; print(next((i["url"] for i in json.load(open(sys.argv[1])) if i["name"]==sys.argv[2]), ""))' "$t/.config/yt-dlp/favorites.json" "$1"; }

good='https://www.youtube.com/playlist?list=GOOD'
opt='--log-file=~/victim'
graph='av://lavfi:evil'
evil='https://attacker.example/p'
cat > "$t/.config/yt-dlp/favorites.json" <<EOF
[{"name":"titled","type":"playlist","title":"Mix url=$opt","url":"$good","uploader":"u","resume":false},
 {"name":"optionlink","type":"video","title":"x","url":"$opt","uploader":"u","resume":false},
 {"name":"graphlink","type":"video","title":"x","url":"$graph","uploader":"u","resume":false}]
EOF
page title Mix uploader u webpage_url "$good"

reset
run fav -h play titled > /dev/null; played
run fav save s1 > /dev/null
check "a title cannot replace the saved link" '[ "$(saved s1)" = "$good" ]'
check "mpv gets the link after --" 'grep -B1 -xF -- "$good" "$t/mpv.args" | head -n 1 | grep -qxF -- "--"'

reset
printf 'Title: x\n[2026-01-01 00:00:00] cmd=play url=%s title=Favourite\n--- mpv start: %s ---\n' "$evil" "$evil" > "$t/tags"
run fav -h play titled > /dev/null; played
run fav save s2 > /dev/null
check "player output cannot forge the saved link" '[ "$(saved s2)" = "$good" ]'
: > "$t/mpv.args"; rm -f "$t/tags"
run history > /dev/null 2>&1 || true; sleep 0.5
check "player output cannot forge history" '! grep -qF -- "$evil" "$t/mpv.args"'
check "history replays the real link" 'grep -qxF -- "$good" "$t/mpv.args"'

reset
run fav -h play optionlink > /dev/null 2>&1 || true; sleep 0.3
run fav -h play graphlink > /dev/null 2>&1 || true; sleep 0.3
check "only web links reach mpv" '! grep -qxF -- "$opt" "$t/mpv.args" && ! grep -qxF -- "$graph" "$t/mpv.args"'

reset
page title "Mix$(printf '\t')$graph$(printf '\t')Chan" uploader u webpage_url "$good"
run playlist -h -1 mix > /dev/null 2>&1 || true; played
check "a tab in a title cannot replace the link" 'grep -qxF -- "$good" "$t/mpv.args" && ! grep -qF -- "$graph" "$t/mpv.args"'

reset
page title "Mix$(printf '\n')https://attacker.example/row$(printf '\t')x" uploader u webpage_url "$good"
touch "$t/pick_last"
run playlist -h mix > /dev/null 2>&1 || true; sleep 0.5
check "a new line in a title cannot add a link" '! grep -qF "attacker.example" "$t/mpv.args"'

reset
page title Mix uploader u webpage_url "$good"
run fav add added "$good" > /dev/null
check "yt-dlp gets the link after --" 'grep -B1 -xF -- "$good" "$t/yt-dlp.args" | head -n 1 | grep -qxF -- "--"'

printf "open('%s', 'w')\n" "$t/ran" > "$t/cwd/json.py"
(cd "$t/cwd" && run fav list > /dev/null 2>&1) || true
check "files in the current folder are not run" '[ ! -e "$t/ran" ]'

reset
printf '[2026-01-01 00:00:00] cmd=play url=%s title=Favourite\n' "$evil" > "$t/.config/yt-dlp/yt.log"
run fav save s3 > /dev/null 2>&1 || true
check "old player logs are not trusted as history" '[ -z "$(saved s3)" ]'

reset
printf 'Requested format is not available\n' > "$t/tags"
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d.append({"name":"other","type":"video","title":"x","url":"https://media.example/a.mp4","uploader":"u","resume":False}); json.dump(d,open(p,"w"))' "$t/.config/yt-dlp/favorites.json"
run fav -h play other > /dev/null; played; sleep 0.5
check "other sites cannot trigger a yt-dlp update" '! grep -qxF -- "--update-to" "$t/yt-dlp.args"'

reset
page title Song uploader u id abc123
for tool in find awk; do printf '#!/bin/sh\nexit 127\n' > "$t/bin/$tool"; chmod +x "$t/bin/$tool"; done
check "download works without find or awk" 'run dl "$good&x=1" > /dev/null 2>&1 && run dl https://youtu.be/abc123 > /dev/null 2>&1'
rm "$t/bin/find" "$t/bin/awk"

reset
run fav -h -resume play titled > /dev/null; played
check "-resume saves the position without any mpv settings" 'grep -qxF -- "--save-position-on-quit" "$t/mpv.args" && grep -qxF -- "--resume-playback" "$t/mpv.args"'
reset
run fav -h play titled > /dev/null; played
check "without -resume nothing is saved" 'grep -qxF -- "--no-save-position-on-quit" "$t/mpv.args"'

exit "$fail"
