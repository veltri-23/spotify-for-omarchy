# Omarchy Spotify

A Spotify panel that lives in your [Omarchy](https://omarchy.org) bar. Click the Spotify icon and you get the album art, playback controls, synced lyrics, your queue, your library, and search, without opening the Spotify window.

<p align="center">
  <img src="docs/demo.gif" alt="The panel following three songs, its colors changing with each cover" width="344">
</p>

Each song paints the panel in the colors of its own cover. The glow behind the art, the play button, the progress bar, and the lyric you're hearing all pick up the album's color, and the whole thing fades over when the song changes.

<p align="center">
  <img src="docs/colors.png" alt="Now Playing in red, blue, gold, and magenta for four different songs">
</p>

It works on light themes too. The colors darken just enough to stay readable on a pale background.

<p align="center">
  <img src="docs/light.png" alt="Now Playing on a light theme in magenta, gold, and blue">
</p>

<p align="center">
  <img src="docs/mini-player.png" alt="The mini player under the bar icon" width="31%">
  <img src="docs/search.png" alt="Search showing songs with their albums and explicit marks" width="31%">
  <img src="docs/progress-styles.png" alt="Progress bar styles" width="31%">
</p>

## Install

```bash
omarchy plugin add https://github.com/veltri-23/omarchy-spotify.git --enable
omarchy bar put veltri.spotify --after omarchy.audio
```

To update later, run `omarchy plugin update veltri.spotify`, then `omarchy-restart-shell` so the shell picks up the new version.

## What you need

- The Spotify desktop app (`spotify`). The panel talks to it directly for local playback, so a browser tab or the web player won't show up. The Arch package is what I test with. The Flatpak should be recognized, but I haven't tried it end to end.
- `python3`. Nothing beyond the standard library.
- `python-yaml` if you want word-by-word lyric timing where LRCLIB has it. Without it, the panel estimates word timing from each line's timestamp.
- For Search, Library, Up Next, Devices, and editing playlists: Spotify Premium and a free Spotify developer app (setup below).

## Connect your Spotify account

You only need this for the library and search features. Playback, the mini player, and lyrics work without it.

1. Create an app in the [Spotify developer dashboard](https://developer.spotify.com/dashboard).
2. Add `http://127.0.0.1:48153/callback` as a redirect URI.
3. Spotify starts new apps in development mode, so add your own account to the app's user list.
4. Open the panel, go to Search, paste the app's Client ID, and sign in when your browser opens.

There's no client secret involved. Your sign-in stays on this machine, in `~/.local/state/omarchy/spotify-panel/session.json`, readable only by you. Disconnect (the icon at the bottom of Search) deletes it. Don't copy that file between machines. Just sign in again.

If you connected an older version, reconnect once so the panel can ask for the newer permissions (editing your library and reading your listening history). One limit to know about: Spotify only lets development-mode apps open playlists you own or collaborate on.

## Using it

Rest your pointer on the bar icon and a small player drops down with the cover, a progress line, and previous, play/pause, and next. Click the icon for the full panel.

Now Playing follows whatever device Spotify is playing on, this computer or your TV, and gives you the controls that device allows. Shuffle and Repeat for this computer come straight from the Spotify app, so they change the moment you flip them in either place.

Lyrics come from [LRCLIB](https://lrclib.net). The line being sung is big and bright, and each word lights up as it's sung. Click any line to jump there. The list stops scrolling while your pointer is over it, so the line you're aiming at stays put. Some songs are only on LRCLIB with the swearing bleeped out ("f**k", "sh-"). The panel puts the words back.

Up Next shows what's coming. Click a song to skip ahead to it. Library has your pinned favorites, recently played, playlists, Liked Songs, albums, podcasts, and saved episodes. Search covers songs, albums, artists, playlists, shows, and episodes. Song rows show the album, so two versions of the same song don't look identical, and explicit songs get an E. When you start a song from Liked Songs, it plays inside all of Liked Songs, so Next and Shuffle keep going through your whole library.

You can pin a playlist, album, or podcast episode from its menu. Your three newest pins show up on Now Playing as one-click shortcuts, and a podcast picks up where you left off. The heart adds or removes the current song from Liked Songs. Add to playlist puts it in any playlist you can edit, or in a new private one. To rename a playlist, reorder it, or remove songs, open it from Library → Playlists and choose Edit.

The palette button next to the progress bar switches between progress bar styles, and the panel remembers your pick. Anything by Snoop Dogg, and Dr. Dre's *2001*, swaps in artwork of its own. If you'd rather keep your style everywhere, turn off Track easter eggs in the same place.

### Keyboard

- Ctrl+F jumps to Search.
- In any list, ↑ and ↓ move, Enter plays or opens (in Up Next it skips to that song), and Shift+Enter adds a song or episode to Up Next.
- Tab moves between buttons, and the one you're on gets an outline.
- Space or Enter plays and pauses on Now Playing. Alt+↑ and Alt+↓ change the volume.
- Ctrl+Shift+S opens the progress bar styles.
- Escape goes back, and closes the panel when there's nowhere left to go back to.

## How it's put together

- `manifest.json` tells Omarchy this is a bar widget called `veltri.spotify`.
- `Panel.qml` and the other `.qml` files are the icon, the mini player, and the panel.
- `spotify.py` makes the Spotify and LRCLIB requests and caches covers. The panel runs it once per action.
- `ArtPalette.qml` reads each cover and picks its colors.
- `i18n/en.json` holds every piece of text.
- `art/` has the progress bar artwork.
- `tests/` checks the Python side against a fake Spotify (`python3 -m unittest discover -s tests`) and makes sure every string and file the plugin refers to exists (`python3 tests/check_plugin.py`).

Settings and pins live in `~/.local/state/omarchy/spotify-panel/`, and covers are cached in `~/.cache/omarchy/spotify-covers/`.

## Roadmap

See [ROADMAP.md](ROADMAP.md) for what's planned next.

## License

[MIT](LICENSE).
