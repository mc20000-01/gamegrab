# GameGrab

Extract a selected webpage element into an HTML file from the command line.

GameGrab uses headless Chromium to load a page, waits briefly for JavaScript to run, then saves the selected element with the page's stylesheet references and original site URL as its resource base.

## Install

On Arch Linux / UserLAnd, install Python and the Chromium runtime libraries:

```sh
sudo pacman -S --needed python python-pip nspr nss atk libxkbcommon alsa-lib at-spi2-core
```

Then run:

```sh
bash install-gamegrab.sh
source ~/.bashrc
```

The installer creates an isolated Python environment, installs Playwright and Chromium, and adds `gamegrab` to `~/.local/bin`.

## Use

```sh
gamegrab 'https://example.com/game' '#game-container' -o game.html
```

The selector is any CSS selector. The output is a regular HTML file that can be opened in a browser.

## Mobile element picker

The `bookmarks/` directory contains two Chrome Android bookmarklets:

- **Pick Element** — tap an element to display its CSS selector.
- **Pick Element + Copy Command** — tap an element, enter an output filename, and copy the complete GameGrab command.

Create a bookmark in Chrome, edit its URL to the contents of the chosen `.js` file, then run it from the bookmarks menu while viewing the target page.

## Limitations

This is an element extractor, not a full offline-site copier. External scripts, images, audio, iframe content, dynamically-created state, and other assets are not bundled. Some games will therefore require an internet connection or additional extraction work. Only download content you have permission to use.
