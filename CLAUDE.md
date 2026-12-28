# storm-cellar-library: offline resource server on a Raspberry Pi

Details of a particular install (addresses, access, home areas, hardware) belong in the gitignored `CLAUDE.local.md`, and the Pi's address and SSH options in `.env`.

## Goal

A low-power resource server reachable when the grid and internet are down: survival, medical, herbal, ham/GMRS repeater info and similar. Accessed from phones and laptops in a browser over a hotspot the Pi provides. Content is built and curated while online (with Claude), used offline.

## Design

- Target: a Raspberry Pi 5 on Ubuntu (arm64), headless on battery/solar, all content on the microSD card. Keep 15-20GB free.
- Scripts run from the Mac and source `scripts/common.sh`, which reads `PI` and `SSH_OPTS` (plus map/hotspot settings) from `.env`; template in `.env.example`. Fresh Pi bootstrap: `scripts/setup-pi.sh` (apt caddy/kiwix-tools, pmtiles, `/srv/library`, Kiwix, www), then `setup-hotspot.sh`, `setup-captive-portal.sh`, `download-zims.sh`, `make-maps.sh`, `deploy-docs.sh` per topic. Steps in `README.md`.
- Hostname `library`, mDNS `library.local`. Wi-Fi is the always-on hotspot "Library" (WPA2, 2.4GHz ch 6), Pi at `10.42.0.1`; dnsmasq serves DHCP `.20-.250` and DNS (`library`, `library.lan`; `no-hosts`, since the hosts file maps `library` to 127.0.1.1), networkd NATs hotspot clients out eth0.
- Captive portal (`scripts/setup-captive-portal.sh`, sources in `pi/captive/`): dnsmasq points OS connectivity-probe hosts at the Pi (`/etc/dnsmasq.d/captive.conf`, plus `filter-AAAA`); Caddy sends them to `captive-portal.service` (Python, `127.0.0.1:8099`), which redirects to `http://library.lan/` until the start page calls `/portal/allow`, then proxies probes to the real servers for 12h (portal again if the Pi is offline). Allow list is in memory, so a restart shows the portal again. Probe host list lives in both `dnsmasq-captive.conf` and `pi/Caddyfile`.
- `wifi-mode` (source `pi/network/wifi-mode`, installed by `scripts/setup-hotspot.sh`): `status | ap | client [profile] | list | add | remove | ap-password`. Client mode returns to the hotspot if no address within 60s, and at boot via `wifi-fallback.service`. Profiles in `/etc/localpi/wifi/` hold Wi-Fi passwords: never print them. Switches run as unit `wifi-mode-switch`, so they survive a dropped SSH session. Known issue: each switch makes networkd renew eth0's lease (same IP, SSH survives).
- Network: `systemd-networkd` via netplan: `/etc/netplan/60-eth0.yaml` (wired DHCP, route metric 100) and, in client mode only, `60-wifi-client.yaml` (metric 600). Hotspot mode uses `/etc/systemd/network/20-wlan0-ap.network` + hostapd + dnsmasq. NetworkManager not installed. cloud-init no longer manages network, hostname or `/etc/hosts` (`/etc/cloud/cloud.cfg.d/99-localpi.cfg`).
- Kiwix: `kiwix-tools` 3.7.0 from apt. `kiwix-serve.service` (source `pi/kiwix-serve.service`) serves `/srv/library/library.xml` on port 8080 under `/kiwix`. Add ZIMs with `scripts/add-zim.sh <url> <folder>`; it refuses if under 15GB would remain free. Welcome page `/kiwix/` is our own (`--customIndex=/srv/library/generated/kiwix-index.html`: home link, all-books search, books by folder), built by `scripts/make-kiwix-index.py` from `library.xml`; `add-zim.sh` rebuilds it, and `scripts/deploy-kiwix.sh` installs the service + generator and rebuilds it.
- ZIM downloads: `scripts/download-zims.sh` copies `content/zim-manifest.tsv` (folder, name, url, size_gb) to the Pi and runs `/usr/local/bin/download-manifest.sh` (source `pi/download-manifest.sh`, installed by `deploy-kiwix.sh`) as transient unit `library-download`, which adds each ZIM to `library.xml` and rebuilds the Kiwix welcome page. Transient units don't survive reboot; rerun to resume (skips finished files, resumes `.part`). `content/zim-wanted.tsv` is the undated wish list the manifest was resolved from.
- Caddy 2.11 (apt) serves `/srv/library/www` on port 80 (config from `pi/Caddyfile`; original kept as `/etc/caddy/Caddyfile.orig`). It also proxies `/kiwix/` to kiwix-serve (`{$KIWIX_UPSTREAM}`, default `localhost:8080`), so the start page links `/kiwix/`. Start page `http://<pi>/`, maps `http://<pi>/maps/`, standalone PDFs `http://<pi>/docs/` (browsable listing of `/srv/library/docs`; `army/` holds 7 field manuals pulled from the deleted armypubs ZIM).
- Library layout: `/srv/library/{zim/<category>,docs,generated,www}`.
- Every page links back to the start page (phones open popup links in a fresh tab with no history): shelf indexes, `/docs/` listings (Caddy browse template `www/_browse.html`), maps, Kiwix welcome page.
- Doc collections (~1GB): `water` 24, `medical` 28, `food` 34, `power` 33, `mechanical` 30 PDFs. Each has `content/<topic>-docs.tsv` (`#title` line, `#section` lines, then folder, file, source URL, description) and optional `content/<topic>-docs-extra.html` ("elsewhere in the library"). Files are staged in `build/docs-staging/<topic>/`; `scripts/deploy-docs.sh <topic>` builds the generated `index.html` and rsyncs to `/srv/library/docs/<topic>/`. PDFs aren't in the repo (mixed licenses); the 75 without a direct `.pdf` URL are listed in `content/manual-pdfs.tsv` (path, method print/merge/download/landing, page count, source URL; method inferred from each PDF's metadata).
- Known gaps: Navy Utilitiesman, Construction Mechanic Basic and Engineman (media.defense.gov 403s curl), Primary Trauma Care manual, hand-grain growing, lithium/power-station care (save the power station's manual). EPA Manual of Individual Water Supply Systems is a scan with no text layer.
- Maps: `/srv/library/www/maps/southeast.pmtiles` (2.1GB for the default bbox -84.4,32.0,-75.2,39.5, zoom 0-15: NC/SC/VA plus edges of neighbors), cut from the Protomaps planet build with `pmtiles extract` by `scripts/make-maps.sh` (`MAP_BBOX`, `MAP_MAXZOOM`). The viewer takes its bounds from the file's header; its place buttons and opening view come from `MAP_PLACES`/`MAP_START`, which `deploy-www.sh` writes to `/srv/library/www/maps/config.js` (not in the repo). Headless browsers without a GPU take ~3 min to draw it (software WebGL); real devices are fast.
- Ollama: `scripts/setup-ollama.sh [model ...]` installs the arm64 release without its CUDA libraries (~80MB instead of 1.8GB) as `ollama.service` (source `pi/ollama.service`: DynamicUser, models in `/var/lib/ollama/models`, `127.0.0.1:11434`). CPU only. Default 5 min keep-alive: idle uses no CPU; a loaded model holds RAM.
- Search `/search/` (`scripts/setup-search.sh`, sources in `pi/search/`): `library-search.service` (Python, `127.0.0.1:8098`, DynamicUser, read-only `/srv/library`) merges Kiwix full-text results with an SQLite FTS5 index of PDF pages (`/srv/library/generated/docs-search.sqlite`, built by `index-docs.py` with pdftotext; `deploy-docs.sh` updates it). Keyword results show at once; then the model (`SEARCH_MODEL`, default qwen3:1.7b) writes extra queries (~20s), and a Summarize button streams a cited answer (~30-60s, labeled AI-generated). Caddy proxies `/search/api/*` unbuffered and uncompressed so the summary streams.

## Build notes

- Mac downloads from Kiwix mirrors at ~40 MB/s.
- kiwix-serve search by book: `search?content=<book path name>&pattern=...` or `books.filter.name=<Name>`; `books.name=` wants the path name, not the ZIM Name.

## Mac-side gotcha

"sendto: No route to host" to LAN hosts while ARP resolves = macOS Local Network privacy is off for the terminal app.

## Working rules

- Ask before changing network config on the Pi (it's headless; a bad change locks us out). Back up config and use `sudo netplan try`.
- Ask before large downloads or anything that fills the SD card.
- Generated content is labeled as generated and links to its sources. Medical, herbal, electrical and water-safety content points to originals.
- Ollama stays on localhost with no LAN exposure unless decided otherwise.

## Decisions

- Wanted: AI-assisted search with a local LLM, added after the library is built. Keyword search stays primary.
- Wanted later: a simple chat UI over the Ollama model that searches the library content and helps find things, linking to sources.
- No general Wikipedia (decided 2026-12-24): a ~191k-article "practical" subset cut from `wikipedia_en_all_maxi` (12GB) was built and sampled; only ~6% of 100 articles had how-to content, so it, `wikipedia_en_all_mini` and the tooling were dropped. Build the library from instructional sources (manuals, extension guides, field manuals, how-to books) instead.
- Library cull (2026-12-24): sampled every ZIM and dropped those with little grid-down value: WikiMed, MDWiki, armypubs (mostly orders/forms), Wikibooks, iFixit, Gutenberg lcc-r, Energypedia, CDC travel, the electronics/physics/chemistry/engineering/sustainability/lifehacks Stack Exchanges, and zimgit medicine/knots/food/water (duplicated in post-disaster). Kept 16 ZIMs, 20GB, as listed in `content/zim-manifest.tsv`.
- Radio: repeaters (ham + GMRS) for the home region plus linked repeater networks that reach into it. Mark how each is linked (RF vs internet) and backup power, since internet links fail in a grid-down event.
- RepeaterBook terms (checked 2026-12-23): exports allowed for registered users' personal use, no redistribution; "offline bundling", bulk extraction and API access need written approval; no scraping. Don't automate pulls without that approval. myGMRS terms not yet readable (JS-rendered).

Pending: ham/GMRS and NOAA content.

## Layout

- `scripts/`: setup, deploy and content scripts, run from the Mac.
- `pi/`: files installed on the Pi (Caddyfile, systemd units, `network/`, `captive/`).
- `www/`: the Pi's web root: start page and `maps/` viewer (vendored MapLibre 5.24.2 CSP build, pmtiles 4.5, Protomaps basemaps 5.7 style, fonts, sprites; licenses in `THIRD-PARTY.md`). MapLibre 6 looked blank in tests, probably the same slow software WebGL; not retried. Deploy with `scripts/deploy-www.sh` (syncs `www/` and `pi/Caddyfile`, leaves `*.pmtiles` on the Pi alone).
- `compose/docker-compose.yml`: Mac copy of the library (Caddy 2.11 with `pi/Caddyfile`, `ghcr.io/kiwix/kiwix-serve:3.7.0`, the portal helper and `library-search` on `python:3.14-alpine`, and `ollama/ollama:0.40.26` under profile `ai` with models in volume `ollama-models`), at `http://localhost:8000/` (`WEB_PORT`). Serves a mirror of the Pi's `/srv/library` in `build/library` (`LIBRARY_DIR`), filled and updated by `scripts/sync-from-pi.sh` (~10 MB/s over Wi-Fi; brings the PDF search index too). Without the `ai` profile search reports AI off and shows keyword results only. Restart the `kiwix` service after a sync adds ZIMs.
- `tools/` (gitignored): `go-pmtiles` for the Mac and a linux_arm64 build; `setup-pi.sh` installs the release binary on the Pi instead.
- `build/` (gitignored): downloads, staging, the Mac mirror (`build/library`) and the ZIM content samples behind the cull (`build/sample/`).

## Reference

- Kiwix catalog with sizes: `https://opds.library.kiwix.org/catalog/v2/entries?lang=eng&count=2000`.
