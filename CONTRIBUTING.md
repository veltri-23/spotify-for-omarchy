# Contributing

Thanks for wanting to help. Bug reports, ideas, and pull requests are all welcome.

Issues and pull requests here follow one short format, so anyone can read one cold and know what it's about in ten seconds. The forms on GitHub fill it in for you. This page explains each part.

## The format

Every issue and pull request starts with the same two parts:

- **TL;DR:** one line, 20 words at most, in plain words. What's wrong or what changed.
- **In plain English:** two or three sentences a non-programmer could follow. What happens, and why it matters.

Everything after that is detail for whoever picks it up. Write short sentences, skip jargon, and explain any number or name the first time you use it.

## Reporting a bug

Open an issue with the **Bug** form. It asks for:

- **TL;DR** and **In plain English**, as above.
- **Goal:** what should happen instead, in one sentence.
- **Context:** what you did, your Omarchy version (`pacman -Q omarchy`), where your bar is (top, bottom, left, or right), and whether your Spotify account is connected in the panel.
- **Log lines:** anything mentioning `veltri.spotify` from `journalctl --user -b | grep -i spotify`.
- **Done when:** how we'll both know it's fixed, one line per result.

Please leave out your Client ID and anything from `~/.local/state/omarchy/spotify-panel/session.json`. That file is your sign-in.

## Suggesting an idea

Open an issue with the **Idea** form: TL;DR, In plain English, Goal (what's true once it exists), Context (what you'd use it for, with a sketch or a screenshot of something similar if you have one), and Done when.

## Making a change

1. Fork the repo and clone your fork into `~/.config/omarchy/plugins/veltri.spotify` (move your installed copy aside first).
2. Make your change, then run `omarchy-restart-shell` to load it.
3. Fixing a bug? Add a test that fails without your fix first, so the fix is proven.
4. Run the checks:

   ```bash
   python3 -m unittest discover -s tests
   python3 tests/check_plugin.py
   ```

5. Open a pull request. The template asks for:
   - **TL;DR** and **In plain English**, as above.
   - **Closes #** and the issue number it finishes, if there is one.
   - **What you'll notice:** what a user sees differently, or "Nothing visible." Add a screenshot for anything you can see.
   - **Checked:** what you ran and what it showed, and what you didn't check.

A few house rules:

- All text shown in the panel goes in `i18n/en.json`, never straight in the QML.
- Anything that animates goes through `Style.duration()`, so it respects the reduced-motion setting.
- The panel should only fetch from Spotify while it's open. No polling in the background.

## Used AI to help?

That's fine. Every form ends with an **AI context** section folded shut. Put the assistant's notes, plans, or longer reasoning there, so the top stays short for people. Leave it empty if you didn't use one.
