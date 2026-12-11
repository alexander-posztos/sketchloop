# sketchloop

A model- and harness-agnostic agent skill that lets coding agents author [D2](https://d2lang.com) diagrams and render them offline to hand-drawn static PNGs, dark chalkboard diagrams, and animated whiteboard explainer GIFs/SVGs, then visually inspect and fix their own output in a short loop.

## Core pipeline (implemented in `skills/sketchloop/render.sh`)

1. Agent writes a `.d2` file (declarative structure, auto-layout via `dagre`, `tala`, or `elk`), reading one of the 4 branch examples in `skills/sketchloop/examples/` when authoring dark themes, animated explainers, or split flows.
2. `render.sh` checks `d2 >= 0.10.0` (via `d2 storyboard` presence), exports `D2_SKETCH=1` and the four native `D2_FONT_*` env vars pointing at bundled Excalifont, runs `d2 validate --warn unmatched-glob --warn overwritten-style`, and runs four fast source `WARN` checks (remote `icon:` URLs, `underline` annotations, light `style.fill` hexes on dark themes, and `animate-interval <= animate-duration`).
3. Static mode sets `D2_ANIMATE_INTERVAL=0` and renders `.svg` + `.png` (or a single board via `D2_SKETCH_TARGET`). Animated mode runs `d2 lint --motion` (rewriting `err:` to `WARN`), renders the `.gif` first through the `0.8 -> 0.7 -> 0.6 -> 0.5` scale ladder (aborting immediately on D2's per-frame glyph path-command limit), then writes `.svg` and `<base>-storyboard.png`, runs `chmod +r`, and checks the SVG `viewBox` aspect ratio (`WARN` past 3:1).
4. Agent inspects the PNG or storyboard against a checkable exit list (zero stderr `WARN`s/errors, <=3:1 aspect, every requested fact present, clear contrast/anchoring), iterating up to 3 renders and naming any remaining defect if capped.

## Key decisions

- **Single runtime dependency (`d2 >= 0.10.0`).** D2 0.9+ added a pure-Go rasterizer and bundled TALA; D2 0.10+ added `validate`, `storyboard`, `lint --motion`, animated `steps`, and `annotation` marks. `render.sh` relies on D2's native `D2_THEME`, `D2_DARK_THEME`, `D2_LAYOUT`, and `D2_PAD` env vars instead of wrapping them.
- **Lean skill payload (`skills/sketchloop/`).** Holds only `SKILL.md`, `render.sh`, bundled Excalifont + OFL, and the 4 linked `.d2` examples (~250 KB total), so `npx skills add` never copies ~22 MB of showcase media, tests, or maintainer docs.
- **Clean SPDX MIT license.** `LICENSE` contains only standard MIT text so GitHub Licensee detects `MIT`; Excalifont's SIL OFL 1.1 notice lives in `THIRD_PARTY_LICENSES.md` and `skills/sketchloop/assets/Excalifont-OFL.txt`.
- **Portable frontmatter.** `SKILL.md` keeps only `name` and `description` so every Agent Skills harness loads it cleanly.

## Repo layout

- `skills/sketchloop/SKILL.md`: workflow, branch example pointers, checkable exit loop, silent D2 gotchas.
- `skills/sketchloop/render.sh`: lean (~130-line) wrapper around native `d2` (`--help`, `D2_SKETCH_TARGET`, `D2_SKETCH_SCALE`, 4 source `WARN` checks, GIF scale ladder, aspect gate).
- `skills/sketchloop/assets/`: bundled `Excalifont-Regular.ttf` and `Excalifont-OFL.txt`.
- `skills/sketchloop/examples/`: the 4 branch `.d2` templates (`web-architecture`, `dark-chalkboard-api`, `cache-coalescing-animated`, `checkout-1-payment`).
- `examples/`: rendered showcase PNG/GIF/SVG previews plus the extra `.d2` gallery sources.
- `test.sh`: offline test suite covering `--help`, static/dark/markdown/animated renders, `D2_SKETCH_TARGET`, failure preservation, the 4 source warnings, and all 4 skill examples.
- `demo/`: README demo assets (`loop-demo.gif`, 9-node `before-after.png`, `build-demo.sh`).
