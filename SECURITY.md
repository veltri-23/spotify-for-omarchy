# Security

If you find a security problem, such as a way for the panel to leak your Spotify sign-in, please don't open a public issue. Report it privately instead: on the repo's **Security** tab, choose **Report a vulnerability**.

I'll reply as soon as I can and credit you in the fix unless you'd rather I didn't.

## What the plugin keeps

- Your Spotify sign-in is in `~/.local/state/omarchy/spotify-panel/session.json`, readable only by you. Signing out from the panel deletes it.
- It only talks to Spotify (`api.spotify.com`, `accounts.spotify.com`, and Spotify's image servers) and LRCLIB (`lrclib.net`) for lyrics.
- There's no client secret. Sign-in uses PKCE.
