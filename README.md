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
| `ollama` (optional) | the `-ai` flag: rewrites searches and tags downloads |

## Install

1. Install the packages for your system. Run these as root (for example with `sudo`).

       # Debian, Ubuntu, Mint
       apt install mpv fzf python3 ffmpeg curl ca-certificates unzip
       # Fedora
       dnf install mpv fzf python3 ffmpeg-free curl unzip
       # Arch, Manjaro
       pacman -S mpv fzf python ffmpeg curl deno
       # openSUSE Tumbleweed
       zypper install mpv fzf python3 ffmpeg curl unzip
       # Alpine
       apk add bash mpv fzf python3 ffmpeg curl deno

2. Install the official `yt-dlp` program. Distribution packages are often too old for YouTube.

       mkdir -p ~/.local/bin
       curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp -o ~/.local/bin/yt-dlp
       chmod +x ~/.local/bin/yt-dlp

   This needs Python 3.11 or newer. On older systems, such as Ubuntu 22.04 or Mint 21,
   download `yt-dlp_linux` (x86_64) from the same page and save it as `~/.local/bin/yt-dlp`.

3. Install [Deno](https://deno.land) if step 1 did not (Debian, Ubuntu, Fedora, openSUSE):

       curl -fsSL https://deno.land/install.sh | sh

4. From this folder, install `mp`:

       install -Dm755 mp ~/.local/bin/mp

5. Open a new terminal. Make sure `~/.local/bin` is on your `PATH`, then check:

       mp --version
       mp url -1 "big buck bunny"

## Everyday commands

    mp "lofi hip hop"               # search, pick from the list, play
    mp -1 "lofi hip hop"            # play the first result, no list
    mp -1 -h "lofi hip hop"         # play in the background, no window
    pkill mpv                       # stop it (stops every mpv you run)
    mp -v "big buck bunny"          # watch the video
    mp https://youtu.be/ID          # play a link (YouTube or Rumble)
    mp -resume https://youtu.be/ID  # continue a long talk or audiobook

### Download

    mp dl "big buck bunny"          # pick a result, save its audio
    mp dl https://youtu.be/ID       # save the audio of a link
    mp dl -pl "lofi hip hop"        # save a whole playlist
    mp url "big buck bunny"         # only print the link

Files go to `~/Music/yt-dlp`.

### Playlists

    mp playlist "lofi hip hop"      # search playlists, play one
    mp playlist -1 -h "focus music" # first playlist, in the background
    mp playlist -d "lofi hip hop"   # download one

Playing a playlist stops after its first 50 entries. Downloading fetches all of them.

### Favorites

    mp fav save focus music         # save the last thing you played
    mp fav                          # list your favorites
    mp fav play focus music         # play one
    mp focus music                  # short form of the same
    mp fav -h play focus music      # play one in the background
    mp dl focus music               # download one
    mp fav add jazz <link>          # save a link (one-word name)
    mp fav rename jazz swing        # one-word names only
    mp fav remove focus music

### Recently played

    mp history                      # pick something you played before
    mp history -resume              # and continue where you stopped

Flags go after the subcommand word: `mp fav -h play x`, not `mp -h fav play x`.
`-h` means no window, not help. Help is `--help`.

## While something plays

| Key in the `mpv` window | Action |
|---|---|
| space | pause |
| left, right | seek 5 seconds |
| up, down | seek 1 minute |
| 9, 0 | volume down, up |
| m | mute |
| `<`, `>` | previous, next in a playlist |
| q | quit |
| Q | quit and remember the position |

## When something does not work

| Problem | Try |
|---|---|
| nothing plays | `mp --logs` shows the player messages |
| YouTube errors | `yt-dlp -U` updates `yt-dlp` |
| warning about a JavaScript runtime | install Deno (step 3) |
| a search returns nothing useful | `YT_DEBUG=1 mp url -1 "your words"` |

Full reference: `mp --help`, `mp --man | less`, `mp <subcommand> --help`.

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
