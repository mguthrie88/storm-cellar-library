#!/usr/bin/env python3
"""Library search API behind Caddy at /search/api/: keyword search over Kiwix and the PDF index, AI-written queries, and streamed summaries."""
import html
import http.server
import json
import os
import re
import sqlite3
import threading
import urllib.parse
import urllib.error
import urllib.request

LISTEN = os.environ.get("SEARCH_LISTEN", "127.0.0.1:8098")
KIWIX = os.environ.get("KIWIX_URL", "http://127.0.0.1:8080").rstrip("/")
OLLAMA = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434").rstrip("/")
MODEL = os.environ.get("SEARCH_MODEL", "qwen3:1.7b")
DOCS_DB = os.environ.get("DOCS_DB", "/srv/library/generated/docs-search.sqlite")
SUMMARY_SOURCES = int(os.environ.get("SUMMARY_SOURCES", "4"))
PASSAGE_CHARS = int(os.environ.get("PASSAGE_CHARS", "700"))

STOP = set("""a about after all also am an and any are as at be been before being but by can could did do does doing
down during each few for from get got had has have having he her here hers him his how i if in into is it its just
me more most my no nor not now of off on once only or other our out over own same she should so some such than that
the their them then there these they this those through to too under until up very was we were what when where which
while who whom why will with without would you your yours can't won't don't i'm we're it's need want make way best
use using""".split())

QUERY_PROMPT = """You help people search an offline library of survival, medical, farming, water, power and repair guides.
Turn the question into 3 short keyword searches (2-4 words each) that a full-text search engine would match.
Question: {q}"""
QUERY_SCHEMA = {"type": "object", "properties": {"queries": {"type": "array", "items": {"type": "string"}}}, "required": ["queries"]}
ANSWER_PROMPT = """Answer the question in 3-5 sentences using only the numbered sources below. Cite sources like [1].
If the sources do not answer it, say so and name the most useful source to open.

Question: {q}

Sources:
{sources}"""


# Private-use characters: symbol-font bullets from PDFs, which phones draw as boxes.
PRIVATE = re.compile("[\ue000-\uf8ff]")


def terms(text):
    return [w for w in re.findall(r"[a-z0-9]+", text.lower()) if w not in STOP and len(w) > 1]


def mark(text):
    """Escape text whose matches are wrapped in \\x02...\\x03, then turn those into <b> tags."""
    return html.escape(PRIVATE.sub("", text)).replace("\x02", "<b>").replace("\x03", "</b>")


def kiwix_search(q, n=10):
    url = f"{KIWIX}/kiwix/search?" + urllib.parse.urlencode({"pattern": q, "format": "xml", "pageLength": n})
    with urllib.request.urlopen(url, timeout=30) as r:
        xml = r.read().decode("utf-8", "replace")
    out = []
    for item in re.findall(r"<item>(.*?)</item>", xml, re.S):
        def field(pat):
            m = re.search(pat, item, re.S)
            return html.unescape(m.group(1)).strip() if m else ""
        link = field(r"<link>(.*?)</link>")
        if not link.startswith("/kiwix/"):
            continue
        desc = field(r"<description>(.*?)</description>")
        desc = re.sub(r"<b>", "\x02", desc)
        desc = re.sub(r"</b>", "\x03", desc)
        desc = html.unescape(re.sub(r"<[^>]+>", "", desc)).strip(". ")
        out.append({"url": link, "title": html.unescape(field(r"<title>(.*?)</title>")),
                    "where": html.unescape(field(r"<book>\s*<title>(.*?)</title>")), "snippet": mark(desc[:400])})
    return out


def pdf_search(q, n=10):
    words = terms(q)
    if not words or not os.path.exists(DOCS_DB):
        return []
    match = " OR ".join(f'"{w}"' for w in words)
    db = sqlite3.connect(f"file:{DOCS_DB}?mode=ro", uri=True)
    try:
        rows = db.execute(
            "SELECT path, title, page, snippet(pages, 3, char(2), char(3), ' … ', 30) FROM pages "
            "WHERE pages MATCH ? ORDER BY bm25(pages, 0, 4.0, 0, 1.0) LIMIT ?", (match, n * 3)).fetchall()
    finally:
        db.close()
    out, per_file = [], {}
    for path, title, page, snip in rows:
        if per_file.get(path, 0) >= 2:
            continue
        per_file[path] = per_file.get(path, 0) + 1
        shelf = path.split("/", 1)[0]
        out.append({"url": "/docs/" + urllib.parse.quote(path) + f"#page={page}", "title": title,
                    "where": f"PDF · {shelf} · page {page}", "snippet": mark(re.sub(r"\s+", " ", snip).strip())})
        if len(out) >= n:
            break
    return out


def find(queries):
    """Run every query on both engines and merge the lists by reciprocal rank."""
    scores, items, errors = {}, {}, []
    for q in queries:
        for engine in (kiwix_search, pdf_search):
            try:
                hits = engine(q)
            except Exception as e:
                errors.append(f"{engine.__name__}: {e}")
                continue
            for rank, hit in enumerate(hits):
                scores[hit["url"]] = scores.get(hit["url"], 0) + 1 / (60 + rank)
                items.setdefault(hit["url"], hit)
    ranked = sorted(items.values(), key=lambda h: -scores[h["url"]])
    return ranked[:25], errors


def ollama(path, body=None, timeout=300):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(OLLAMA + path, data, {"Content-Type": "application/json"})
    try:
        return urllib.request.urlopen(req, timeout=timeout)
    except urllib.error.HTTPError as e:
        # Models without a thinking mode reject "think": retry without it.
        if e.code == 400 and body and "think" in body:
            return ollama(path, {k: v for k, v in body.items() if k != "think"}, timeout)
        raise


def ai_queries(q):
    body = {"model": MODEL, "prompt": QUERY_PROMPT.format(q=q), "stream": False, "think": False, "format": QUERY_SCHEMA,
            "options": {"num_ctx": 2048, "temperature": 0.2}}
    with ollama("/api/generate", body, timeout=120) as r:
        text = json.load(r).get("response", "")
    queries = json.loads(text).get("queries", [])
    return [s.strip()[:80] for s in queries if isinstance(s, str) and s.strip()][:3]


def page_text(url):
    if url.startswith("/docs/"):
        path, _, frag = url[len("/docs/"):].partition("#page=")
        db = sqlite3.connect(f"file:{DOCS_DB}?mode=ro", uri=True)
        try:
            row = db.execute("SELECT title, body FROM pages WHERE path = ? AND page = ?",
                             (urllib.parse.unquote(path), int(frag or 1))).fetchone()
        finally:
            db.close()
        return PRIVATE.sub("", row[1]) if row else ""
    if url.startswith("/kiwix/content/") and ".." not in url:
        with urllib.request.urlopen(KIWIX + url, timeout=30) as r:
            raw = r.read(3_000_000).decode("utf-8", "replace")
        raw = re.sub(r"(?is)<(script|style|nav|header|footer)\b.*?</\1>", " ", raw)
        return html.unescape(re.sub(r"<[^>]+>", " ", raw))
    return ""


def passage(text, words, limit):
    """The window of the text with the most query-word hits, about `limit` characters long."""
    toks = re.sub(r"\s+", " ", text).strip().split(" ")
    if not toks:
        return ""
    size = max(20, limit // 6)
    want = set(words)
    hits = [1 if re.sub(r"[^a-z0-9]", "", t.lower()) in want else 0 for t in toks]
    best, best_at, cur = -1, 0, sum(hits[:size])
    for i in range(0, max(1, len(toks) - size + 1)):
        if i:
            cur += (hits[i + size - 1] if i + size - 1 < len(hits) else 0) - hits[i - 1]
        if cur > best:
            best, best_at = cur, i
    return " ".join(toks[best_at:best_at + size])[:limit]


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def send_json(self, status, obj):
        body = json.dumps(obj).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        args = urllib.parse.parse_qs(url.query)
        if url.path == "/search/api/status":
            try:
                with ollama("/api/tags", timeout=2) as r:
                    models = [m["name"] for m in json.load(r).get("models", [])]
                ai = MODEL in models or MODEL + ":latest" in models
            except Exception:
                ai = False
            return self.send_json(200, {"ai": ai, "model": MODEL})
        if url.path == "/search/api/warm":
            threading.Thread(target=self.warm, daemon=True).start()
            return self.send_json(202, {"warming": MODEL})
        if url.path == "/search/api/find":
            q = (args.get("q") or [""])[0].strip()[:300]
            if not q:
                return self.send_json(400, {"error": "empty query"})
            queries, ai_error = [q], None
            if (args.get("ai") or ["0"])[0] == "1":
                try:
                    queries += [s for s in ai_queries(q) if s.lower() != q.lower()]
                except Exception as e:
                    ai_error = str(e)
            results, errors = find(queries)
            return self.send_json(200, {"queries": queries[1:], "results": results, "ai_error": ai_error, "errors": errors})
        self.send_json(404, {"error": "not found"})

    @staticmethod
    def warm():
        try:
            with ollama("/api/generate", {"model": MODEL}, timeout=120) as r:
                r.read()
        except Exception:
            pass

    def do_POST(self):
        if self.path != "/search/api/summarize":
            return self.send_json(404, {"error": "not found"})
        try:
            req = json.loads(self.rfile.read(min(int(self.headers.get("Content-Length", 0)), 100_000)))
            q = str(req["q"]).strip()[:300]
            sources = [s for s in req["sources"] if isinstance(s, dict)][:SUMMARY_SOURCES]
        except Exception:
            return self.send_json(400, {"error": "want {q, sources: [{url, title}], queries}"})
        words = set(terms(q + " " + " ".join(map(str, req.get("queries") or []))))
        blocks = []
        for n, s in enumerate(sources, 1):
            try:
                text = passage(page_text(str(s.get("url", ""))), words, PASSAGE_CHARS)
            except Exception:
                text = ""
            blocks.append(f"[{n}] {str(s.get('title', ''))[:120]}: {text or '(could not read this source)'}")
        body = {"model": MODEL, "prompt": ANSWER_PROMPT.format(q=q, sources="\n\n".join(blocks)), "stream": True,
                "think": False, "options": {"num_ctx": 4096, "temperature": 0.2}}
        try:
            resp = ollama("/api/generate", body)
        except Exception as e:
            return self.send_json(503, {"error": f"model unavailable: {e}"})
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Accel-Buffering", "no")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        try:
            with resp:
                for line in resp:
                    piece = json.loads(line).get("response", "")
                    if piece:
                        data = piece.encode()
                        self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))
                        self.wfile.flush()
            self.wfile.write(b"0\r\n\r\n")
        except (BrokenPipeError, ConnectionResetError):
            self.close_connection = True


if __name__ == "__main__":
    host, port = LISTEN.rsplit(":", 1)
    server = http.server.ThreadingHTTPServer((host, int(port)), Handler)
    server.daemon_threads = True
    print(f"library-search on {LISTEN}, model {MODEL}", flush=True)
    server.serve_forever()
