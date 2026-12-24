# mp

Search, play and download audio or video from YouTube in one terminal command.
It also plays Rumble links. `mp` wraps `yt-dlp`, `fzf` and `mpv`.

Linux only.

## Requirements

| Tool | Needed for |
|---|---|
| `bash`, `python3` | the script itself |
| `yt-dlp` | search, streaming, downloads |
| `mpv` | playback |
| `fzf` | picking a result |
| `ffmpeg` | downloads |
| Deno or Node.js | YouTube support in `yt-dlp` |
| PipeWire | sound (`mp` sends audio to PipeWire only) |
| `ollama` (optional) | the `-ai` flag |
| `mid3v2` (optional) | artist and title tags with `mp dl -ai` |

## Install

1. Install the packages (Debian or Ubuntu):

       sudo apt install mpv fzf python3 ffmpeg curl
       sudo apt install python3-mutagen    # optional, provides mid3v2

2. Install the official `yt-dlp` program (x86_64). Distribution packages are often
   too old for YouTube.

       mkdir -p ~/.local/bin
       curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_linux -o ~/.local/bin/yt-dlp
       chmod +x ~/.local/bin/yt-dlp

3. Install [Deno](https://deno.land). To use Node.js instead, run:

       mkdir -p ~/.config/yt-dlp
       echo '--js-runtimes node' >> ~/.config/yt-dlp/config

4. From this folder, install `mp` and its helper file. Both must be installed:

       install -Dm755 mp ~/.local/bin/mp
       install -Dm644 yt_no_visual.lua ~/.local/bin/yt_no_visual.lua

5. Make sure `~/.local/bin` is on your `PATH`, then check:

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
- Your searches and played links are stored in the log file.
  Favorites and history titles are stored in `~/.config/yt-dlp/`.
