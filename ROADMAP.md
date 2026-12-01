# Roadmap

## Next up: make it public

The repo is private for now. When it's ready to share:

- Flip the repo to public on GitHub.
- Check that CI runs. GitHub Actions only gives private repos paid minutes, so the workflow hasn't run yet.
- Add the CI status badge to the top of the README once it's green.
- Upload `docs/social-preview.png` under Settings → Social preview, so shared links show the panel.
- Publish the v2.0.0 release.
- Under Settings → Code security, turn on private vulnerability reporting (SECURITY.md points to it), secret scanning, and push protection.
- Turn on Discussions for questions, so issues stay for bugs.
- Post it in the Omarchy community with the demo GIF and the one-line install.

## Smaller things

- **Fetch the next cover early.** After a skip, the new title shows over the old cover for about half a second while the new art downloads. Grabbing the next song's cover ahead of time would close that gap.
- **Short screens.** The cover shrinks to make room on screens shorter than 1080 pixels. That's worked out in the layout but hasn't been checked on an actual small screen.
- **Ads on other devices.** When an ad plays on a TV or speaker, the panel should say "Advertisement". That's covered by the backend tests but hasn't come up live, since Premium accounts don't get ads.
- **The Flatpak app.** The Spotify Flatpak should be picked up, but it hasn't been tested end to end.
- **More languages.** All the text is in `i18n/en.json`, so a translation is a single new file.
