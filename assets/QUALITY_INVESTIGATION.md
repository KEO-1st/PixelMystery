# Lobby island artwork: quality investigation (2026-12-22)

Status: **approved and integrated (2026-12-22)**. The user approved 1.5x targets for all 64
items, 2x for hero items (18 items: great/major sakura and trees, fountain, arch, bridge,
notice board, crane, major cliff pieces, big rock, large dock structures), adaptive palette 48,
0.16 studs/px, and the area + unsharp 0.9 + gated shadow + adaptive CIELAB chain. That chain is
now the reusable pipeline default in `tools/assets/pixel.mjs` / `SOFT_SPRITE_DEFAULTS`, and
`assets/sheetmaps/lobby_island.json` stores the approved per-item targets (`scale`/`hero`).
The findings below are the historical investigation record (Phase 1-relative numbers); canonical
previews are regenerated with `node tools/asset-pipeline.mjs preview lobby_island`.
Nothing has been extracted, approved, processed, uploaded or linked yet, and the original
artwork, map and gameplay are unchanged.

Question: the Phase 1 previews look lower quality than the artwork sheet. Where does the loss
come from, and which conversion keeps the artwork beautiful at game size?

All preview images are in `assets/previews/lobby_island/lab/` (git-ignored; rebuild with
`node tools/asset-quality-lab.mjs deliver` or `node tools/asset-quality-lab.mjs stats2`).

## How the comparison was made

- Every column shows the object at the **same on-screen size**, so the original is never compared
  enlarged against a smaller conversion. The original (left column) is a smooth high-quality
  re-render of the source crop at that same size. Converted columns show the real 1x art pixels
  expanded with nearest-neighbor (6 screen px per current 1x art pixel; 4 per 1.5x art pixel;
  3 per 2x art pixel).
- Error numbers: mean CIELAB color difference (delta-E) and RGB RMSE against the original at its
  display size, averaged over all 64 items. Lower is better for color fidelity, but the numbers
  do not see crispness, so the images decide.
- Baseline = current pipeline: area-average downscale, smart shadow (tint + bands 0/80/144/255),
  median-cut palette 48.

## 1. Where the quality loss comes from

Stage attribution at the current target sizes (all 64 items):

| Stage | Mean delta-E | RGB RMSE |
|---|---|---|
| Area downscale only, alpha kept | 9.17 | 22.0 |
| + old smart shadow (true color) | 12.04 | 25.4 |
| + median-cut palette 48 (current pipeline) | 12.23 | 25.5 |
| Sharpen + gated shadow, true color | 9.69 | 23.2 |
| Sharpen + gated shadow + adaptive palette 48 (candidate, 1x) | 9.75 | 23.3 |

- **Target resolution (downscaling) causes the largest loss.** The crops are 4x to 9x larger than
  the target (great sakura 471 px -> 80 px). At 1x the art is soft and fine parts disappear.
- **The old smart shadow is the second loss (+2.9 delta-E, 9696 pixels treated as shadow).** It
  treats dark semi-transparent anti-aliasing pixels on tree and cliff edges as cast shadow, tints
  them purple and snaps them to two alpha levels. That adds a dark fringe and eats thin features.
- **Palette reduction is not the main problem (+0.19 delta-E at 1x).** Median cut is slightly worse
  than the adaptive method, but the difference is small.
- **Thin features break at 1x** (visible in `main-small-items.png`): the long vine garland almost
  disappears, the rope fence rope breaks into dots, the double lantern loses its arms, and the
  signpost smears. Finer target size + gated shadow keep them.

## 2. Downscale method experiments (current 1x target)

See `compare-downscale-methods.png`.

| Method | What it does | Result |
|---|---|---|
| Area (current) | box average | Clean but blurry; loses edges and fine parts |
| Nearest | center pixel | Jagged and noisy on painted sources; worst RMSE (29.3) |
| Dominant | per-cell most common color | Sharp, but speckled noise in water, papers, foliage |
| Medoid | real source pixel nearest the cell mean | Slightly crisper than area, still soft; not better than sharpen |
| **Area + unsharp 0.9** | area, then 3x3 unsharp mask on RGB | **Best balance: crisp edges, clean flats, no speckle** |

## 3. Shadow experiments

See `compare-shadow-gated.png`.

- Old smart shadow marked 9696 pixels as shadow; most were dark anti-aliased edges.
- New **gated shadow** only treats a dark semi-transparent pixel as cast shadow when no opaque
  pixel is within 1 pixel. Shadow alpha uses five soft levels (0/48/96/144/192) instead of two,
  tint is softer (0.55 instead of 0.65). Edge pixels use the normal alpha threshold.
- New gated shadow marks 896 pixels as shadow; 55 of 64 items keep a shadow. Ground shadows under
  the trees and fountain remain; the purple fringe on foliage edges is reduced.
- Numerically, gated shadow + sharpen + adaptive 48 at 1x: 9.75 delta-E vs 12.23 for the current
  pipeline.

## 4. Palette experiments

See `compare-palette-2x.png`. Adaptive method: k-means in CIELAB, seeded from median cut, with
color weight `count^0.75` so small vivid details (petals, highlights, outlines) count more.

Mean delta-E at 2x target:

| | true color | adaptive 32 | adaptive 48 | adaptive 64 | adaptive 96 | median 48 |
|---|---|---|---|---|---|---|
| delta-E | 7.83 | 8.06 | 8.00 | 7.97 | 7.93 | 8.13 |

- Adaptive 48 is better than old median 48 (8.00 vs 8.13).
- 64 colors is **not noticeably better** than 48 (0.03 delta-E difference; the comparison image
  looks the same). 32 is slightly flatter in the purple tree and sakura shading but still close.
  96 colors adds nothing visible.
- **Recommendation: 48 colors** with the adaptive method. 64 is acceptable but gives no visible
  gain; 32 is a fallback, not the best.

## 5. Target resolution experiments

Sharpen + gated shadow + adaptive 48, mean delta-E (vs original at same display size):

| Category | 1x (current size) | 1.25x | 1.5x | 2x |
|---|---|---|---|---|
| foliage | 12.11 | 11.07 | 10.81 | 10.22 |
| ground | 6.49 | 5.99 | 5.60 | 5.05 |
| terrain | 6.50 | 5.99 | 5.42 | 5.25 |
| structures | 12.60 | 11.21 | 11.18 | 10.29 |
| **all 64** | **9.75** | **8.87** | **8.57** | **8.00** |
| current pipeline (for reference) | 12.23 | - | - | - |

Visual result (see `main-*.png`): 1.5x is clearly cleaner and closer to the source than the
current 1x output; 2x is closest and looks best for the fountain, notice board, crane, bench, arch
and the great sakura. 1.5x already keeps the thin vines, rope and lantern arms.

## Recommendation

1. **Keep the rule 1 art pixel = 0.16 studs** (same as characters) and **raise the target sizes**.
2. **New targets: 1.5x the current targets for all 64 items** (`round(old * 1.5)`).

   | Item | Current target | 1.5x target | World height at 0.16 studs/px |
   |---|---|---|---|
   | foliage_sakura_great | 80x80 | 120x120 | 12.8 -> 19.2 studs |
   | foliage_sakura | 54x58 | 81x87 | 9.3 -> 13.9 studs |
   | struct_fountain | 56x50 | 84x75 | 8.0 -> 12.0 studs |
   | struct_arch | 30x40 | 45x60 | 6.4 -> 9.6 studs |
   | struct_notice_board | 30x28 | 45x42 | 4.5 -> 6.7 studs |
   | struct_bench | 28x26 | 42x39 | 4.2 -> 6.2 studs |
   | ground_tile_grass | 48x24 | 72x36 | - (isometric tile) |
   | ground_tile_stone_c | 32x16 | 48x24 | - |
   | struct_lantern_double | 16x36 | 24x54 | 5.8 -> 8.6 studs |

3. **Optional 2x targets** for the most detailed hero items if you want maximum fidelity:
   great sakura, sakura, purple tree, fountain, arch, bridge, notice board, crane, bench, cliff
   blocks, big rock, dock set. 2x improves the numbers from 8.57 to 8.00 delta-E and gives visibly
   cleaner stone joints, papers and water. It doubles world size.
4. **Palette: 48 colors**, adaptive k-means in CIELAB, no dithering.
5. **New conversion chain:** crop -> area downscale -> unsharp 0.9 (threshold 3) -> gated shadow
   (gap 1, tint 0.55, bands 0/48/96/144/192) -> adaptive palette 48. Keep the old path as fallback
   until approved.

### Impact on visual scale

At 0.16 studs per pixel the character reference is 5.1 studs tall (32 art px). With 1.5x targets
these sprites become 1.5x larger in the world, because pixel density stays the same:

- great sakura: 12.8 -> 19.2 studs tall (2.5 -> 3.8 character heights)
- fountain: 8.0 -> 12.0 studs tall/wide
- arch: 6.4 -> 9.6 studs tall
- notice board: 4.5 -> 6.7 studs tall (about 1.3 character heights)

At 2x the same numbers double (great sakura 25.6 studs, fountain 16 studs, arch 12.8 studs,
notice board 9.0 studs). The island layout is not built yet (Phase 5 not started), so the larger
sizes can simply be used in the layout. See `scale-impact.png`.

If the current world sizes must stay exactly the same, the alternative is to keep 1.5x/2x art but
lower pixel density to 0.107 / 0.08 studs per pixel. This makes these sprites' pixels smaller than
character pixels (0.16), so it is **not recommended** for a consistent pixel look. At 1.5x the
difference is small; at 2x it is noticeable.

## Deliverable images (`assets/previews/lobby_island/lab/`)

- `main-trees-great-sakura.png`, `main-trees-1.png`, `main-trees-2.png`
- `main-structures.png`, `main-terrain-ground.png`, `main-small-items.png`
  (columns: original | current 1x | improved 1.5x | improved 2x, all at the same display size)
- `compare-downscale-methods.png` (area, nearest, dominant, medoid, sharpen at current 1x)
- `compare-palette-2x.png` (true color, adaptive 32/48/64/96 at 2x)
- `compare-shadow-gated.png` (old smart vs new gated vs hard alpha at 2x)
- `scale-impact.png` (character vs sprites at 1x/1.5x/2x, same pixel density)
- `candidate-contact-1.5x.png` and `candidate-contact-2x.png` (all 64 items, candidate method;
  rebuild with `node tools/asset-quality-lab.mjs sheets`)
- `stats-candidates.json` (per-item measurements)

## Tools added

- Investigation stage: `tools/assets/lab.mjs` held the experiments above. After approval, the
  production implementations moved to `tools/assets/pixel.mjs` (`sharpenImage`,
  `resizeAreaSharp`, `processAlphaGated`, `buildPaletteAdaptive`, `quantizeColorsLab`,
  `srgbToLab`) and `lab.mjs` delegates to them; the lab keeps only the experiment-only
  downscalers (`resizeDominant`, `resizeMedoid`, `resizeHybrid`), `convertLab`,
  `measureAgainstSource` and render helpers.
- `tools/asset-quality-lab.mjs`: `stats`, `stats2`, `compare`, `closeups`, `methods`, `candidates`,
  `sheets`, `deliver`. Read-only for source artwork; writes only to the git-ignored preview folder.
  It divides the approved sheet-map targets back to Phase 1 targets so the historical numbers
  above remain reproducible.
