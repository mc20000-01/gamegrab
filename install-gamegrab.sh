#!/bin/bash
set -e

REPO="mc20000-01/gamegrab"
BRANCH="main"
RAW="https://raw.githubusercontent.com/$REPO/$BRANCH"
INSTALL_DIR="$HOME/.local/share/gamegrab"
BIN_DIR="$HOME/.local/bin"

# gamegrab update downloads and runs the latest installer.
if [[ "${1:-}" == "update" ]]; then
    command -v curl >/dev/null 2>&1 || {
        echo "Install curl first: sudo pacman -S --needed curl"
        exit 1
    }
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    echo "Downloading latest GameGrab installer..."
    curl -fsSL "$RAW/install-gamegrab.sh" -o "$tmp"
    bash "$tmp"
    exit 0
fi

command -v python >/dev/null 2>&1 || {
    echo "Python is required. Install it with: sudo pacman -S --needed python python-pip"
    exit 1
}

mkdir -p "$INSTALL_DIR" "$BIN_DIR"
echo "Creating/updating isolated Python environment..."
python -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/python" -m pip install --upgrade pip
"$INSTALL_DIR/venv/bin/python" -m pip install --upgrade playwright

echo "Installing/updating Chromium..."
"$INSTALL_DIR/venv/bin/python" -m playwright install chromium

cat > "$INSTALL_DIR/gamegrab.py" <<'PYTHON'
#!/usr/bin/env python3
"""GameGrab: extract a webpage element, optionally capturing resources for offline use."""

import argparse
import asyncio
import hashlib
import json
import mimetypes
import re
import sys
from pathlib import Path
from urllib.parse import urlparse, unquote
from playwright.async_api import async_playwright

CONFIG_DIR = Path.home() / ".config" / "gamegrab"
CONFIG_FILE = CONFIG_DIR / "config.json"
DEFAULT_CONFIG = {"offline": False, "wait_seconds": 5}


def load_config():
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    if not CONFIG_FILE.exists():
        CONFIG_FILE.write_text(json.dumps(DEFAULT_CONFIG, indent=2) + "\n")
    try:
        data = json.loads(CONFIG_FILE.read_text(encoding="utf-8"))
        return {**DEFAULT_CONFIG, **data}
    except (json.JSONDecodeError, OSError):
        print(f"Warning: invalid config at {CONFIG_FILE}; using defaults.", file=sys.stderr)
        return DEFAULT_CONFIG.copy()


def set_offline(value):
    config = load_config()
    config["offline"] = value
    CONFIG_FILE.write_text(json.dumps(config, indent=2) + "\n")
    print(f"Offline mode {'enabled' if value else 'disabled'} in {CONFIG_FILE}")


def asset_name(url, content_type):
    parsed = urlparse(url)
    name = Path(unquote(parsed.path)).name or "resource"
    name = re.sub(r"[^A-Za-z0-9._-]", "_", name)[:90]
    if "." not in name:
        ext = mimetypes.guess_extension((content_type or "").split(";")[0].strip()) or ".bin"
        name += ext
    digest = hashlib.sha256(url.encode("utf-8")).hexdigest()[:12]
    return f"{digest}_{name}"


async def download_game(url, selector, output, offline, wait_seconds):
    captured = {}
    failures = []

    async with async_playwright() as p:
        browser = await p.chromium.launch(
            headless=True,
            args=["--no-sandbox", "--disable-dev-shm-usage"],
        )
        context = await browser.new_context(service_workers="allow")
        page = await context.new_page()

        async def capture_response(response):
            if not offline or not response.ok:
                return
            try:
                body = await response.body()
                headers = await response.all_headers()
                captured[response.url] = {
                    "body": body,
                    "content_type": headers.get("content-type", ""),
                }
            except Exception as exc:
                failures.append(f"{response.url}: {exc}")

        page.on("response", lambda response: asyncio.create_task(capture_response(response)))
        print(f"Loading: {url}")
        await page.goto(url, wait_until="domcontentloaded", timeout=90000)

        if selector:
            target = page.locator(selector).first
            try:
                await target.wait_for(state="attached", timeout=30000)
            except Exception:
                print(f"Element not found: {selector}")
                await browser.close()
                return

        await page.wait_for_timeout(max(0, wait_seconds) * 1000)
        # Let response-body tasks finish before writing the asset bundle.
        await page.wait_for_timeout(500)

        output_path = Path(output).expanduser().resolve()
        output_path.parent.mkdir(parents=True, exist_ok=True)

        if offline:
            # Keep the whole document: game bootstraps are often outside the target element.
            html = await page.content()
            asset_dir = output_path.parent / f"{output_path.stem}_assets"
            asset_dir.mkdir(parents=True, exist_ok=True)
            url_to_local = {}

            for resource_url, item in captured.items():
                filename = asset_name(resource_url, item["content_type"])
                destination = asset_dir / filename
                try:
                    destination.write_bytes(item["body"])
                    relative = f"{asset_dir.name}/{filename}"
                    url_to_local[resource_url] = relative
                    url_to_local[resource_url.replace("&", "&amp;")] = relative
                except OSError as exc:
                    failures.append(f"{resource_url}: {exc}")

            for original, local in sorted(url_to_local.items(), key=lambda pair: len(pair[0]), reverse=True):
                html = html.replace(original, local)

            # Rewrite captured URLs in CSS files, including absolute and protocol-relative URLs.
            for css_file in asset_dir.iterdir():
                if css_file.suffix.lower() != ".css":
                    continue
                try:
                    css = css_file.read_text(encoding="utf-8")
                    for original, local in sorted(url_to_local.items(), key=lambda pair: len(pair[0]), reverse=True):
                        css = css.replace(original, "../" + local)
                    css_file.write_text(css, encoding="utf-8")
                except (UnicodeDecodeError, OSError):
                    pass

            html = re.sub(r'<base\b[^>]*>', '', html, flags=re.IGNORECASE)
            output_path.write_text(html, encoding="utf-8")
            print(f"Saved offline HTML: {output_path}")
            print(f"Captured {len(url_to_local)} resources in: {asset_dir}")
            print("Copy BOTH the HTML file and its *_assets folder to your USB stick.")
            print("Test with Wi-Fi and mobile data disabled before relying on it.")
            if failures:
                print(f"Warning: {len(failures)} resources could not be captured.")
                for failure in failures[:10]:
                    print(f"  - {failure}")
        else:
            target = page.locator(selector).first if selector else page.locator("html")
            selected_html = await target.evaluate("(element) => element.outerHTML")
            title = await page.title()
            styles = await page.locator('link[rel="stylesheet"]').evaluate_all(
                "links => links.map(link => link.outerHTML)"
            )
            inline_styles = await page.locator("style").evaluate_all(
                "styles => styles.map(style => style.outerHTML)"
            )
            document = f"""<!DOCTYPE html>
<html><head><meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>{title}</title><base href="{url}">
{''.join(styles)}{''.join(inline_styles)}
</head><body>{selected_html}</body></html>"""
            output_path.write_text(document, encoding="utf-8")
            print(f"Saved HTML: {output_path}")

        await browser.close()


def main():
    parser = argparse.ArgumentParser(
        description="Extract a webpage element; use --offline to capture resources for offline use."
    )
    parser.add_argument("url", nargs="?", help="Website URL")
    parser.add_argument("selector", nargs="?", help="CSS selector (omit to use the full page)")
    parser.add_argument("-o", "--output", default="game.html")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--offline", action="store_true", help="Capture loaded resources for offline use")
    mode.add_argument("--no-offline", action="store_true", help="Disable offline capture for this run")
    parser.add_argument("--wait", type=int, default=None, help="Seconds to wait for game loading")
    parser.add_argument("--config", action="store_true", help="Show config file path and current settings")
    parser.add_argument("--set-offline", choices=["on", "off"], help="Change default offline mode")
    args = parser.parse_args()

    config = load_config()
    if args.config:
        print(CONFIG_FILE)
        print(json.dumps(config, indent=2))
        return
    if args.set_offline:
        set_offline(args.set_offline == "on")
        return
    if not args.url:
        parser.error("URL is required unless using --config or --set-offline")

    offline = args.offline or (config["offline"] and not args.no_offline)
    wait_seconds = args.wait if args.wait is not None else config["wait_seconds"]
    asyncio.run(download_game(args.url, args.selector, args.output, offline, wait_seconds))


if __name__ == "__main__":
    main()
PYTHON

cat > "$BIN_DIR/gamegrab" <<EOF
#!/bin/bash
if [[ "${1:-}" == "update" ]]; then
    shift
    exec bash "$INSTALL_DIR/install-gamegrab.sh" "$@"
fi
exec "$INSTALL_DIR/venv/bin/python" "$INSTALL_DIR/gamegrab.py" "$@"
EOF

cp "${BASH_SOURCE[0]}" "$INSTALL_DIR/install-gamegrab.sh"
chmod +x "$BIN_DIR/gamegrab" "$INSTALL_DIR/install-gamegrab.sh"

if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc" 2>/dev/null; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
fi

mkdir -p "$HOME/.config/gamegrab"
if [[ ! -f "$HOME/.config/gamegrab/config.json" ]]; then
    printf '{\n  "offline": false,\n  "wait_seconds": 5\n}\n' > "$HOME/.config/gamegrab/config.json"
fi

echo
echo "GameGrab installed/updated."
echo "Run: source ~/.bashrc"
echo "Offline capture: gamegrab URL '#selector' --offline -o game.html"
echo "Set default: gamegrab --set-offline on"
echo "Update later: gamegrab update"
