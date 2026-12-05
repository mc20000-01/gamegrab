#!/bin/bash
set -e

INSTALL_DIR="$HOME/.local/share/gamegrab"
BIN_DIR="$HOME/.local/bin"

echo "Checking Python..."
command -v python >/dev/null || {
    echo "Python is missing!"
    exit 1
}

mkdir -p "$INSTALL_DIR" "$BIN_DIR"

echo "Creating Python environment..."
python -m venv "$INSTALL_DIR/venv"

echo "Installing Playwright..."
"$INSTALL_DIR/venv/bin/python" -m pip install --upgrade pip
"$INSTALL_DIR/venv/bin/python" -m pip install playwright

echo "Installing Chromium..."
"$INSTALL_DIR/venv/bin/python" -m playwright install chromium

echo "Creating GameGrab..."
cat > "$INSTALL_DIR/gamegrab.py" <<'PYTHON'
#!/usr/bin/env python3

import argparse
import asyncio
from pathlib import Path
from playwright.async_api import async_playwright


async def download_game(url, selector, output):
    async with async_playwright() as p:
        browser = await p.chromium.launch(
            headless=True,
            args=["--no-sandbox", "--disable-dev-shm-usage"],
        )

        page = await browser.new_page()
        print(f"Loading: {url}")

        await page.goto(
            url,
            wait_until="domcontentloaded",
            timeout=60000,
        )
        await page.wait_for_timeout(5000)

        element = page.locator(selector).first
        if await element.count() == 0:
            print(f"Element not found: {selector}")
            await browser.close()
            return

        game_html = await element.evaluate(
            "(element) => element.outerHTML"
        )
        title = await page.title()

        styles = await page.locator(
            'link[rel="stylesheet"]'
        ).evaluate_all(
            "links => links.map(link => link.outerHTML)"
        )
        inline_styles = await page.locator("style").evaluate_all(
            "styles => styles.map(style => style.outerHTML)"
        )

        html = f"""<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>{title}</title>
<base href="{url}">
{''.join(styles)}
{''.join(inline_styles)}
</head>
<body>
{game_html}
</body>
</html>
"""

        output_path = Path(output).expanduser()
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(html, encoding="utf-8")
        print(f"Saved: {output_path}")

        await browser.close()


def main():
    parser = argparse.ArgumentParser(
        description="Extract a game element from a website."
    )
    parser.add_argument("url", help="Website URL")
    parser.add_argument("selector", help="CSS selector for the game element")
    parser.add_argument("-o", "--output", default="game.html")
    args = parser.parse_args()

    asyncio.run(download_game(args.url, args.selector, args.output))


if __name__ == "__main__":
    main()
PYTHON

cat > "$BIN_DIR/gamegrab" <<EOF
#!/bin/bash
exec "$INSTALL_DIR/venv/bin/python" "$INSTALL_DIR/gamegrab.py" "\$@"
EOF

chmod +x "$BIN_DIR/gamegrab"

if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.bashrc" 2>/dev/null; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
fi

echo
echo "GameGrab installed!"
echo "Run: source ~/.bashrc"
echo "Then: gamegrab --help"
