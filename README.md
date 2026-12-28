# Storm Cellar Library

An offline reference library on a Raspberry Pi: survival, medical, food, water, power and repair manuals, Kiwix ZIM collections and offline maps, served over the Pi's own Wi-Fi hotspot to any phone or laptop browser. Built while online, used when the grid and internet are down.

## What you get

- Wi-Fi hotspot "Library" with a captive portal, so joining it opens the start page.
- `http://library.lan/`: start page linking to:
  - `/kiwix/`: ZIM collections (post-disaster, Appropedia, MedlinePlus, military medicine, Gutenberg agriculture and technology, and more) with full-text search.
  - `/docs/`: curated PDF shelves (water, medical, food, power, mechanical) with source links.
  - `/maps/`: vector map of the area you pick (default NC, SC, VA and their borders), zoom 0-15.
  - `/search/`: one search over the Kiwix books and the PDFs. A small local model (Ollama, CPU only) adds related searches and, on request, writes a short summary that cites its sources.
- `wifi-mode` on the Pi to switch between hotspot and joining a normal Wi-Fi network.

## Needs

- Raspberry Pi 5 running Ubuntu Server arm64 (tested on 26.10, which ships Caddy 2.11 and kiwix-tools 3.7), Ethernet, and SSH access as a user with passwordless sudo.
- About 30GB free for the default content (ZIMs ~20GB, maps ~2GB, PDFs ~1GB).
- A Mac or Linux machine with `bash`, `ssh`, `rsync` and `python3` to run the scripts; Docker for the optional local copy.

## Bootstrap

```sh
cp .env.example .env        # set PI=user@host, SSH_OPTS, HOTSPOT_PASS, MAP_BBOX, MAP_PLACES
scripts/setup-pi.sh         # packages, pmtiles, /srv/library, Kiwix, Caddy, start page
scripts/setup-hotspot.sh    # hostapd, dnsmasq, wifi-mode; does not switch Wi-Fi yet
scripts/setup-captive-portal.sh
scripts/download-zims.sh    # ~20GB in the background; journalctl -fu library-download on the Pi
scripts/make-maps.sh        # cuts the map extract on the Pi (~2GB for the default bbox)
scripts/setup-ollama.sh qwen3:1.7b   # local model for search, localhost only (~1.5GB)
scripts/setup-search.sh     # PDF text index and the search service (after the PDF shelves are deployed)
```

Then on the Pi, `wifi-mode ap` turns on the hotspot. Do this over Ethernet: the Pi leaves any Wi-Fi network it was on, and `wifi-mode client` goes back.

All scripts can be rerun safely. Settings come from `.env`; anything already set in the environment wins.

### PDF shelves

Each shelf is a list in `content/<topic>-docs.tsv` (a `#title` line, `#section` lines, then folder, file name, source URL, description) plus an optional `content/<topic>-docs-extra.html`. PDFs are not stored in this repo; their licenses vary. Put each file in `build/docs-staging/<topic>/<folder>/` and publish:

```sh
scripts/deploy-docs.sh water      # title from the TSV's #title line
```

Entries whose source URL ends in `.pdf` download directly. The other 75 are in `content/manual-pdfs.tsv` with their target path, page count and how each was made: printed from a web page, merged from parts, or linked from a landing page.

### More ZIMs

`scripts/add-zim.sh <zim-url> <folder>` downloads one ZIM. It refuses if less than 15GB would be left free. Browse the catalog at https://library.kiwix.org.

## Local copy (Docker)

A copy of the library on your computer, for browsing or testing changes. `scripts/sync-from-pi.sh` mirrors the Pi's `/srv/library` (pages, ZIMs, maps, PDFs, search index) to `build/library`. Rerun it to pick up changes, and restart `kiwix` if ZIMs were added. Then:

```sh
docker compose -f compose/docker-compose.yml up -d    # http://localhost:8000/, keyword search only
```

For AI search too, start the `ai` profile and pull the model once (1.4GB, kept in a Docker volume):

```sh
docker compose -f compose/docker-compose.yml --profile ai up -d
docker compose -f compose/docker-compose.yml exec ollama ollama pull qwen3:1.7b
```

Docker Desktop's VM has few CPUs, so the AI steps can take longer than on the Pi. Set `OLLAMA_URL` to use an Ollama already running on the host instead. Settings come from the shell environment: `WEB_PORT` (default 8000), `LIBRARY_DIR`, `SEARCH_MODEL`, `OLLAMA_URL`.

## Layout

| Path | What |
|---|---|
| `scripts/` | Setup, deploy and content scripts (run from the Mac); `common.sh` holds shared settings |
| `pi/` | Files installed on the Pi: Caddyfile, systemd units, network and captive-portal config |
| `www/` | Web root: start page, maps viewer and vendored map libraries |
| `content/` | ZIM manifest and PDF shelf lists |
| `compose/` | Docker Compose for the local copy |
| `build/` | Downloads and staging (gitignored) |

See `THIRD-PARTY.md` for vendored code and content licenses. Medical, herbal, electrical and water-safety material links to its original source; check it there before relying on it.
