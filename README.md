# GameGrab

Extract browser games into HTML files. Optional offline capture saves resources loaded during extraction beside the HTML file.

## Install / update

On Arch or UserLAnd, install Python, pip, curl, and Chromium's runtime libraries:

```sh
sudo pacman -S --needed python python-pip curl nspr nss atk libxkbcommon alsa-lib at-spi2-core
```

Download and run the installer:

```sh
curl -fsSL https://raw.githubusercontent.com/mc20000-01/gamegrab/main/install-gamegrab.sh -o install-gamegrab.sh
bash install-gamegrab.sh
source ~/.bashrc
```

Update an existing installation with `gamegrab update`. Updating requires internet access.

## Normal mode

```sh
gamegrab 'https://example.com/game' '#game-container' -o game.html
```

## Offline capture

Offline capture is **off by default**. Enable it for one download with:

```sh
gamegrab 'https://example.com/game' '#game-container' --offline -o game.html
```

Or enable it by default with `gamegrab --set-offline on`. Turn it back off with `gamegrab --set-offline off`. Use `--no-offline` to override an enabled config for one run. View settings with `gamegrab --config`.

Offline mode saves the full page (not only the selected element, because game startup scripts are often elsewhere) and stores successful network responses observed during loading in a sibling directory named `game_assets/`. Copy **both** the HTML file and its matching assets directory to the USB stick.

## Mobile picker

The `bookmarks/` directory contains Chrome Android bookmarklets:

- `pick-element.js` — displays the selected CSS selector.
- `pick-element-copy-command.js` — copies the GameGrab command.

## Offline limitations

This is best-effort capture, not a guarantee that every game will work without internet. Games may depend on later API calls, WebSockets, login/session state, DRM, server-side logic, dynamic URLs, or browser security restrictions. Some games may not run directly from `file://`; a local HTTP server may be required. Always test with Wi-Fi and mobile data disabled before an outage. Only download content you have permission to copy.
