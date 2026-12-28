#!/usr/bin/env python3
"""Build Kiwix's welcome page (kiwix-serve --customIndex) from library.xml: home link, search, books by folder."""
import html
import os
import sys
import xml.etree.ElementTree as ET

LABELS = {"survival": "Survival and how-to", "medical": "Medical", "books": "Books (Project Gutenberg)", "qa": "Q&A sites"}


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: make-kiwix-index.py <library.xml> <out.html>")
    src, out = sys.argv[1:]
    groups = {}
    for b in ET.parse(src).getroot().iter("book"):
        path = b.get("path", "")
        parts = path.split("/")
        folder = parts[1] if len(parts) > 2 else "other"
        name = os.path.splitext(os.path.basename(path))[0]
        groups.setdefault(folder, []).append((b.get("title", name), b.get("description", ""), name))

    p = [
        "<!DOCTYPE html>",
        '<html lang="en"><head><meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        "<title>Library: books and sites</title>",
        "<style>body{font:17px/1.4 system-ui,sans-serif;max-width:34em;margin:1em auto;padding:0 1em}"
        "h2{font-size:1em;margin:1.6em 0 .4em;color:#555;text-transform:uppercase;letter-spacing:.05em}"
        "a.big{display:block;padding:12px 16px;margin:8px 0;border:1px solid #888;border-radius:8px;text-decoration:none;color:#111}"
        "a.big small{display:block;color:#555}form{display:flex;gap:6px}input{flex:1;font:inherit;padding:8px}"
        "button{font:inherit;padding:8px 14px}.home{display:inline-block;margin-bottom:.5em}</style>",
        "</head><body>",
        '<a class="home" href="/">&larr; Library home</a>',
        "<h1>Books and sites</h1>",
        '<form action="/kiwix/search"><input name="pattern" placeholder="Search all books" aria-label="Search all books">'
        "<button>Search</button></form>",
    ]
    titles = [g[0] for books in groups.values() for g in books]
    for folder, books in groups.items():
        groups[folder] = [(d, "", n) if titles.count(t) > 1 and d else (t, d, n) for t, d, n in books]
    order = [k for k in LABELS if k in groups] + sorted(k for k in groups if k not in LABELS)
    for folder in order:
        p.append(f"<h2>{html.escape(LABELS.get(folder, folder))}</h2>")
        for title, desc, name in sorted(groups[folder], key=lambda g: g[0].lower()):
            small = f"<small>{html.escape(desc)}</small>" if desc else ""
            p.append(f'<a class="big" href="/kiwix/viewer#{html.escape(name)}">{html.escape(title)}{small}</a>')
    p.append("</body></html>")
    with open(out, "w") as f:
        f.write("\n".join(p) + "\n")


if __name__ == "__main__":
    main()
