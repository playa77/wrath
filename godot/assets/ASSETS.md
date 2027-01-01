# Vendored presentation assets

All art and fonts under `godot/assets/kenney/` are vendored from Kenney
(<https://www.kenney.nl>) through the `ETdoFresh/kenney.nl` mirror at commit
`45df48c4d45f8716216b1a9e22df0b69cd9f5932` (sparse checkout of the pack
directories listed below). Every pack is released under
**Creative Commons Zero (CC0 1.0)**; each pack directory carries its unmodified
`License.txt` from the mirror:

- `isometriclandscape/License.txt` — Isometric Landscape
- `isometric_buildings/License.txt` — Isometric Buildings
- `microroguelike/License.txt` — Micro Roguelike 1.2
- `items/License.txt` — Generic Items #1
- `fonts/License.txt` — Kenney Font Package

No non-CC0 files, preview images, or `Thumbs.db` files are vendored. Godot 4.8
import sidecars (`*.png.import`, `*.ttf.import`) are committed alongside the
sources; `.godot/` and `*.uid` stay ignored by `godot/.gitignore`.

## Vendored inventory and dimensions

Every PNG is stored at the original pixel dimensions (there is no atlas
rewriting). `TileAtlas` uses each texture's own size as its region size.

| Destination | Mirror source | Files | Dimensions |
| --- | --- | --- | --- |
| `kenney/isometriclandscape/` | `isometriclandscape/PNG/*.png` (000–127) | 128 PNG + `License.txt` | 8 distinct sizes: 132×83 (22), 132×97 (2), 132×98 (1), 132×99 (60), 132×129 (2), 132×131 (9), 133×83 (4), 133×99 (28). Range 132×83 to 133×99, with tall tiles up to 132×131. |
| `kenney/isometric_buildings/` | `isometric-buildings/PNG/*.png` (000–128) | 129 PNG + `License.txt` | 17 distinct sizes: 13×24 (1, `buildingTiles_078`), 99×54 (9), 99×55 (2), 99×56 (1), 99×60 (15), 99×61 (10), 99×62 (2), 99×63 (6), 99×85 (16), 100×55 (5), 100×60 (3), 100×62 (2), 100×85 (8), 132×127 (26), 132×128 (4), 132×130 (4), 133×127 (15). |
| `kenney/microroguelike/` | `kenney_microroguelike_1.2/Tiles/Colored/tile_0000..0012.png` | 13 PNG + `License.txt` | All 13 files are 8×8. |
| `kenney/items/` | `generic-items-160-assets/PNG/Colored/genericItem_color_0{01..06,10..20}.png` | 17 PNG + `License.txt` | Every file has its own size: 001 162×94, 002 120×110, 003 89×45, 004 70×88, 005 66×105, 006 96×84, 010 70×104, 011 75×113, 012 106×102, 013 70×119, 014 94×144, 015 74×131, 016 104×188, 017 98×152, 018 48×62, 019 52×68, 020 94×128. |
| `kenney/fonts/` | `kenney_fontpackage/Fonts/Kenney Future.ttf`, `Kenney Mini.ttf`, `Kenney Pixel.ttf` | 3 TTF + `License.txt` | Vector fonts (no pixel dimensions). |

The mirror layout matched the sparse-checkout layout; only the destination
directory names were shortened (`isometric_buildings`, `microroguelike`,
`items`, `fonts`) and only the files listed above were copied.

All 112 `presentation/symbols.json` `sprite` paths were verified to exist on
disk after vendoring; the 112 rows reference 42 distinct PNG files.

## Coverage mapping policy

`godot/content/presentation/symbols.json` (112 rows, ids 256–402) is
presentation-only: it gains a `sprite` (`res://assets/...png`) and a `tint`
color-token id per row, and every state-variant object gains `tint` equal to
that variant's `fg` token. Existing keys, values, states, and row count are
unchanged. The sim never reads these columns.

- **Professions (256–261)** `white_hunter`, `pugilist`, `exp_doctor`, `scout`,
  `cat_burglar`, `antiquarian` → Generic Items silhouettes
  `genericItem_color_001..006.png` with profession tints (trail, blood, ok,
  jungle, gloom, rare).
- **Features (262–264)** `mud`, `mist`, `air` → Micro Roguelike silhouettes
  `tile_0008..0010.png` tinted badlands, lens_glow, ash.
- **Terrain (300–308)** trail, badlands, swamp, escarpment, river, water,
  lava, floor, wall → Isometric Landscape tiles (`landscapeTiles_*`) with
  terrain tints.
- **Features (309–324)** door, panel, stairs/funicular, altar/shrine, plinth,
  lever, statue, chest/cache, sign, trap, corpse, item_drop, post, resthouse,
  site_entrance, glyph_circle → Isometric Buildings tiles
  (`buildingTiles_*`) with semantic tints.
- **78 menaces (325–402)** → the 8 Micro Roguelike family silhouettes
  `tile_0000..tile_0007` (indexed by `(id - 325) % 8`) cycling through the
  palette tint sequence `hide, jungle, fen, basalt, ember, lava, gloom,
  hollow, gore, rare`.
- **15 strains × 6 professions** → `SpriteRegistry.profession_sprite()` uses
  the profession base row (256–261); `strange` strains override the tint to
  `rare` and scale to `1.1`, while `charter`/`annex` strains keep the
  profession tint and scale `1.0`.
- **182 items** (101 items + 20 tonics + 20 folio items + 41 valuables) →
  `SpriteRegistry.item_sprite()` maps families to 8 Generic Items icons
  (`shield→010`, `armor→011`, `weapon→012`, `fire→013`, `tonic→014`,
  `folio→015`, `valuable→016`, anything else→`017`) and cycles the tier tint
  over `hide, trail, ok, brass, sun_gold, rare`.
- **Uncovered symbols** → a tinted placeholder (id < 256 resolves to the
  `parchment`/`ink` placeholder; rows with an empty sprite resolve as
  `placeholder: true`). Unknown symbol ids return the
  `ContentError("symbols.json", id, "unknown symbol")` record.

## Update recipe

To refresh the vendored assets from the same mirror commit:

```bash
rm -rf /tmp/opencode/kenney_probe
git clone --depth 1 --filter=blob:none --sparse \
  https://github.com/ETdoFresh/kenney.nl.git /tmp/opencode/kenney_probe
cd /tmp/opencode/kenney_probe
git sparse-checkout set isometriclandscape isometric-buildings \
  kenney_microroguelike_1.2 generic-items-160-assets kenney_fontpackage
git rev-parse HEAD   # update the commit hash recorded above if it changed

REPO=<repo root>
mkdir -p "$REPO/godot/assets/kenney"/{isometriclandscape,isometric_buildings,microroguelike,items,fonts}
cp isometriclandscape/License.txt isometriclandscape/PNG/*.png \
  "$REPO/godot/assets/kenney/isometriclandscape/"
cp isometric-buildings/License.txt isometric-buildings/PNG/*.png \
  "$REPO/godot/assets/kenney/isometric_buildings/"
cp kenney_microroguelike_1.2/License.txt \
  kenney_microroguelike_1.2/Tiles/Colored/tile_000[0-9].png \
  kenney_microroguelike_1.2/Tiles/Colored/tile_001[0-2].png \
  "$REPO/godot/assets/kenney/microroguelike/"
cp generic-items-160-assets/License.txt \
  generic-items-160-assets/PNG/Colored/genericItem_color_0{01,02,03,04,05,06,10,11,12,13,14,15,16,17,18,19,20}.png \
  "$REPO/godot/assets/kenney/items/"
cp kenney_fontpackage/License.txt "kenney_fontpackage/Fonts/Kenney Future.ttf" \
  "kenney_fontpackage/Fonts/Kenney Mini.ttf" \
  "kenney_fontpackage/Fonts/Kenney Pixel.ttf" \
  "$REPO/godot/assets/kenney/fonts/"

# Regenerate import sidecars (fresh worktrees need this once per checkout)
/home/daniel/.local/bin/Godot_v4.8-stable_linux.x86_64 --headless --path "$REPO/godot" --import
git add godot/assets
```

Then run the focused sprite/content tests and commit the updated `.import`
sidecars with any changed sources.
