# ytmusic.nvim

A simple Neovim plugin to play YouTube Music directly from your editor.

## Features

- **Filetype Support**: Automatically detects `.ytmusic` files.
- **Playback**: Plays music using `mpv` in a loop.
- **Metadata**: Automatically fetches video titles using `yt-dlp`.
- **UI**: Shows a cool "wave" equalizer animation next to the playing track.
- **Control**: Toggle playback with `<Enter>`, auto-stops on file edit/close.

## Requirements

1.  **Neovim** >= 0.8
2.  **mpv**: Must be in your `$PATH`.
3.  **yt-dlp**: **CRITICAL** - Must be the LATEST version.
    -   YouTube frequently changes their backend. The version in `apt` or `brew` is often too old.
    -   Install/Update globally:
        ```bash
        sudo curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp -o /usr/local/bin/yt-dlp
        sudo chmod a+rx /usr/local/bin/yt-dlp
        ```

## Installation

### Using [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "shardulvs/ytmusic.nvim",
  -- dir = "/path/to/local/ytmusic.nvim", -- If developing locally
  ft = "ytmusic",
}
```

## Cookies (Fix for "Sign in" errors)

If you get errors like "Sign in to confirm you’re not a bot" or "403 Forbidden":

1.  Export your cookies from your browser (Netscape format).
    -   Use a browser extension like "Get cookies.txt LOCALLY".
    -   Or use `yt-dlp` to extract them:
        ```bash
        yt-dlp --cookies-from-browser firefox --cookies cookies.txt
        ```
2.  Set the environment variable in your shell (`.bashrc` / `.zshrc`):
    ```bash
    export YOUTUBE_COOKIES_FILE="/path/to/your/cookies.txt"
    ```

## Usage

1.  Create a file with `.ytmusic` extension (e.g., `playlist.ytmusic`).
2.  Paste YouTube Music URLs:
    ```text
    https://music.youtube.com/watch?v=d9S4diaWjos
    ```
3.  Open the file in Neovim. Titles will be fetched automatically.
4.  **Controls**:
    -   **`<Enter>`**: Play / Stop.
    -   **`:YtStop`**: Emergency stop all playback.
    -   **Editing/Deleting Line**: Stops playback immediately.
    -   **Closing Buffer**: Stops playback immediately.

## Importing Playlists

To easily get all links from a YouTube Music playlist:

1.  Open the playlist in your browser.
2.  Scroll down to load all songs.
3.  Open Developer Tools (F12) -> Console.
4.  Paste this snippet to copy all links:

```javascript
console.log([...new Set(Array.from(document.querySelectorAll("ytmusic-responsive-list-item-renderer a[href*='watch?v=']")).map(a=>"https://music.youtube.com/watch?v="+a.href.split("v=")[1].split("&")[0]))].join("\n"))
```

## License

MIT