# Contributing

Thanks for wanting to help. Bug reports, ideas, and pull requests are all welcome.

## Reporting a bug

Open an issue with the bug form. The most useful things to include:

- What you did, what you expected, and what happened instead.
- Your Omarchy version (`pacman -Q omarchy`) and whether the bar is at the top, bottom, left, or right.
- Whether your Spotify account is connected in the panel.
- Any lines mentioning `veltri.spotify` from `journalctl --user -b | grep -i spotify`.

Please leave out your Client ID and anything from `~/.local/state/omarchy/spotify-panel/session.json`. That file is your sign-in.

## Making a change

1. Fork the repo and clone your fork into `~/.config/omarchy/plugins/veltri.spotify` (move your installed copy aside first).
2. Make your change, then run `omarchy-restart-shell` to load it.
3. Run the checks:

   ```bash
   python3 -m unittest discover -s tests
   python3 tests/check_plugin.py
   ```

4. Open a pull request that says what changed and why. For anything you can see, add a screenshot.

A few house rules:

- All text shown in the panel goes in `i18n/en.json`, never straight in the QML.
- Anything that animates goes through `Style.duration()`, so it respects the reduced-motion setting.
- The panel should only fetch from Spotify while it's open. No polling in the background.
