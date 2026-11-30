# Omarchy Spotify

A native Spotify panel for the [Omarchy](https://omarchy.org) shell bar: album art, playback controls, seeking, volume, synchronized lyrics, Up Next, Spotify Connect devices, your library, and search.

<p align="center">
  <img src="docs/demo.gif" alt="The panel following three songs, its colors changing with each cover" width="344">
</p>

Every song colors the panel from its own cover: the glow, the play button, the progress bar, and the lyric being sung.

<p align="center">
  <img src="docs/colors.png" alt="Now Playing in red, blue, gold, and magenta for four different songs">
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

Update later with `omarchy plugin update veltri.spotify`. Run `omarchy-restart-shell` after updating so the shell loads the new QML.

## Requirements

- The Spotify for Linux desktop client (`spotify`) for local playback. Local playback is read through MPRIS; browser tabs and the Spotify web app are ignored as local players. The distro-packaged client is tested; the Flatpak desktop entry is recognized but has not been tested end to end.
- `python3`, standard library only.
- Optional: `python-yaml`, for LRCLIB's native word-level lyric timing. Without it, word timing is estimated from line timestamps.
- For Search, Library, Up Next, Devices, and library editing: Spotify Premium and a personal Spotify developer app.

## Connect your Spotify account

1. Create an app in the [Spotify developer dashboard](https://developer.spotify.com/dashboard).
2. Add the redirect URI `http://127.0.0.1:48153/callback`.
3. In development mode, add your Spotify account to the app's user allow-list.
4. Open the panel, go to Search, enter the app's 32-character Client ID, and sign in in the browser.

The panel uses PKCE, so no client secret is needed. The session is saved only on this machine in `~/.local/state/omarchy/spotify-panel/session.json` (mode 0600). **Disconnect** removes it. Do not copy that file into backups; sign in again on each machine.

Existing connections must reconnect once to grant newer permissions (library editing and listening history). Spotify development mode only lets the app browse the contents of playlists the signed-in user owns or collaborates on.

## Using the panel

Rest the pointer on the bar icon for a **mini player** with the cover, progress, and previous, play/pause, and next.

**Now Playing** follows the active Spotify Connect device, with transport, seeking, and volume where the device permits them. Local playback and lyrics use the desktop client's MPRIS connection. The local client is recognized when its Spotify device name matches the machine's hostname, or when it is playing the same song as the active computer. Shuffle and Repeat for local playback follow the desktop client directly.

**Lyrics** come from [LRCLIB](https://lrclib.net) when requested, shown karaoke style with each word filling as it is sung. Lyrics stored censored on LRCLIB ("f**k", "sh-") are shown with the words restored. The panel remembers whether lyrics are shown and looks up new tracks while Now Playing is open with lyrics shown. It uses published line and word timings when available, estimates word timing when the source only provides line timestamps, and marks instrumental breaks. Select a timed line to jump to it when Spotify supports seeking; the list holds still while the pointer is over it. Lyrics for recent tracks are remembered.

**Up Next** shows the active device's queue; choose a song to skip ahead to it. **Library** includes pinned items, recently played music (up to 25 tracks), playlists, Liked Songs, saved albums, podcasts, and saved episodes. **Search** filters by songs, albums, artists, playlists, shows, and episodes. Track rows name their album, so versions that share a title can be told apart, and mark explicit tracks with an E. A Liked Songs track plays within all of Liked Songs, so Next, Shuffle, and Repeat cover the whole library.

Pin a playlist, album, or podcast episode from Library or Search to add it to Favorites; Now Playing shows up to three. A podcast shortcut resumes at Spotify's saved position. The heart saves or removes the current track from Liked Songs. **Add to playlist** lists playlists you can edit, or creates a new private playlist. **Library → Playlists → Browse → Edit** renames a playlist, reorders tracks, or removes a track after confirmation.

The palette button next to the seek bar opens the progress-style picker; the choice is remembered. An illustrated easter egg temporarily replaces the seek bar for Snoop Dogg and Dr. Dre's *2001*; turn off **Track easter eggs** in the picker to keep your style everywhere.

### Keyboard

- **Ctrl+F** opens Search.
- In any list, **↑/↓** select a row, **Enter** opens or plays it (in Up Next, skips to it), and **Shift+Enter** adds a track or episode to Up Next.
- **Tab** moves between controls; the focused one is outlined.
- **Space** or **Enter** toggles playback on Now Playing; **Alt+↑/↓** changes volume.
- **Ctrl+Shift+S** opens the progress-style picker.
- **Escape** goes back, then closes the panel.

## Files

- `manifest.json` — plugin manifest (`veltri.spotify`, a bar widget)
- `Panel.qml` and the other `*.qml` files — the bar button and panel
- `spotify.py` — Spotify Web API, LRCLIB, and cover-cache requests, run per action
- `i18n/en.json` — strings
- `art/` — progress-style artwork
- `tests/` — backend tests against a fake Spotify API (`python3 -m unittest discover -s tests`) and static checks (`python3 tests/check_plugin.py`)

State lives in `~/.local/state/omarchy/spotify-panel/` (`session.json`, `pins.json`, `preferences.json`); covers are cached in `~/.cache/omarchy/spotify-covers/`.

## License

[MIT](LICENSE).
