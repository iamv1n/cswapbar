#!/usr/bin/env python3
"""Build docs/changelog.html from CHANGELOG.md.

    python3 scripts/changelog-page.py

GitHub Pages serves only docs/, so the website gets its own copy of the
changelog. Run this after editing CHANGELOG.md (release.sh runs it too); the
page is never edited by hand.

Anchors, for links from the site (the hero's "New" badge links to one):
  - each version:  #unreleased, #v0-2-0, …
  - each feature:  the slug of its bold lead, e.g. "**Accounts page in
    Settings**" -> #accounts-page-in-settings (made unique if repeated)

Reads a small Markdown subset: ## and ### headings, nested "-" lists,
paragraphs, **bold**, `code` and [links](url). Standard library only.
"""
from __future__ import annotations

import html
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "CHANGELOG.md"
TARGET = ROOT / "docs" / "changelog.html"
REPO = "https://github.com/iamv1n/cswapbar"
SITE = "https://iamv1n.github.io/cswapbar/"


def slug(text: str) -> str:
    text = re.sub(r"<[^>]+>", "", text).lower()
    return re.sub(r"[^a-z0-9]+", "-", text).strip("-")


def inline(text: str) -> str:
    """Markdown inline -> HTML. Escapes first, so source HTML is shown as text."""
    out = html.escape(text, quote=False)
    codes: list[str] = []

    def keep_code(m: re.Match) -> str:
        codes.append(f"<code>{m.group(1)}</code>")
        return f"\x00{len(codes) - 1}\x00"

    out = re.sub(r"`([^`]+)`", keep_code, out)
    out = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", out)

    def link(m: re.Match) -> str:
        label, url = m.group(1), html.unescape(m.group(2))
        if not re.match(r"^(https?:|#|mailto:)", url):
            url = f"{REPO}/blob/main/{url}"   # repository paths, e.g. docs/INSTALL.md
        external = ' rel="noopener"' if url.startswith("http") else ""
        return f'<a href="{html.escape(url)}"{external}>{label}</a>'

    out = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", link, out)
    return re.sub(r"\x00(\d+)\x00", lambda m: codes[int(m.group(1))], out)


class Page:
    def __init__(self) -> None:
        self.parts: list[str] = []
        self.versions: list[tuple[str, str, str]] = []   # (id, title, date)
        self.ids: set[str] = set()
        self.list_depth = 0
        self.paragraph: list[str] = []
        self.in_version = False
        self.version_start = 0

    def unique(self, base: str) -> str:
        candidate, n = base or "item", 2
        while candidate in self.ids:
            candidate, n = f"{base}-{n}", n + 1
        self.ids.add(candidate)
        return candidate

    def flush_paragraph(self) -> None:
        if self.paragraph:
            self.parts.append(f"<p>{inline(' '.join(self.paragraph))}</p>")
            self.paragraph = []

    def close_lists(self, depth: int = 0) -> None:
        while self.list_depth > depth:
            self.parts.append("</li></ul>")
            self.list_depth -= 1

    def close_version(self) -> None:
        """Ends the open version; drops it if it had no entries (an empty
        Unreleased, right after a release)."""
        if not self.in_version:
            return
        if len(self.parts) == self.version_start + 2:   # just <section> and <h2>
            del self.parts[self.version_start:]
            self.versions.pop()
        else:
            self.parts.append("</section>")
        self.in_version = False

    def version(self, raw: str) -> None:
        self.flush_paragraph()
        self.close_lists()
        self.close_version()
        self.version_start = len(self.parts)
        m = re.match(r"\[?([^\]\s]+)\]?(?:\s*-\s*(\S+))?", raw)
        name, date = (m.group(1), m.group(2) or "") if m else (raw, "")
        unreleased = name.lower() == "unreleased"
        vid = self.unique("unreleased" if unreleased else "v" + slug(name))
        title = "Next release" if unreleased else name
        self.versions.append((vid, title, date))
        note = ('<span class="cl-tag">In development</span>' if unreleased
                else f'<time datetime="{html.escape(date)}">{html.escape(date)}</time>' if date else "")
        release = "" if unreleased else f' <a class="cl-release" href="{REPO}/releases/tag/v{html.escape(name)}" rel="noopener">Release notes</a>'
        self.parts.append(f'<section class="cl-version" id="{vid}" aria-labelledby="{vid}-h">')
        self.parts.append(f'<h2 id="{vid}-h"><a href="#{vid}">{html.escape(title)}</a> {note}{release}</h2>')
        self.in_version = True

    def heading(self, text: str) -> None:
        self.flush_paragraph()
        self.close_lists()
        self.parts.append(f'<h3 class="cl-kind cl-{slug(text)}">{inline(text)}</h3>')

    def item(self, depth: int, text: str) -> None:
        self.flush_paragraph()
        if depth > self.list_depth:
            while self.list_depth < depth:
                self.parts.append('<ul class="cl-list">' if self.list_depth == 0 else "<ul>")
                self.list_depth += 1
        else:
            self.close_lists(depth)
            self.parts.append("</li>")
        anchor = ""
        lead = re.match(r"\*\*(.+?)\*\*", text)
        if depth == 1 and lead:
            anchor = f' id="{self.unique(slug(lead.group(1)))}"'
        self.parts.append(f"<li{anchor}>{inline(text)}")

    def finish(self) -> None:
        self.flush_paragraph()
        self.close_lists()
        self.close_version()


def parse(markdown: str) -> Page:
    page = Page()
    started = False
    for line in markdown.splitlines():
        if re.match(r"^\[[^\]]+\]:\s", line):   # link reference definitions
            continue
        if line.startswith("## "):
            started = True
            page.version(line[3:].strip())
            continue
        if not started:                          # title and intro: the page has its own
            continue
        if line.startswith("### "):
            page.heading(line[4:].strip())
            continue
        m = re.match(r"^(\s*)- (.*)$", line)
        if m:
            page.item(len(m.group(1)) // 2 + 1, m.group(2).strip())
            continue
        if not line.strip():
            page.flush_paragraph()
            continue
        if page.list_depth and line.startswith("  "):  # continuation of a list item
            page.parts[-1] += " " + inline(line.strip())
            continue
        page.close_lists()
        page.paragraph.append(line.strip())
    page.finish()
    return page


TEMPLATE = """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Changelog · CSwapBar for Mac</title>
  <meta name="description" content="What's new in CSwapBar, the Mac menu bar app for Claude Code usage and account switching: every version and feature.">
  <link rel="canonical" href="{site}changelog.html">
  <meta name="color-scheme" content="dark">
  <meta name="theme-color" content="#12110f">
  <link rel="icon" href="favicon-32.png" sizes="32x32">
  <link rel="apple-touch-icon" href="apple-touch-icon.png">
  <link rel="stylesheet" href="styles.css?v=23">
</head>
<body class="changelog-page">
  <!-- Generated by scripts/changelog-page.py from CHANGELOG.md. Don't edit by hand. -->
  <header class="nav">
    <a class="brand" href="./" aria-label="CSwapBar home">
      <img src="brand/icon.svg" alt="" width="32" height="32">
      <span>CSwapBar</span>
      <span class="mac-tag">Mac only</span>
    </a>
    <nav aria-label="Primary">
      <a href="./#features">Features</a>
      <a href="./#install">Install</a>
      <a href="./#faq">FAQ</a>
      <a class="active" href="changelog.html" aria-current="page">Changelog</a>
    </nav>
    <a class="btn btn-ghost btn-sm" href="{repo}" rel="noopener">GitHub</a>
  </header>

  <main class="cl" id="top">
    <header class="cl-head">
      <p class="eyebrow">Changelog</p>
      <h1>What's new in CSwapBar</h1>
      <p>Every version, newest first. The same list is in <a href="{repo}/blob/main/CHANGELOG.md" rel="noopener">CHANGELOG.md</a>.</p>
      <nav class="cl-toc" aria-label="Versions">{toc}</nav>
    </header>
{body}
  </main>

  <footer class="footer">
    <nav class="footer-links" aria-label="Footer">
      <a href="{repo}/releases/latest" rel="noopener">Download</a>
      <a href="./#install">Install</a>
      <a href="./#faq">FAQ</a>
      <a href="{repo}/blob/main/ROADMAP.md" rel="noopener">Roadmap</a>
      <a href="{repo}/blob/main/SECURITY.md" rel="noopener">Security</a>
      <a href="{repo}" rel="noopener">GitHub</a>
    </nav>
    <p class="fine">
      CSwapBar is an unofficial community project, not affiliated with CSwap or Anthropic.
      "Claude" is a trademark of Anthropic, used only to describe compatibility.
    </p>
  </footer>
</body>
</html>
"""


def main() -> int:
    page = parse(SOURCE.read_text(encoding="utf-8"))
    toc = "".join(
        f'<a href="#{vid}">{html.escape(title)}{f" <small>{html.escape(date)}</small>" if date else ""}</a>'
        for vid, title, date in page.versions
    )
    body = "\n".join("    " + part for part in page.parts)
    TARGET.write_text(TEMPLATE.format(site=SITE, repo=REPO, toc=toc, body=body), encoding="utf-8")
    print(f"wrote {TARGET.relative_to(ROOT)} ({len(page.versions)} versions)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
