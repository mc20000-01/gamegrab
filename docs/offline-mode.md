# Offline capture notes

- The `--offline` flag records successful HTTP responses observed by Playwright during the capture session.
- Offline mode saves the full page to retain scripts and bootstrapping markup outside the selected element.
- Resources are written to a sibling `<output-stem>_assets/` folder. Keep that folder beside the HTML file.
- The config file is `~/.config/gamegrab/config.json`; offline defaults to false.
- This is best-effort capture, not a guarantee of offline compatibility. Test with all network connectivity disabled.
