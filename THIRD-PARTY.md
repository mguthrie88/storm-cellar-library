# Third-party files

Vendored in `www/maps/`:

| Files | Project | License |
|---|---|---|
| `lib/maplibre-gl-csp*.js`, `lib/maplibre-gl.css` | [MapLibre GL JS](https://github.com/maplibre/maplibre-gl-js) 5.24.2 | BSD-3-Clause (`lib/LICENSE-maplibre.txt`) |
| `lib/pmtiles.js` | [PMTiles](https://github.com/protomaps/PMTiles) 4.5 | BSD-3-Clause |
| `lib/basemaps.js` | [Protomaps basemaps](https://github.com/protomaps/basemaps) 5.7 | BSD-3-Clause |
| `fonts/` | [basemaps-assets](https://github.com/protomaps/basemaps-assets) (Noto Sans glyphs) | SIL OFL 1.1 (`fonts/OFL.txt`) |
| `sprites/` | basemaps-assets, derived from [tangrams/icons](https://github.com/tangrams/icons) | MIT |

Vendored in `www/assets/`:

| Files | Project | License |
|---|---|---|
| `big-shoulders-stencil.woff2` | [Big Shoulders Stencil](https://github.com/xotypeco/big_shoulders) (Latin subset from Google Fonts) | SIL OFL 1.1 (`OFL-BigShouldersStencil.txt`) |

Downloaded at build time, not stored here: map tiles from the [Protomaps](https://protomaps.com) planet build (OpenStreetMap data, ODbL), ZIM files from [Kiwix](https://download.kiwix.org), and PDFs from the publishers listed in `content/*-docs.tsv`, each under its own terms.
