# mp

Search, play and download audio or video from YouTube in one terminal command.
It also plays Rumble links. `mp` wraps `yt-dlp`, `fzf` and `mpv`.

Linux only. Desktop sound goes through whatever `mpv` picks (PipeWire, PulseAudio or ALSA).

## Requirements

| Tool | Needed for |
|---|---|
| `bash`, `python3` | the script itself |
| `yt-dlp` | search, streaming, downloads |
| `mpv` | playback |
| `fzf` | picking a result |
| `ffmpeg` | downloads |
| Deno | YouTube support in `yt-dlp` |
| `ollama` (optional) | the `-ai` flag |
| `mid3v2` (optional) | artist and title tags with `mp dl -ai` |

## Install

1. Install the packages for your system. Run these as root (for example with `sudo`).
   The `mutagen` package is optional and provides `mid3v2`. Alpine has no `mid3v2`, so `-ai` does not tag there.

       # Debian, Ubuntu, Mint
       apt install mpv fzf python3 ffmpeg curl ca-certificates unzip python3-mutagen
       # Fedora
       dnf install mpv fzf python3 ffmpeg-free curl unzip python3-mutagen
       # Arch, Manjaro
       pacman -S mpv fzf python ffmpeg curl python-mutagen deno
       # openSUSE Tumbleweed
       zypper install mpv fzf python3 ffmpeg curl unzip python3-mutagen
       # Alpine
       apk add bash mpv fzf python3 ffmpeg curl deno

2. Install the official `yt-dlp` program. Distribution packages are often too old for YouTube.

       mkdir -p ~/.local/bin
       curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp -o ~/.local/bin/yt-dlp
       chmod +x ~/.local/bin/yt-dlp

3. Install [Deno](https://deno.land) if step 1 did not (Debian, Ubuntu, Fedora, openSUSE):

       curl -fsSL https://deno.land/install.sh | sh

4. From this folder, install `mp`:

       install -Dm755 mp ~/.local/bin/mp

5. Open a new terminal. Make sure `~/.local/bin` is on your `PATH`, then check:

       mp --version
       mp url -1 "big buck bunny"

## Use

    mp "lofi hip hop"               # search, pick, play audio
    mp -1 "lofi hip hop"            # play the first result
    mp -h "lofi hip hop"            # no window (-h is not help)
    mp -v <link>                    # play video
    mp -resume <link>               # remember the playback position
    mp dl "big buck bunny"          # download audio
    mp url "big buck bunny"         # print the link only
    mp playlist "lofi"              # search playlists
    mp playlist -d "lofi"           # download a playlist
    mp fav save focus music         # save the last thing you played
    mp fav play focus music
    mp history                      # replay something recent
    mp --logs                       # watch the player log

Full reference: `mp --help`, `mp --man`, `mp <subcommand> --help`.

## Settings

Optional file `~/.config/yt-dlp/ytmusic.env`. `mp` runs it as shell code.

| Setting | Default | Meaning |
|---|---|---|
| `YT_DOWNLOAD_DIR` | `~/Music/yt-dlp` | where downloads go |
| `YT_OLLAMA_MODEL` | `deepseek-v4-flash:cloud` | model for `-ai` |
| `YT_OLLAMA_DISABLE` | `0` | `1` turns `-ai` off |
| `YT_LOG_FILE` | `~/.config/yt-dlp/yt.log` | log file |
| `YT_DEBUG` | `0` | `1` prints debug lines |
| `MP_HISTORY_FETCH` | `3` | title lookups per `mp history` run |

The default `-ai` model is an Ollama cloud model, so it needs `ollama signin`.
With `-ai`, your search text is sent to that model.

## Good to know

- If YouTube refuses playback, `mp` runs `yt-dlp --update-to nightly` and tries again.
  This changes your installed `yt-dlp`.
  A `yt-dlp` installed by your distribution cannot update itself this way.
- Your searches and player messages are stored in `yt.log`, and played links in `history.log`.
  Both are in `~/.config/yt-dlp/`, next to favorites and history titles.

## Check

`bash tests/check_mp.sh` runs an offline check that text from web pages cannot become a link, an option or code.
