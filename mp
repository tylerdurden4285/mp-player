#!/usr/bin/env bash
# mp - single command for yt-dlp music workflow
# Version: 1.4.0

set -euo pipefail

# ── dependency checks ────────────────────────────────────────────────
for dep in yt-dlp mpv fzf python3; do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "Error: Required dependency '$dep' is not installed or not in PATH." >&2
        exit 1
    fi
done

VERSION="1.4.0"
CONFIG_DIR="${HOME}/.config/yt-dlp"
ENV_FILE="${CONFIG_DIR}/ytmusic.env"
[[ -f "$ENV_FILE" ]] && source "$ENV_FILE"

YT_OLLAMA_MODEL="${YT_OLLAMA_MODEL:-deepseek-v4-flash:cloud}"
YT_DOWNLOAD_DIR="${YT_DOWNLOAD_DIR:-${HOME}/Music/yt-dlp}"
YT_OLLAMA_DISABLE="${YT_OLLAMA_DISABLE:-0}"
DEBUG="${YT_DEBUG:-0}"
LOG_FILE="${YT_LOG_FILE:-${CONFIG_DIR}/yt.log}"
# written only by mp itself, so text from players and web pages cannot forge entries
PLAY_FILE="${CONFIG_DIR}/history.log"
FAV_FILE="${CONFIG_DIR}/favorites.json"
HIST_TITLES_FILE="${CONFIG_DIR}/history-titles.json"
mkdir -p "$(dirname "$LOG_FILE")" "$CONFIG_DIR"

# Keep log file bounded to prevent performance degradation in history/fav
if [[ -f "$LOG_FILE" ]] && [[ $(stat -c%s "$LOG_FILE" 2>/dev/null || echo 0) -gt 10485760 ]]; then
    tail -n 10000 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv -f "${LOG_FILE}.tmp" "$LOG_FILE"
fi

# ── help / version / man ─────────────────────────────────────────────

show_help() {
    cat <<'EOF'
Usage: mp [flags] <query|url>
       mp <dl|url|playlist|fav|history> [args]

Subcommands:
  dl            download audio to ~/Music/yt-dlp
  url           print the resolved URL
  playlist      search YouTube for a playlist (see: mp playlist --help)
  fav           manage favorites (playlist/video bookmarks)
  history       browse and replay recently played items

Flags:
  -1, --first       auto-select first result (skip fzf)
  -h, --headless    headless mode (no mpv GUI window)
  -v, --video, --vid
                    stream video instead of audio-only
  -pl, --playlist   search YouTube for a playlist instead of a video
  -d, --dl, --download  download instead of play (playlist mode)
  -ai               enable ollama query expansion + tagging
  -resume, --resume
                     resume mode: remember playback position (podcasts,
                     audiobooks, playlists, anything). Aliases kept for
                     old habits: -pod, --podcast, -book, --audiobook ...

Global flags:
  --help            show this help (per subcommand: e.g. mp playlist --help)
  --version         show version
  --man             show full manpage-style help
  --logs            tail the mpv log file

Flags go after the subcommand: "mp fav -h play x", not "mp -h fav play x".

While playing:
  window keys     space pause, arrows seek, 9/0 volume, m mute,
                  < > previous/next, q quit, Q quit and remember
  pkill mpv       stop playback started with -h (stops every mpv)

Favorites:
  mp fav list                       list saved favorites
  mp fav playlist "query"           search playlists, save selected
  mp fav video "query"              search videos, save selected
  mp fav play <name>                play a favorite
  mp fav add <name> <url>           add a URL directly as a favorite
  mp fav save [name]                save currently/last playing (no URL needed)
  mp fav remove <name>              remove a favorite
  mp fav rename <old> <new>         rename a favorite

Examples:
  mp "foo fighters"                    # search YouTube + fzf, play in mpv
  mp https://rumble.com/v/some-video   # play a single Rumble video directly
  mp -v https://rumble.com/c/Channel   # play a Rumble channel as a playlist
  mp -1 "foo fighters pretender"       # auto-play first result
  mp -h "foo fighters pretender"       # headless (no window)
  mp dl "foo fighters pretender"            # download
  mp url "foo fighters pretender"           # print URL only
  mp -1 -ai "the pretender"            # AI query + auto-play
  mp playlist "lofi hip hop"           # search + auto-play playlist
  mp dl playlist "best of 90s"              # search + auto-download playlist
  mp playlist -1 "lofi hip hop"             # auto-play first playlist
  mp playlist -1 -d "workout music"         # auto-download first playlist
  mp playlist "play classic jazz"           # search + play playlist directly
  mp fav playlist "heilung"                # search playlists, save favorite
  mp fav save morning ritual               # save what is playing (no URL needed)
  mp fav play morning ritual               # play saved favorite
  mp history                               # replay something you played before
  mp -resume https://youtu.be/ID            # continue where you stopped
  mp dl https://youtu.be/ID                 # download a link
  mp dl morning ritual                      # download a saved favorite
  mp --logs                                 # see why something did not play
EOF
}

show_version() {
    echo "mp $VERSION"
}

show_man() {
    cat <<'EOF'
MP(1)                           mp 1.4.0                          MP(1)

NAME
       mp - search, play, and download music from YouTube

SYNOPSIS
       mp [ flags ] <query|url>
       mp dl [ flags ] <query|url>
       mp url [ flags ] <query|url>
       mp playlist [ flags ] <query>
       mp fav <subcommand> [ ... ]
       mp history

DESCRIPTION
       mp wraps yt-dlp, fzf, and mpv into a single command for
       finding and consuming music from YouTube.

       Queries are searched via yt-dlp. Results are presented in
       fzf for interactive selection, unless -1 is used to
       auto-select the first match.

       By default, mp streams the audio through mpv.

       Arguments accept many variations (e.g. -h, --h, -headless,
       --headless) so exact spelling is not required. Note that -h
       is headless, not help; help is always --help.

PER-SUBCOMMAND HELP
       Every subcommand has focused help. Run --help after it:

              mp playlist --help         mp dl --help
              mp url --help              mp fav --help
              mp fav save --help         mp fav add --help

SUBCOMMANDS
       dl      Download best-audio to ~/Music/yt-dlp/.
               Playlists are saved into a subfolder.

       url     Resolve the query and print the YouTube URL.

       playlist
               Search YouTube for playlists using the playlist filter.
               Defaults to playing the selected playlist. Add -d
               to download instead. You can also prefix the query
               with "play ", "dl ", or "url " to override the
               default action for that single query.

       fav     Manage saved favorites (bookmarked playlists or
               videos). Subcommands: list, playlist, video, add,
               save, play, remove, rename.

       history
               Replay something you played before: lists up to the
               last 50 distinct played items (newest first), pick
               one with fzf to play it. Built from history.log.
               Titles come from the log, a title cache, or a
               bounded fresh lookup on YouTube (cached after the
               first fetch).

FLAGS
       -1, --first
               Skip fzf. Use the first search result.

       -h, --headless
               Stream without opening the mpv window. Use this for
               background listening.

       -v, --video, --vid
               Stream video+audio instead of audio-only.
               For playback and "playlist" subcommands.

       -d, --dl, --download
               For "playlist" only. Download the selected playlist
               instead of playing it.

       -ai     Enable ollama AI features:
               • Query expansion (rewrites vague queries)
               • Metadata tagging on download

       --help  Show brief help.

       --version
               Show version string.

       --logs  Tail the mpv log file in real time.

       --man   Show this manpage.

       -pl, --playlist
               Search for a playlist instead of a single video.

       -resume, --resume
               Start where you stopped last time, and remember the
               position again when you quit. Old aliases: -pod,
               --podcast, -book, --audiobook.

       Flags go after the subcommand word. "mp -h fav play x"
       searches for those words; write "mp fav -h play x".

EXAMPLES
       mp "lofi hip hop"              search, pick, play
       mp -1 -h "lofi hip hop"        play the first result, no window
       mp -v "big buck bunny"         watch the video
       mp https://youtu.be/ID         play a link
       mp -resume https://youtu.be/ID continue a long recording
       mp dl https://youtu.be/ID      download the audio of a link
       mp dl -pl "lofi hip hop"       download a whole playlist
       mp fav save focus music        save the last thing played
       mp fav play focus music        play it again
       mp focus music                 short form of the same
       mp dl focus music              download a favorite
       mp history                     pick from recent plays

PLAYBACK CONTROL
       In the mpv window: space pause, left/right seek, up/down
       longer seek, 9/0 volume, m mute, < and > previous and next
       playlist entry, q quit, Q quit and remember the position.

       Without a window (-h) playback continues in the background.
       Stop it with "pkill mpv", which stops every mpv you run.

       Playing a playlist is limited to its first 50 entries.
       Downloading a playlist fetches all of them.

TROUBLESHOOTING
       mp --logs                      follow the player messages
       yt-dlp -U                      update yt-dlp
       YT_DEBUG=1 mp url -1 "x"       show what a search returns

CONFIGURATION
       ~/.config/yt-dlp/ytmusic.env
               YT_OLLAMA_MODEL     ollama model name
               YT_OLLAMA_DISABLE   set to 1 to disable AI
               YT_DOWNLOAD_DIR     target download directory
               YT_LOG_FILE         player log file
               YT_DEBUG            set to 1 for debug lines

       ~/.config/yt-dlp/favorites.json
               Saved favorites (name, type, title, url, uploader).

       ~/.config/yt-dlp/yt.log
               Searches and player messages.

       ~/.config/yt-dlp/history.log
               One line per playback; used by history and fav save.

       ~/.config/yt-dlp/history-titles.json
               History title cache (url to title; "" marks entries
               known to have no title).

FAVORITES
       Save playlists or individual videos under custom names for
       quick replay without searching again.

       list    Print all saved favorites.
       playlist <query>
               Search for playlists, let you pick one with fzf,
               then prompt for a name to save under.
       video <query>
               Search for individual videos, let you pick one
               with fzf, then prompt for a name to save under.
       add <name> <url>
               Save a specific URL (like a Rumble channel) as a favorite directly.
       save [name]
               Save what is currently (or last) playing. The URL is
               harvested from the play log, so you never copy one.
               Works for playlists, videos, and Rumble channels.
       play <name>
               Resolve the saved URL and play it immediately.
       remove <name>
               Delete a favorite entry.
       rename <old> <new>
               Change the name of a saved favorite.

HISTORY
       history
               List up to the last 50 distinct items you started
               with mp, newest first, and pick one with fzf to
               replay it. Titles are shown from the play log, the
               title cache, or a bounded fresh lookup on YouTube
               (MP_HISTORY_FETCH per run, default 3, 25s timeout,
               cached after the first fetch); entries still unknown
               fall back to their URL. Replays log their title, so
               the listing stays readable. Pass -resume (old alias
               -pod) to make the replay resume where you stopped.

       MP_HISTORY_FETCH
               Max fresh title lookups mp history performs per run
               (default 3). Set to 0 to skip all fetching.

DEPENDENCIES
       Required: yt-dlp, mpv, fzf, python3, ffmpeg (downloads), a
       JavaScript runtime for YouTube (deno or node).
       Optional: ollama (-ai).

FILES
       ~/.local/bin/mp
       ~/.config/yt-dlp/ytmusic.env
       ~/.config/yt-dlp/favorites.json
       ~/Music/yt-dlp/
EOF
}

# ── per-subcommand help ──────────────────────────────────────────────

show_help_play() {
    cat <<'EOF'
mp play - search YouTube and play the result in mpv

Usage: mp [flags] <query|url>

Flags:
  -1, --first       auto-select the first result (skip fzf)
  -h, --headless    no mpv window (background listening)
  -v, --video       stream video instead of audio-only
  -pl, --playlist   search for a playlist instead of a video
  -ai               ollama query expansion (needs ollama installed)
  -resume, --resume remember playback position (resume mode)

Examples:
  mp "foo fighters"                   # search + fzf, play in mpv
  mp https://rumble.com/v/some-video  # play a URL directly
  mp -1 "foo fighters pretender"      # auto-play the first result
  mp -h "lofi beats"                  # headless playback
  mp -pl "lofi hip hop"               # search and play a playlist

Note: -h is headless, not help. Use --help for help.
Full manual: mp --man
EOF
}

show_help_url() {
    cat <<'EOF'
mp url - resolve a query (or favorite) and print the URL only

Usage: mp url [flags] <query|url>

Flags:
  -1, --first       auto-select the first result (skip fzf)
  -ai               ollama query expansion
  -pl, --playlist   resolve a playlist search instead

Examples:
  mp url "foo fighters pretender"   # print the YouTube URL
  mp url https://youtu.be/xyz       # print the URL as-is
  mp url morning ritual             # print a favorite's URL
  mp url -pl "lofi hip hop"         # print a playlist URL

Note: -h is headless, not help. Use --help for help.
Full manual: mp --man
EOF
}

show_help_dl() {
    cat <<'EOF'
mp dl - download audio to ~/Music/yt-dlp

Usage: mp dl [flags] <query|url>

Flags:
  -1, --first       auto-select the first result (skip fzf)
  -ai               query expansion + artist/title tags (ollama, ffmpeg)
  -pl, --playlist   search for a playlist and download it

Notes:
  Playlists are saved into a subfolder named after the playlist.
  "mp dl playlist <query>" is equivalent to "mp playlist -d <query>".

Examples:
  mp dl "foo fighters pretender"    # download one track
  mp dl https://youtu.be/xyz        # download a link
  mp dl morning ritual              # download a saved favorite
  mp dl playlist "best of 90s"      # search + download a playlist
  mp dl -1 "pretender"              # no fzf, first result
  mp dl -1 -ai "pretender"          # auto-tag the download

Note: -h is headless, not help. Use --help for help.
Full manual: mp --man
EOF
}

show_help_playlist() {
    cat <<'EOF'
mp playlist - search YouTube for a playlist, then play / download / print

Usage: mp playlist [flags] <query>

Flags:
  -1, --first       auto-select the first playlist (skip fzf)
  -h, --headless    no mpv window (with play)
  -v, --video       stream video instead of audio-only (with play)
  -d, --dl          download the selected playlist instead of playing
  -resume, --resume resume mode (remember playback position)

Inline action prefixes (put them at the start of the query):
  play / p          play the selected playlist
  dl / d            download the selected playlist
  url / u           print the playlist URL instead of playing

Examples:
  mp playlist "lofi hip hop"         # search + play playlist
  mp playlist -1 "workout music"     # auto-play the first playlist
  mp playlist -1 -d "workout music"  # auto-download the first playlist
  mp playlist "dl best of 90s"       # download via inline prefix
  mp playlist "url classic jazz"     # print the playlist URL

Note: -h is headless, not help. Use --help for help.
Full manual: mp --man
EOF
}

show_help_fav() {
    cat <<'EOF'
mp fav - save, replay, and manage bookmarks (playlists or videos)

Usage: mp fav <subcommand> [args]

Subcommands:
  list                    list saved favorites
  playlist <query>        search playlists, pick one, save it
  video <query>           search videos, pick one, save it
  add <name> <url>        save a URL directly (fetches title/uploader)
  save [name]             save what is currently/last playing (URL comes
                          from the play log - no copying needed)
  play <name>             play a saved favorite
  remove <name>           delete a favorite
  rename <old> <new>      rename a favorite

Per-subcommand help: mp fav <subcommand> --help

Examples:
  mp fav playlist "heilung"        # search playlists, save the pick
  mp fav save morning ritual       # save the playing playlist
  mp fav play morning ritual       # replay it later
  mp fav -resume save audiobook    # save with resume position on

Note: -h is headless, not help. Use --help for help.
Full manual: mp --man
EOF
}

show_help_fav_list() {
    cat <<'EOF'
mp fav list - print all saved favorites

Usage: mp fav list

Also accepts: l, ls, show. "mp fav" alone does the same thing.

Full manual: mp --man
EOF
}

show_help_fav_playlist() {
    cat <<'EOF'
mp fav playlist - search YouTube playlists and save the pick as a favorite

Usage: mp fav playlist [-resume] <query>

Same playlist search as "mp playlist". fzf-pick one, then give it a
name to save under. -resume marks it resume-mode at save time
(old alias: -pod).

Examples:
  mp fav playlist "heilung"
  mp fav -resume playlist "history lectures"

Full manual: mp --man
EOF
}

show_help_fav_video() {
    cat <<'EOF'
mp fav video - search YouTube videos and save the pick as a favorite

Usage: mp fav video [-ai] [-resume] <query>

Same video search as plain "mp" (yt-dlp search, fzf pick), then a name
to save under. -ai expands a vague query via ollama before searching.

Examples:
  mp fav video "pretender live"
  mp fav -ai -resume video "focus study music"

Full manual: mp --man
EOF
}

show_help_fav_add() {
    cat <<'EOF'
mp fav add - save a URL directly as a favorite

Usage: mp fav add <name> <url>

Type (video or playlist) is detected from the URL; a playlist is any
playlist link, or a Rumble channel/user/playlist URL. Title and
uploader are fetched via yt-dlp.

Examples:
  mp fav add "Morning Mix" https://www.youtube.com/playlist?list=PL...
  mp fav add "Rumble Tech" https://rumble.com/c/Channel

Full manual: mp --man
EOF
}

show_help_fav_save() {
    cat <<'EOF'
mp fav save - save the currently (or last) playing item as a favorite

Usage: mp fav save [-resume] [name]

Grabs the URL of the most recently started playback from the play log
(~/.config/yt-dlp/history.log). You never need to copy the URL. It then
fetches the title/uploader and saves it, like "mp fav add" would.
Omit the name and it prompts for one. Works for anything mp started:
playlists, videos, Rumble channels.

If the name already exists you get an error instead of an overwrite.
The item saved is the last thing you played, not necessarily what is
still open - check the "Last played:" line it prints.

Aliases: now, current

Examples:
  mp fav save morning ritual      # save playing playlist under a name
  mp fav save                     # prompts for a name
  mp fav -resume save audiobook   # mark as resume-mode

Full manual: mp --man
EOF
}

show_help_fav_play() {
    cat <<'EOF'
mp fav play - play a saved favorite

Usage: mp fav play [flags] <name>

Playlist favorites get the same audio/playlist options as a normal
play (video with -v, headless with -h). If the favorite was saved
with -resume (old alias: -pod), playback resumes where you left
off; -resume here forces resume even if it was not marked at
save time.

Example:
  mp fav play morning ritual

Full manual: mp --man
EOF
}

show_help_fav_remove() {
    cat <<'EOF'
mp fav remove - delete a saved favorite

Usage: mp fav remove <name>

Also accepts: rm, r, delete, del

Example:
  mp fav remove "old playlist"

Full manual: mp --man
EOF
}

show_help_fav_rename() {
    cat <<'EOF'
mp fav rename - rename a saved favorite

Usage: mp fav rename <old> <new>

Fails if <new> is already taken.

Example:
  mp fav rename "Morning Mix" "Morning Ritual"

Full manual: mp --man
EOF
}

show_fav_sub_help() {
    case "$1" in
        list|l|ls|show)           show_help_fav_list ;;
        playlist|pl)              show_help_fav_playlist ;;
        video|v|vid)              show_help_fav_video ;;
        add|a|create|new)         show_help_fav_add ;;
        save|now|current)         show_help_fav_save ;;
        play|p|start)             show_help_fav_play ;;
        remove|rm|r|delete|del)   show_help_fav_remove ;;
        rename|mv|move)           show_help_fav_rename ;;
        ""|--help)                show_help_fav ;;
        *)
            echo "Unknown fav subtopic: $1 - showing fav overview."
            echo
            show_help_fav
            ;;
    esac
}

# ── arg parsing ──────────────────────────────────────────────────────

parse_args() {
    local args=("$@")
    USE_AI=false
    FIRST=false
    HEADLESS=false
    VIDEO=false
    DOWNLOAD=false
    RESUME=false
    SEARCH_PLAYLIST=false
    RESOLVED_TITLE=""
    local query_parts=()

    for arg in "${args[@]}"; do
        case "$arg" in
            -ai|--ai)                    USE_AI=true ;;
            -1|--1|-first|--first)       FIRST=true ;;
            -h|--h|-headless|--headless) HEADLESS=true ;;
            -v|--v|-video|--video|-vid|--vid) VIDEO=true ;;
            -pl|--playlist|-playlist)    SEARCH_PLAYLIST=true ;;
            -d|--d|-dl|--dl|-download|--download) DOWNLOAD=true ;;
            -resume|--resume|-pod|--pod|-podcast|--podcast|-speaker|--speaker|-spoken|--spoken|-speak|--speak|-book|--book|-books|--books|-audiobook|--audiobook) RESUME=true ;;
            *) query_parts+=("$arg") ;;
        esac
    done

    QUERY="${query_parts[*]}"
}

# ── logging ──────────────────────────────────────────────────────────

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG_FILE"
}

# record_play <cmd> <url> <resume> <title>: one line per playback
record_play() {
    local title="${4//[$'\r\n']/ }"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] cmd=$1 url=$2 headless=$HEADLESS video=$VIDEO resume=$3 title=$title" >> "$PLAY_FILE"
}


run_mpv_auto_update() {
    local target_url="$1"
    shift
    local args=("$@")
    
    local run_cmd=()
    if [[ "$HEADLESS" == true ]]; then
        run_cmd=(mpv "${args[@]}" --no-video --msg-level=statusline=no --cache=yes --demuxer-readahead-secs=30)
    else
        run_cmd=(mpv --force-window=immediate --msg-level=statusline=no --cache=yes --demuxer-readahead-secs=30 "${args[@]}")
    fi
    
    (
        echo "--- mpv start: $target_url ---" >> "$LOG_FILE"
        t0=$(date +%s)
        rc=0
        "${run_cmd[@]}" -- "$target_url" >> "$LOG_FILE" 2>&1 || rc=$?
        echo "--- mpv exit: rc=$rc ---" >> "$LOG_FILE"
        
        # Watchdog. YouTube intermittently 403s or hands yt-dlp format
        # sets with no audio ("Requested format is not available").
        # Rescue only a true failure: error in the log tail, no audio
        # pipeline ever started (no "AO: " line), and the session ended
        # fast. A healthy session that hiccuped on one playlist item is
        # left alone - no surprise replay after you quit.
        reason=""
        # only for the supported sites: a media file's tags can spell out these errors
        if ! [[ "$target_url" =~ ^https://([a-z]+\.)?(youtube\.com|youtu\.be|rumble\.com)/ ]]; then
            :
        elif tail -n 20 "$LOG_FILE" | grep -aq "HTTP error 403 Forbidden" \
                && ! tail -n 40 "$LOG_FILE" | grep -aq '^AO: ' \
                && (( $(date +%s) - t0 < 120 )); then
            reason="403 error"
        elif tail -n 40 "$LOG_FILE" | grep -aq "Requested format is not available" \
                && ! tail -n 40 "$LOG_FILE" | grep -aq '^AO: ' \
                && (( $(date +%s) - t0 < 120 )); then
            reason="extraction failure"
        fi
        if [[ -n "$reason" ]]; then
            echo "[$(date '+%Y-%m-%d %H:%M:%S')] Auto-updating yt-dlp to nightly due to $reason..." >> "$LOG_FILE"
            yt-dlp --update-to nightly >> "$LOG_FILE" 2>&1 || true
            echo "--- mpv retry start: $target_url ---" >> "$LOG_FILE"
            "${run_cmd[@]}" -- "$target_url" >> "$LOG_FILE" 2>&1 || rc=$?
            echo "--- mpv retry exit: rc=$rc ---" >> "$LOG_FILE"
        fi
    ) & disown
}

log_mpv() {
    local url="$1"
    shift
    echo "--- mpv start: $url ---" >> "$LOG_FILE"
    "$@" "$url" >> "$LOG_FILE" 2>&1
    local rc=$?
    echo "--- mpv exit: rc=$rc ---" >> "$LOG_FILE"
    return $rc
}

# launch_mpv <url> <video_fmt> <cmd_label> <title> <resume_wanted>
# Builds shared mpv args (audio/video/playlist/resume) and launches.
launch_mpv() {
    local url="$1" video_fmt="$2" cmd_label="$3" title="${4:-}" resume_wanted="${5:-false}"
    [[ "$url" =~ ^https?://[^[:space:]]+$ ]] || { echo "mp: not a web link, not playing it: $url" >&2; return 1; }

    local mpv_args=(--audio-buffer=1.0)
    if [[ "$VIDEO" == true ]]; then
        mpv_args+=(--ytdl-format="bestvideo+234/bestvideo+233/bestvideo+ba[protocol^=m3u8]/$video_fmt")
    else
        # 234/233/m3u8 avoids the 5-second TVHTML5 server-side propagation delay
        # that triggers HTTP 403 Forbidden on immediate playback, falling back to ba/b.
        mpv_args+=(--ytdl-format="234/233/ba[protocol^=m3u8]/bestaudio/best" --vid=no)
    fi
    is_playlist_url "$url" && mpv_args+=(--ytdl-raw-options-append=playlist-items=1-50 --ytdl-raw-options-append=yes-playlist= --ytdl-raw-options-append=ignore-errors=)

    if [[ "$resume_wanted" != true ]]; then
        mpv_args+=(--no-resume-playback --no-save-position-on-quit)
    else
        mpv_args+=(--resume-playback --save-position-on-quit)
    fi

    record_play "$cmd_label" "$url" "$resume_wanted" "$title"
    run_mpv_auto_update "$url" "${mpv_args[@]}"
}

# fav_last_url - URL of the most recently started playback, from the log
fav_last_url() {
    LC_ALL=C sed -nE 's#^\[[^]]+\] cmd=[^ ]+ url=(https?://[^ ]+).*#\1#p' "$PLAY_FILE" 2>/dev/null \
        | tail -n 1
}

# ── ollama helpers ─────────────────────────────────────────────────

ollama_expand_query() {
    local query="$1"
    ollama run "$YT_OLLAMA_MODEL" \
        "Rewrite this vague music query into a precise YouTube search query to find the official studio version. Return ONLY the query, no quotes, no explanation.

Input: $query
Output:" 2>/dev/null | head -1 | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

ollama_extract_tags() {
    local title="$1"
    ollama run "$YT_OLLAMA_MODEL" \
        "Extract artist and song title from this YouTube title. Return ONLY in this exact format with no extra text:
Artist: <artist>
Title: <song title>

YouTube title: $title" 2>/dev/null
}

# ── core resolver ────────────────────────────────────────────────────

is_youtube_link() {
    [[ "$1" =~ ^https://(www\.)?youtube\.com/[^[:space:]]+$ ]]
}

is_playlist_url() {
    local url="$1"
    [[ "$url" =~ list= ]] || [[ "$url" =~ /playlist\? ]] || [[ "$url" =~ rumble\.com/c/ ]] || [[ "$url" =~ rumble\.com/user/ ]] || [[ "$url" =~ rumble\.com/playlists/ ]]
}

resolve() {
    local query="$1"

    # 1. Favorite lookup (check if query matches a saved favorite name)
    if [[ -f "$FAV_FILE" ]]; then
        local fav_url
        fav_url=$(python3 -I -c '
import json, sys
try:
    with open(sys.argv[1]) as f:
        for item in json.load(f):
            if item.get("name") == sys.argv[2]:
                print(item.get("url", ""))
                sys.exit(0)
except Exception:
    pass
' "$FAV_FILE" "$query" 2>/dev/null)
        if [[ -n "$fav_url" ]]; then
            [[ "$DEBUG" == "1" ]] && echo "[DEBUG] Favorite matched: $fav_url" >&2
            echo "$fav_url"
            return
        fi
    fi

    # 2. URL passthrough
    if [[ "$query" =~ ^https?://.*(youtube\.com|youtu\.be|rumble\.com) ]]; then
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] URL passthrough: $query" >&2
        echo "$query"
        return
    fi

    # Optional AI expansion
    local search_query="$query"
    if [[ "$USE_AI" == true && "$YT_OLLAMA_DISABLE" != "1" ]] && command -v ollama >/dev/null 2>&1; then
        local expanded
        expanded=$(ollama_expand_query "$query")
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] AI expanded: $expanded" >&2
        [[ -n "$expanded" ]] && search_query="$expanded"
    fi

    [[ "$DEBUG" == "1" ]] && echo "[DEBUG] yt-dlp search query: ytsearch10:${search_query}" >&2

    local raw_results stderr_out
    if ! stderr_out=$(mktemp); then echo "Failed to create temp file" >&2; return 1; fi

    if ! raw_results=$(yt-dlp "ytsearch10:${search_query}" \
        --print "%(id)s"$'\t'"%(title)s"$'\t'"%(duration)s"$'\t'"%(channel)s" \
        2>"$stderr_out"); then
        local rc=$?
        echo "Error: yt-dlp search failed (exit code $rc)." >&2
        cat "$stderr_out" >&2
        rm -f "$stderr_out"
        return $rc
    fi
    rm -f "$stderr_out"

    [[ "$DEBUG" == "1" ]] && { echo "[DEBUG] raw results:" >&2; echo "$raw_results" >&2; }

    local sel_line title id
    if [[ "$FIRST" == true ]]; then
        sel_line=$(echo "$raw_results" | head -1)
        id=$(echo "$sel_line" | cut -f1)
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] first result id: ${id:-<none>}" >&2
    else
        sel_line=$(echo "$raw_results" | \
            fzf --delimiter=$'\t' --with-nth=2,3,4 \
                --prompt='Select: ' --height=15 --reverse)
        id=$(echo "$sel_line" | cut -f1)
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] selected id: ${id:-<none>}" >&2
    fi
    [[ -z "$sel_line" ]] && return 1

    RESOLVED_TITLE=$(echo "$sel_line" | cut -f2)
    [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] && echo "https://www.youtube.com/watch?v=${id}"
}

# ── commands ─────────────────────────────────────────────────────────

cmd_url() {
    [[ -z "$QUERY" ]] && { echo "Usage: mp url [ -1 ] [ -ai ] <query|url>"; exit 1; }

    # Playlist mode
    if [[ "$SEARCH_PLAYLIST" == true ]] || [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]]; then
        [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]] && QUERY="${BASH_REMATCH[1]}"
        PLAYLIST_AUTO_ACTION="u"
        cmd_playlist
        return
    fi

    local url
    url=$(resolve "$QUERY")
    [[ -n "$url" ]] && echo "$url"
}

cmd_play() {
    [[ -z "$QUERY" ]] && { echo "Usage: mp [ -1 ] [ -h ] [ -v ] [ -ai ] [ -resume ] <query|url>"; exit 1; }

    # Playlist mode
    if [[ "$SEARCH_PLAYLIST" == true ]] || [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]]; then
        [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]] && QUERY="${BASH_REMATCH[1]}"
        PLAYLIST_AUTO_ACTION="p"
        cmd_playlist
        return
    fi

    local url
    url=$(resolve "$QUERY")
    [[ -z "$url" ]] && return

    launch_mpv "$url" "best" "play" "$RESOLVED_TITLE" "$RESUME"
}

cmd_download() {
    [[ -z "$QUERY" ]] && { echo "Usage: mp dl [ -1 ] [ -ai ] <query|url>"; exit 1; }

    # Playlist mode
    if [[ "$SEARCH_PLAYLIST" == true ]] || [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]]; then
        [[ "$QUERY" =~ ^playlist[[:space:]]+(.+)$ ]] && QUERY="${BASH_REMATCH[1]}"
        PLAYLIST_AUTO_ACTION="d"
        cmd_playlist
        return
    fi

    local url
    url=$(resolve "$QUERY")
    [[ -z "$url" ]] && return

    mkdir -p "$YT_DOWNLOAD_DIR"

    if is_playlist_url "$url"; then
        echo "Playlist detected. Downloading all items..."
        yt-dlp -f "234/233/bestaudio/best" \
            --extract-audio \
            --embed-metadata \
            -o "${YT_DOWNLOAD_DIR}/%(playlist_title)s/%(playlist_index)s - %(artist,uploader)s - %(title)s [%(id)s].%(ext)s" \
            -- "$url"
        return
    fi

    local title id filepath=""
    title=$(yt-dlp --no-download --print "%(title)s" -- "$url" 2>/dev/null)
    id=$(yt-dlp --no-download --print "%(id)s" -- "$url" 2>/dev/null)

    yt-dlp -f "234/233/bestaudio/best" \
        --extract-audio \
        --embed-metadata \
        -o "${YT_DOWNLOAD_DIR}/%(artist,uploader)s - %(title)s [%(id)s].%(ext)s" \
        -- "$url"

    if [[ -n "$id" ]]; then
        filepath=$(ls -t "$YT_DOWNLOAD_DIR"/*"[${id}]".* 2>/dev/null | head -n 1) || true
    fi
    if [[ -n "$filepath" && -n "$title" && "$USE_AI" == true && "$YT_OLLAMA_DISABLE" != "1" ]] && \
       command -v ollama >/dev/null 2>&1 && command -v ffmpeg >/dev/null 2>&1; then
        local tags artist song_title tagged
        tags=$(ollama_extract_tags "$title")
        artist=$(echo "$tags" | sed -n 's/^Artist: //p' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        song_title=$(echo "$tags" | sed -n 's/^Title: //p' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [[ -n "$artist" && -n "$song_title" ]]; then
            tagged="${filepath%.*}.tagged.${filepath##*.}"
            if ffmpeg -nostdin -loglevel error -y -i "file:$filepath" -map 0 -c copy \
                    -metadata "artist=$artist" -metadata "title=$song_title" "file:$tagged"; then
                mv -f -- "$tagged" "$filepath"
                echo "Tagged: $artist - $song_title"
            else
                rm -f -- "$tagged"
                echo "mp: could not tag the file." >&2
            fi
        fi
    fi
}

cmd_playlist() {
    [[ -z "$QUERY" ]] && { echo "Usage: mp playlist [ -1 ] [ -h ] [ -resume ] <query>"; exit 1; }

    # Detect action prefix in query and strip it before searching
    local action_override=""
    case "$QUERY" in
        "play "*) action_override="p"; QUERY="${QUERY#play }" ;;
        "p "*)    action_override="p"; QUERY="${QUERY#p }" ;;
        "dl "*)   action_override="d"; QUERY="${QUERY#dl }" ;;
        "d "*)    action_override="d"; QUERY="${QUERY#d }" ;;
        "url "*)  action_override="u"; QUERY="${QUERY#url }" ;;
        "u "*)    action_override="u"; QUERY="${QUERY#u }" ;;
    esac

    local encoded_query
    encoded_query=$(python3 -I -c "import urllib.parse, sys; print(urllib.parse.quote(sys.argv[1]))" "$QUERY")

    local search_url="https://www.youtube.com/results?search_query=${encoded_query}&sp=EgIQAw%3D%3D"
    [[ "$DEBUG" == "1" ]] && echo "[DEBUG] playlist search URL: $search_url" >&2

    local raw_results stderr_out
    if ! stderr_out=$(mktemp); then echo "Failed to create temp file" >&2; return 1; fi

    if ! raw_results=$(yt-dlp --flat-playlist \
        --print "%(webpage_url)s"$'\t'"%(title)s"$'\t'"%(uploader)s" \
        "$search_url" 2>"$stderr_out"); then
        local rc=$?
        echo "Error: yt-dlp playlist search failed (exit code $rc)." >&2
        cat "$stderr_out" >&2
        rm -f "$stderr_out"
        return $rc
    fi
    rm -f "$stderr_out"

    [[ -z "$raw_results" ]] && { echo "No playlists found."; return; }

    local sel_line selected_url selected_title
    if [[ "$FIRST" == true ]]; then
        sel_line=$(echo "$raw_results" | head -1)
        selected_url=$(echo "$sel_line" | cut -f1)
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] first playlist: ${selected_url}" >&2
    else
        sel_line=$(echo "$raw_results" | \
            fzf --delimiter=$'\t' --with-nth=2,3 \
                --prompt='Select playlist: ' --height=15 --reverse)
        selected_url=$(echo "$sel_line" | cut -f1)
        [[ "$DEBUG" == "1" ]] && echo "[DEBUG] selected playlist: ${selected_url:-<none>}" >&2
    fi

    [[ -z "$selected_url" ]] && return
    is_youtube_link "$selected_url" || { echo "mp: that result has no YouTube link." >&2; return 1; }
    selected_title=$(echo "$sel_line" | cut -f2)

    # Default to play; override hierarchy: PLAYLIST_AUTO_ACTION > DOWNLOAD > prefix > default
    local action="p"
    [[ "$DOWNLOAD" == true ]] && action="d"
    [[ -n "$action_override" ]] && action="$action_override"
    [[ -n "${PLAYLIST_AUTO_ACTION:-}" ]] && { action="$PLAYLIST_AUTO_ACTION"; unset PLAYLIST_AUTO_ACTION 2>/dev/null || true; }

    case "$action" in
        p|P)
            launch_mpv "$selected_url" "bestvideo+bestaudio/best" "playlist" "$selected_title" "$RESUME"
            ;;
        d|D)
            echo "Downloading playlist..."
            mkdir -p "$YT_DOWNLOAD_DIR"
            yt-dlp -f "234/233/bestaudio/best" \
                --extract-audio \
                --embed-metadata \
                -o "${YT_DOWNLOAD_DIR}/%(playlist_title)s/%(playlist_index)s - %(artist,uploader)s - %(title)s [%(id)s].%(ext)s" \
                -- "$selected_url"
            ;;
        u|U) echo "$selected_url" ;;
        *) return ;;
    esac
}

# ── history ──────────────────────────────────────────────────────────

# hist_render_listing <log_file> <titles_file>
# Newest-first mp history listing, one row per distinct URL (max 50),
# as four tab-separated columns: ts, display, url, title.
# Title resolution order: play-log title, title cache, then up to
# MP_HISTORY_FETCH (default 3) bounded yt-dlp lookups per run (25s
# timeout each). Successful or known-missing lookups are cached;
# "" in the cache is a tombstone (deleted/private items, no retries).
# Delete the titles file to force re-fetching. Tabs in titles become
# spaces so fzf/cut column slicing stays intact.
hist_render_listing() {
    python3 -I -c '
import json, os, re, subprocess, sys

log_file, cache_file = sys.argv[1], sys.argv[2]
try:
    max_fetch = int(os.environ.get("MP_HISTORY_FETCH", "3"))
except ValueError:
    max_fetch = 3
fetch_timeout = 25
max_items = 50

entries = []
try:
    with open(log_file, encoding="utf-8", errors="ignore", newline="\n") as f:
        for line in f:
            m = re.match(r"\[([^\]]+)\] cmd=\S+ url=(https?://\S+)(?: (.*))?$",
                         line.rstrip("\n"))
            if not m:
                continue
            ts, url, rest = m.group(1), m.group(2), m.group(3) or ""
            tm = re.search(r"title=(.*)$", rest)
            title = tm.group(1).strip() if tm else ""
            entries.append({"ts": ts, "url": url, "title": title})
except FileNotFoundError:
    pass

# any title any log row ever carried for a URL (covers old replays)
pool = {}
for e in entries:
    if e["title"] and e["url"] not in pool:
        pool[e["url"]] = e["title"]

# newest-first, one row per URL
rows, seen = [], set()
for e in reversed(entries):
    if e["url"] in seen:
        continue
    seen.add(e["url"])
    rows.append(e)
    if len(rows) >= max_items:
        break

cache = {}
try:
    with open(cache_file, encoding="utf-8", errors="ignore") as f:
        data = json.load(f)
    if isinstance(data, dict):
        cache = {str(k): str(v) for k, v in data.items()}
except (FileNotFoundError, ValueError, OSError):
    cache = {}


def is_playlist_url(u):
    return ("list=" in u or "/playlist?" in u
            or "rumble.com/c/" in u or "rumble.com/user/" in u
            or "rumble.com/playlists/" in u)


def fetch_title(url):
    cmd = ["yt-dlp"]
    if is_playlist_url(url):
        # --print fires once per playlist entry, so both the 1-entry
        # cap and the first-line slice below are required to get one
        # title out of the run.
        cmd += ["--flat-playlist", "--playlist-items", "1",
                "--print", "%(playlist_title)s"]
    else:
        cmd += ["--no-playlist", "--print", "%(title)s"]
    cmd += ["--", url]
    try:
        p = subprocess.run(cmd, capture_output=True, text=True,
                           timeout=fetch_timeout)
    except Exception:
        return None, "lookup failed (will retry next run)"
    lines = p.stdout.splitlines()
    out = lines[0].strip() if lines else ""
    if p.returncode == 0:
        if out and out != "NA":
            return out, "title fetched"
        return "", "no title available (cached as known-missing)"
    return None, "lookup failed (will retry next run)"


attempted = 0
for e in rows:
    if attempted >= max_fetch:
        break
    u = e["url"]
    if u in cache or pool.get(u):
        continue
    title, message = fetch_title(u)
    print("mp history: " + message + ": " + u, file=sys.stderr)
    attempted += 1
    if title is not None:
        cache[u] = title

if attempted:
    try:
        tmp = cache_file + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(cache, f, ensure_ascii=False, sort_keys=True,
                      indent=1)
        os.replace(tmp, cache_file)
    except OSError:
        pass

out_rows = []
for e in rows:
    u = e["url"]
    title = pool.get(u) or cache.get(u) or ""
    display = (title if title else u).replace("\t", " ")
    title = title.replace("\t", " ")
    out_rows.append("{ts}\t{display}\t{url}\t{title}".format(
        ts=e["ts"], display=display, url=u, title=title))
print("\n".join(out_rows))
' "$1" "$2"
}

show_help_history() {
    cat <<'EOF'
mp history - replay something you played before

Usage: mp history [-resume]

Lists the last 50 distinct things you started with mp (newest first)
and lets you pick one with fzf to replay.

Columns: timestamp, title (or the URL when no title is known), url.

Titles come from the play log, from a title cache, or from a bounded
fresh lookup on YouTube: 3 lookups per run by default, 25s timeout
each, cached in ~/.config/yt-dlp/history-titles.json after the first
fetch. Deleted or private items are remembered as known-missing and
never re-fetched. Set MP_HISTORY_FETCH=0 to skip all fresh lookups.

Pass -resume (old alias: -pod) to make the replay resume where you
stopped (works for single items and playlists alike).

Full manual: mp --man
EOF
}

cmd_history() {
    local listing picked_row picked_url picked_title
    listing=$(hist_render_listing "$PLAY_FILE" "$HIST_TITLES_FILE") || true

    [[ -z "$listing" ]] && { echo "No history yet."; return 0; }

    picked_row=$(echo "$listing" | \
        fzf --delimiter=$'\t' --with-nth=1,2 \
            --prompt='Re-play: ' --height=15 --reverse) || true
    [[ -z "$picked_row" ]] && return 0

    picked_url=$(printf '%s\n' "$picked_row" | cut -f3)
    picked_title=$(printf '%s\n' "$picked_row" | cut -f4)
    [[ -z "$picked_url" ]] && return 0

    launch_mpv "$picked_url" "best" "history" "$picked_title" "$RESUME"
}

# ── favorites ────────────────────────────────────────────────────────

fav_init() {
    [[ -f "$FAV_FILE" ]] && return
    mkdir -p "$(dirname "$FAV_FILE")"
    echo '[]' > "$FAV_FILE"
}

fav_save() {
    local name="$1" type="$2" title="$3" url="$4" uploader="$5" resume="${6:-false}"
    fav_init

    python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
name, typ, title, url, uploader, resume_str = sys.argv[2:8]
data = []
if os.path.exists(path):
    with open(path) as f:
        try:
            data = json.load(f)
        except json.JSONDecodeError:
            pass
for item in data:
    if item["name"] == name:
        print(f"Error: favorite \"{name}\" already exists.")
        sys.exit(1)
resume_bool = resume_str.lower() in ("true", "1", "yes")
data.append({"name": name, "type": typ, "title": title, "url": url, "uploader": uploader, "resume": resume_bool})
temp_path = path + ".tmp"
with open(temp_path, "w") as f:
    json.dump(data, f, indent=2)
os.replace(temp_path, path)
print(f"Saved \"{name}\".")
' "$FAV_FILE" "$name" "$type" "$title" "$url" "$uploader" "$resume"
}

fav_list() {
    fav_init
    python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
with open(path) as f:
    data = json.load(f)
if not data:
    print("No favorites saved yet.")
    sys.exit(0)
print("{:<20} {:<8} {:<7} {:<25} {}".format("Name", "Type", "Resume", "Uploader/Channel", "Title"))
print("-" * 88)
for item in data:
    print("{:<20} {:<8} {:<7} {:<25} {}".format(
        item["name"], item["type"], "Y" if item.get("resume") else "N",
        item.get("uploader", "-"), item["title"]
    ))
' "$FAV_FILE"
}

fav_save_now() {
    local name="${1:-}"
    local url
    url=$(fav_last_url)
    if [[ -z "$url" ]]; then
        echo "Nothing played yet - no URL found in $PLAY_FILE."
        return 1
    fi

    local type="video"
    if is_playlist_url "$url"; then
        type="playlist"
    fi

    echo "Last played: $url"
    echo "Fetching info..."
    local title="" uploader=""
    if [[ "$type" == "playlist" ]]; then
        title=$(yt-dlp --flat-playlist --print "%(playlist_title)s" -- "$url" 2>/dev/null | head -1 || true)
        uploader=$(yt-dlp --flat-playlist --print "%(uploader)s" -- "$url" 2>/dev/null | head -1 || true)
    else
        title=$(yt-dlp --no-download --print "%(title)s" -- "$url" 2>/dev/null | head -1 || true)
        uploader=$(yt-dlp --no-download --print "%(uploader)s" -- "$url" 2>/dev/null | head -1 || true)
    fi
    [[ -z "$title" ]] && title="Unknown Title"
    [[ -z "$uploader" ]] && uploader="Unknown"

    if [[ -z "$name" ]]; then
        printf "Save as: "
        read -r name
    fi
    if [[ -z "$name" ]]; then
        echo "No name provided. Cancelling."
        return 1
    fi

    echo "Title: $title"
    fav_save "$name" "$type" "$title" "$url" "$uploader" "${RESUME:-false}"
}

fav_add_playlist() {
    local q="$1"
    [[ -z "$q" ]] && { echo "Usage: mp fav playlist [ -resume ] <query>"; exit 1; }

    local encoded_query
    encoded_query=$(python3 -I -c "import urllib.parse, sys; print(urllib.parse.quote(sys.argv[1]))" "$q")
    local search_url="https://www.youtube.com/results?search_query=${encoded_query}&sp=EgIQAw%3D%3D"

    local raw_results stderr_out
    err_file=$(mktemp)
    if ! raw_results=$(yt-dlp --flat-playlist \
        --print "%(webpage_url)s"$'\t'"%(title)s"$'\t'"%(uploader)s" \
        "$search_url" 2>"$err_file"); then
        echo "Error: Playlist search failed." >&2
        cat "$err_file" >&2
        rm "$err_file"
        return 1
    fi
    rm "$err_file"

    [[ -z "$raw_results" ]] && { echo "No playlists found."; return; }

    local selected
    selected=$(echo "$raw_results" | \
        fzf --delimiter=$'\t' --with-nth=2,3 \
            --prompt='Select playlist to save: ' --height=15 --reverse)

    [[ -z "$selected" ]] && { echo "No selection made."; return; }

    local title url uploader
    url=$(echo "$selected" | cut -f1)
    title=$(echo "$selected" | cut -f2)
    uploader=$(echo "$selected" | cut -f3)
    is_youtube_link "$url" || { echo "mp: that result has no YouTube link." >&2; return 1; }

    local name
    printf "Save as: " && read -r name
    [[ -z "$name" ]] && { echo "No name provided. Cancelling."; return; }

    fav_save "$name" "playlist" "$title" "$url" "$uploader" "${RESUME:-false}"
}

fav_add_video() {
    local q="$1"
    [[ -z "$q" ]] && { echo "Usage: mp fav video [ -resume ] <query>"; exit 1; }

    local search_query="$q"
    if [[ "$USE_AI" == true && "$YT_OLLAMA_DISABLE" != "1" ]] && command -v ollama >/dev/null 2>&1; then
        local expanded
        expanded=$(ollama_expand_query "$q")
        [[ -n "$expanded" ]] && search_query="$expanded"
    fi

    local raw_results stderr_out
    err_file=$(mktemp)
    if ! raw_results=$(yt-dlp "ytsearch10:${search_query}" \
        --print "%(id)s"$'\t'"%(title)s"$'\t'"%(duration)s"$'\t'"%(channel)s" \
        2>"$err_file"); then
        echo "Error: Video search failed." >&2
        cat "$err_file" >&2
        rm "$err_file"
        return 1
    fi
    rm "$err_file"

    [[ -z "$raw_results" ]] && { echo "No videos found."; return; }

    local selected
    selected=$(echo "$raw_results" | \
        fzf --delimiter=$'\t' --with-nth=2,3,4 \
            --prompt='Select video to save: ' --height=15 --reverse)

    [[ -z "$selected" ]] && { echo "No selection made."; return; }

    local title duration channel id
    id=$(echo "$selected" | cut -f1)
    title=$(echo "$selected" | cut -f2)
    duration=$(echo "$selected" | cut -f3)
    channel=$(echo "$selected" | cut -f4)
    [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "mp: that result has no video id." >&2; return 1; }

    local name
    printf "Save as: " && read -r name
    [[ -z "$name" ]] && { echo "No name provided. Cancelling."; return; }

    local url="https://www.youtube.com/watch?v=${id}"
    fav_save "$name" "video" "$title" "$url" "$channel" "${RESUME:-false}"
}

fav_play() {
    local name="$1"
    [[ -z "$name" ]] && { echo "Usage: mp fav play [ -resume ] <name>"; exit 1; }
    fav_init

    local result
    if ! result=$(python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
name = sys.argv[2]
with open(path) as f:
    data = json.load(f)
for item in data:
    if item["name"] == name:
        print(item["url"])
        print("true" if item.get("resume", False) else "false")
        print(item.get("title", ""))
        sys.exit(0)
print(f"Favorite \"{name}\" not found.")
sys.exit(1)
' "$FAV_FILE" "$name"); then
        echo "$result" >&2
        return 1
    fi

    local url resume_saved fav_title
    url=$(echo "$result" | head -1)
    resume_saved=$(echo "$result" | sed -n '2p')
    fav_title=$(echo "$result" | sed -n '3p')

    local should_resume=false
    if [[ "$RESUME" == true || "$resume_saved" == "true" ]]; then
        should_resume=true
    fi

    launch_mpv "$url" "best" "fav_play" "$fav_title" "$should_resume"
}

fav_remove() {
    local name="$1"
    [[ -z "$name" ]] && { echo "Usage: mp fav remove <name>"; exit 1; }
    fav_init

    python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
name = sys.argv[2]
with open(path) as f:
    data = json.load(f)
filtered = [item for item in data if item["name"] != name]
if len(filtered) == len(data):
    print(f"Favorite \"{name}\" not found.")
    sys.exit(1)
temp_path = path + ".tmp"
with open(temp_path, "w") as f:
    json.dump(filtered, f, indent=2)
os.replace(temp_path, path)
print(f"Removed \"{name}\".")
' "$FAV_FILE" "$name"
}

fav_rename() {
    local old_name="$1" new_name="$2"
    [[ -z "$old_name" || -z "$new_name" ]] && { echo "Usage: mp fav rename <old> <new>"; exit 1; }
    fav_init

    python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
old_name, new_name = sys.argv[2], sys.argv[3]
with open(path) as f:
    data = json.load(f)
found = False
for item in data:
    if item["name"] == old_name:
        item["name"] = new_name
        found = True
    elif item["name"] == new_name:
        print(f"Error: name \"{new_name}\" already exists.")
        sys.exit(1)
if not found:
    print(f"Favorite \"{old_name}\" not found.")
    sys.exit(1)
temp_path = path + ".tmp"
with open(temp_path, "w") as f:
    json.dump(data, f, indent=2)
os.replace(temp_path, path)
print(f"Renamed \"{old_name}\" to \"{new_name}\".")
' "$FAV_FILE" "$old_name" "$new_name"
}

cmd_fav() {
    [[ -z "$QUERY" ]] && { fav_list; return; }

    local subcmd="${QUERY%% *}"
    local rest="${QUERY#* }"
    [[ "$subcmd" == "$QUERY" ]] && rest=""

    case "$subcmd" in
        add|a|create|new)
            local name url
            name="${rest%% *}"
            url="${rest#* }"
            [[ "$name" == "$rest" || -z "$url" ]] && { echo "Usage: mp fav add <name> <url>"; exit 1; }
            
            # Fetch metadata
            echo "Fetching metadata for $url ..."
            local type="video"
            is_playlist_url "$url" && type="playlist"
            
            local title="" uploader=""
            if [[ "$type" == "playlist" ]]; then
                title=$(yt-dlp --flat-playlist --print "%(playlist_title)s" -- "$url" 2>/dev/null | head -1 || true)
                uploader=$(yt-dlp --flat-playlist --print "%(uploader)s" -- "$url" 2>/dev/null | head -1 || true)
            else
                title=$(yt-dlp --no-download --print "%(title)s" -- "$url" 2>/dev/null | head -1 || true)
                uploader=$(yt-dlp --no-download --print "%(uploader)s" -- "$url" 2>/dev/null | head -1 || true)
            fi
            
            [[ -z "$title" ]] && title="Unknown Title"
            [[ -z "$uploader" ]] && uploader="Unknown"
            
            fav_save "$name" "$type" "$title" "$url" "$uploader" "${RESUME:-false}"
            ;;
        save|now|current) fav_save_now "$rest" ;;
        playlist|pl) fav_add_playlist "$rest" ;;
        video|v|vid) fav_add_video "$rest" ;;
        play|p|start) fav_play "$rest" ;;
        remove|rm|r|delete|del) fav_remove "$rest" ;;
        rename|mv|move)
            local old new
            old="${rest%% *}"
            new="${rest#* }"
            [[ "$old" == "$rest" ]] && { echo "Usage: mp fav rename <old> <new>"; exit 1; }
            fav_rename "$old" "$new"
            ;;
        list|l|ls|show) fav_list ;;
        *)
            if [[ -z "$rest" ]]; then
                # Check if it's a saved favorite name; if so, play it
                if python3 -I -c '
import json, sys, os
path = os.path.expanduser(sys.argv[1])
name = sys.argv[2]
if os.path.exists(path):
    with open(path) as f:
        data = json.load(f)
    for item in data:
        if item["name"] == name:
            sys.exit(0)
sys.exit(1)
' "$FAV_FILE" "$subcmd" 2>/dev/null; then
                    fav_play "$subcmd"
                else
                    echo "\"$subcmd\" is not a known subcommand or favorite."
                    echo ""
                    echo "Did you mean one of these?"
                    echo "  mp fav play $subcmd         # play a saved favorite"
                    echo "  mp fav list                 # list all favorites"
                    echo "  mp fav save                 # save what is currently playing"
                    echo "  mp fav playlist \"$subcmd\"   # search and save a playlist"
                    exit 1
                fi
            else
                echo "Unknown fav subcommand: $subcmd"
                echo ""
                echo "Usage: mp fav <subcommand> [args]"
                echo "  mp fav list                 list saved favorites"
                echo "  mp fav playlist <query>     search playlists, save selected"
                echo "  mp fav video <query>        search videos, save selected"
                echo "  mp fav add <name> <url>     add a specific URL as a favorite"
                echo "  mp fav save [name]          save what is currently/last playing"
                echo "  mp fav play <name>          play a favorite"
                echo "  mp fav remove <name>        remove a favorite"
                echo "  mp fav rename <old> <new>   rename a favorite"
                exit 1
            fi
            ;;
    esac
}

# ── main dispatch ────────────────────────────────────────────────────

# Global flags (must come before subcommand or as first arg)
case "${1:-}" in
    --help)    show_help; exit 0 ;;
    --version) show_version; exit 0 ;;
    --man)     show_man; exit 0 ;;
    --logs)    tail -f "$LOG_FILE"; exit 0 ;;
esac

CMD="${1:-}"
shift || true

# Per-subcommand --help: "--help" anywhere after the subcommand shows that
# subcommand's help instead of being searched as a query. (--help as the very
# first arg was already handled above; -h stays headless.)
for _help_arg in "$@"; do
    if [[ "$_help_arg" == "--help" ]]; then
        case "$CMD" in
            url|u|--url|-url)                          show_help_url ;;
            dl|d|download|--dl|-dl|--download|-download|get) show_help_dl ;;
            playlist|pl|--playlist|-playlist)           show_help_playlist ;;
            history|hist)                               show_help_history ;;
            fav|favorite|--fav|-fav|bookmarks|marks)    show_fav_sub_help "${1:-}" ;;
            *)                                          show_help_play ;;
        esac
        exit 0
    fi
done

parse_args "$@"
log "invoked: mp $CMD $* (QUERY='$QUERY')" || true

case "$CMD" in
    url|u|--url|-url)                          cmd_url ;;
    dl|d|download|--dl|-dl|--download|-download|get) cmd_download ;;
    playlist|pl|--playlist|-playlist)            cmd_playlist ;;
    fav|favorite|--fav|-fav|bookmarks|marks)   cmd_fav ;;
    history|hist)                                cmd_history ;;
    *)
        if [[ -z "$CMD" ]]; then
            show_help
            exit 1
        else
            # Treat unrecognized commands as an implicit "play" query
            parse_args "$CMD" "$@"
            cmd_play
        fi
        ;;
esac
