#!/usr/bin/env python3
"""Index the text of every PDF under the docs folder, one row per page, in a SQLite FTS5 database. Only changed files are redone."""
import os
import sqlite3
import subprocess
import sys

DOCS = os.environ.get("DOCS_DIR", "/srv/library/docs")
DB = os.environ.get("DOCS_DB", "/srv/library/generated/docs-search.sqlite")


def pdf_pages(path):
    out = subprocess.run(["pdftotext", "-q", "-enc", "UTF-8", path, "-"], capture_output=True, timeout=600).stdout
    return out.decode("utf-8", "replace").split("\f")


def main():
    db = sqlite3.connect(DB + ".tmp" if not os.path.exists(DB) else DB)
    db.executescript("""
        CREATE TABLE IF NOT EXISTS files (path TEXT PRIMARY KEY, mtime INTEGER, size INTEGER, pages INTEGER);
        CREATE VIRTUAL TABLE IF NOT EXISTS pages USING fts5(path UNINDEXED, title, page UNINDEXED, body, tokenize='porter unicode61');
    """)
    seen, done = set(), 0
    for dirpath, _, names in os.walk(DOCS):
        for name in sorted(names):
            if not name.lower().endswith(".pdf"):
                continue
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, DOCS)
            seen.add(rel)
            st = os.stat(full)
            row = db.execute("SELECT mtime, size FROM files WHERE path = ?", (rel,)).fetchone()
            if row == (int(st.st_mtime), st.st_size):
                continue
            pages = pdf_pages(full)
            title = name[:-4]
            db.execute("DELETE FROM pages WHERE path = ?", (rel,))
            db.executemany("INSERT INTO pages (path, title, page, body) VALUES (?, ?, ?, ?)",
                           [(rel, title, n, text) for n, text in enumerate(pages, 1) if text.strip()])
            db.execute("INSERT OR REPLACE INTO files VALUES (?, ?, ?, ?)", (rel, int(st.st_mtime), st.st_size, len(pages)))
            db.commit()
            done += 1
            print(f"indexed {rel} ({len(pages)} pages)", flush=True)
    for (rel,) in db.execute("SELECT path FROM files").fetchall():
        if rel not in seen:
            db.execute("DELETE FROM pages WHERE path = ?", (rel,))
            db.execute("DELETE FROM files WHERE path = ?", (rel,))
            print(f"removed {rel}")
    db.commit()
    db.execute("INSERT INTO pages(pages) VALUES ('optimize')")
    db.commit()
    total = db.execute("SELECT count(*), sum(pages) FROM files").fetchone()
    db.close()
    if os.path.exists(DB + ".tmp"):
        os.replace(DB + ".tmp", DB)
    os.chmod(DB, 0o644)
    print(f"{done} files indexed; index holds {total[0]} files, {total[1] or 0} pages")


if __name__ == "__main__":
    sys.exit(main())
