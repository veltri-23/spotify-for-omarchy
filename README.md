# Spotify for Omarchy

[![CI](https://github.com/veltri-23/spotify-for-omarchy/actions/workflows/ci.yml/badge.svg)](https://github.com/veltri-23/spotify-for-omarchy/actions/workflows/ci.yml)

**Your music, right in the top bar.** Click the little Spotify icon and everything's there: the album art, play and skip, lyrics that light up as they're sung, what's playing next, your playlists, and search. No hunting for the Spotify window.

<p align="center">
  <img src="docs/demo.gif" alt="The panel following three songs, its colors changing with each cover" width="344">
</p>

## What you get

| | |
|---|---|
| 🎨 **It matches your music** | Every song paints the panel in the colors of its album cover, and the colors fade over when the song changes. |
| 🎤 **Lyrics that follow along** | The line being sung is big and bright, and each word lights up right on time. Click any line to jump to it. |
| 👀 **A peek without opening anything** | Hover over the icon for a tiny player with the cover and play, pause, and skip. |
| 📚 **Your whole library** | Liked Songs, playlists, albums, podcasts, and what you played recently, plus search. |
| 📺 **Every speaker and TV** | See and control what's playing anywhere on your account, and move it to another device. |
| ⌨️ **Mouse or keyboard** | Everything works with the arrow keys, Enter, and Escape too. |

<p align="center">
  <img src="docs/colors.png" alt="Now Playing for six songs in orange, red, magenta, blue, green, and yellow, each with a different progress bar" width="900">
</p>

Light theme? It works there too. The colors darken a little so they stay easy to read.

<p align="center">
  <img src="docs/light.png" alt="Now Playing on a light theme in magenta, yellow, and blue">
</p>

## Get started

You'll need Omarchy 4.5 or newer and the Spotify app (if you don't have Spotify yet, install it from the Omarchy menu).

1. Open a terminal (<kbd>Super</kbd> + <kbd>Return</kbd>), paste this, and press Enter:

   ```bash
   omarchy plugin add https://github.com/veltri-23/spotify-for-omarchy.git --enable --yes && omarchy bar put veltri.spotify --after omarchy.audio
   ```

2. A Spotify icon appears in your top bar, next to the volume. Play something in Spotify, then click the icon.

That's it. Playback, lyrics, and the hover player work straight away.

## Unlock your library and search (optional, about 5 minutes)

To see your playlists and Liked Songs, search Spotify, and control other devices, the panel needs permission to talk to your Spotify account. Spotify asks every app like this to have its own free "developer app", a bit like a key with your name on it. You make it once:

1. Go to the [Spotify developer dashboard](https://developer.spotify.com/dashboard) and sign in with your normal Spotify account.
2. Click **Create app**. Give it any name and description.
3. Where it asks for a **Redirect URI**, paste `http://127.0.0.1:48153/callback` and click **Add**. This address means "this computer", so it's the same for everyone.
4. Tick **Web API**, agree to the terms, and save.
5. Open the app's **Settings → User Management** and add the email address you use for Spotify.
6. Copy the **Client ID** from the app's settings page.
7. Back on your desktop, open the panel, click **Search**, paste the Client ID, and click **Sign in**. Your browser opens. Click **Agree**, and you're done.

You'll need Spotify Premium for these extras. Spotify only lets Premium accounts use them in apps like this one.

## Questions

**Does it work with the Spotify website or the browser player?**
No, it needs the Spotify desktop app. On Omarchy you can install it from the menu.

**Is my Spotify login safe?**
Your password never goes near the panel. You sign in on Spotify's own page, and the permission Spotify hands back stays on your computer, in a file only you can read. Click the sign-out icon at the bottom of Search to delete it.

**Can I use it on more than one computer?**
Yes. Install it the same way on each one and sign in on each. You can reuse the same Client ID.

**The lyrics are missing for a song.**
Lyrics come from [LRCLIB](https://lrclib.net), a free, community-run library. Some songs just aren't in it yet.

**Why are swear words spelled out in the lyrics?**
Some songs are only on LRCLIB with the words bleeped out ("f**k", "sh-"). The panel fills them back in so the lyrics match what you hear.

**Liking, library, or search stopped working.**
Spotify gives each developer account a usage limit, shared by every Client ID on that account. When it's used up, the panel says so and waits 15 minutes before asking Spotify again. Controls for the Spotify app on this computer and lyrics keep working the whole time; other devices come back with the rest.

**How do I update it?**
Run `omarchy plugin update veltri.spotify`, then `omarchy-restart-shell`.

**How do I remove it?**
Run `omarchy plugin remove veltri.spotify`.

## More to explore

<p align="center">
  <img src="docs/mini-player.png" alt="The mini player under the bar icon" width="31%">
  <img src="docs/search.png" alt="Search showing songs with their albums and explicit marks" width="31%">
  <img src="docs/progress-styles.png" alt="The progress bar styles: Standard and the Green, Blue, Purple, and Red Sabers" width="31%">
</p>

- **Skip ahead.** Open Up Next and click any song to jump straight to it.
- **Favorites.** Pin a playlist, album, or podcast episode from its ⋮ menu. Your three newest pins show up as one-click buttons on Now Playing, and podcasts pick up where you left off.
- **Liked Songs that keep going.** Start a song from Liked Songs and Next and Shuffle carry on through your whole collection.
- **Like and save.** The heart adds the current song to Liked Songs. The playlist button drops it into any playlist you can edit, or a new one.
- **Edit playlists.** Open one from Library → Playlists and choose Edit to rename it, reorder songs, or remove them.
- **Pick a progress bar.** The palette button next to the progress bar has a few styles to choose from. Anything by Snoop Dogg, and Dr. Dre's *2001*, brings its own artwork. Switch off Track easter eggs there if you'd rather not.
- **Explicit songs** get a small E, just like in Spotify.

### Keyboard shortcuts

| Keys | What they do |
|---|---|
| <kbd>Ctrl</kbd> + <kbd>F</kbd> | Search |
| <kbd>↑</kbd> <kbd>↓</kbd> | Move through any list |
| <kbd>Enter</kbd> | Play or open (in Up Next, skip to that song) |
| <kbd>Shift</kbd> + <kbd>Enter</kbd> | Add to Up Next |
| <kbd>Space</kbd> | Play or pause |
| <kbd>Alt</kbd> + <kbd>↑</kbd> <kbd>↓</kbd> | Volume |
| <kbd>Tab</kbd> | Move between buttons |
| <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>S</kbd> | Progress bar styles |
| <kbd>Esc</kbd> | Go back, then close |

<details>
<summary><b>For tinkerers</b></summary>

### What it needs

- The Spotify desktop app (`spotify`). The panel reads local playback through MPRIS. The Arch package is what I test with. The Flatpak should be picked up, but it hasn't been tested end to end.
- `python3`, standard library only.
- Optional: `python-yaml`, for LRCLIB's word-by-word timing where it exists. Without it, word timing is estimated from each line's timestamp.

### How it's put together

- `manifest.json` registers the bar widget `veltri.spotify`.
- `Panel.qml` and the other `.qml` files are the icon, the mini player, and the panel.
- `ArtPalette.qml` reads each cover and picks its colors, then adjusts them until they read at 3:1 contrast against the panel.
- `spotify.py` makes the Spotify and LRCLIB requests and caches covers. The panel runs it once per action.
- `i18n/en.json` holds all the text, so a translation is one new file.
- `art/` has the progress bar artwork.
- `tests/` checks the Python side against a fake Spotify (`python3 -m unittest discover -s tests`) and makes sure every string and file the plugin refers to exists (`python3 tests/check_plugin.py`).

### Where things are stored

- Sign-in: `~/.local/state/omarchy/spotify-panel/session.json`, readable only by you. Don't copy it between machines. Sign in on each one instead.
- Settings and pins: `~/.local/state/omarchy/spotify-panel/`.
- Cached covers: `~/.cache/omarchy/spotify-covers/`.

### Good to know

- If you connected an older version, reconnect once so the panel can ask for the newer permissions (editing your library and reading your listening history).
- Spotify only lets development-mode apps open playlists you own or collaborate on. You can still play the others.
- The sign-in uses PKCE, so there's no client secret anywhere.

</details>

## What's next

See the [roadmap](ROADMAP.md) and the [changelog](CHANGELOG.md). Want to help? Read [CONTRIBUTING](CONTRIBUTING.md).

If it's useful to you, you can [sponsor it](https://github.com/sponsors/veltri-23). It keeps the updates coming.

## License

[MIT](LICENSE). Free to use, change, and share.

Spotify for Omarchy is a community project. It isn't made or endorsed by Spotify. Spotify is a trademark of Spotify AB.
