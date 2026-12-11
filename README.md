# sketchloop

[![skills.sh](https://skills.sh/b/alexander-posztos/sketchloop)](https://skills.sh/alexander-posztos/sketchloop)

Sketchloop is an [agent skill](https://agentskills.io) that lets your coding agent create hand-drawn diagrams and animated explainers. Ask it to *"draw this as a hand-drawn diagram"* and you get back a real image. The agent writes a [D2](https://d2lang.com) text file, renders it offline to a sketchy PNG or animated GIF, then **looks at the rendered image and fixes its own diagram** in a short loop.

![How sketchloop works, animated on a light whiteboard and rendered offline by sketchloop itself](examples/sketchloop-explainer.gif)

## Install

Install [`d2`](https://d2lang.com) (`>= 0.10.0`), then add the skill via [skills.sh](https://skills.sh/alexander-posztos/sketchloop):

```bash
brew install d2
npx skills add alexander-posztos/sketchloop
```

Works in Claude Code, Codex CLI, Cursor, Copilot CLI, Antigravity, and any other harness that supports the [Agent Skills](https://agentskills.io) format.

<details>
<summary>Manual install / other D2 install options</summary>

Other D2 install routes (`uvx d2lang`, Linux and Windows releases) are at [d2lang.com](https://d2lang.com). On Windows, run `render.sh` via Git Bash or WSL.

To install manually from a checkout (or symlink `skills/sketchloop` so `git pull` keeps it current):

```bash
git clone https://github.com/alexander-posztos/sketchloop
cp -R sketchloop/skills/sketchloop ~/.agents/skills/sketchloop
```

</details>

## Why sketchloop

I often find it hard to understand complex ideas just by reading text in a terminal. I'm a visual learner, so I like having my agent draw me an image instead. Those drawings were hit or miss though, with broken layouts, unreadable labels, and fragile browser tooling behind the scenes. I built sketchloop to get consistent, readable hand-drawn diagrams.

The only runtime dependency is [`d2`](https://d2lang.com) with the bundled [Excalifont](https://plus.excalidraw.com/excalifont) hand font. The skill tells the agent to **look at its rendered output and keep fixing layout defects until it reads cleanly** (hence, sketch*loop*), backed by heuristics that keep graphs legible (cap chain lengths, wrap peers into grids, split oversized flows, keep dark chalkboard contrast readable).

Every run writes three files into `sketches/`, giving you the **`.png`** or animated **`.gif`** (to view or share), the **`.svg`** (vector, self-contained, animated when using `steps`), and the editable **`.d2`** source.

## Use

Ask in plain language:

> "Draw a hand-drawn architecture diagram of this repo: the main components and how they talk to each other."

You can ask for a light whiteboard look (default), a dark chalkboard theme, or a step-by-step animated GIF explainer. You can also drive the renderer directly:

```bash
./skills/sketchloop/render.sh diagram.d2                # light whiteboard -> .svg + .png
D2_THEME=200 ./skills/sketchloop/render.sh diagram.d2   # dark chalkboard -> .svg + .png
./skills/sketchloop/render.sh explainer.d2              # animated steps -> .svg + .gif + storyboard PNG
```

| Dark chalkboard ([source](skills/sketchloop/examples/dark-chalkboard-api.d2)) | Light whiteboard ([source](skills/sketchloop/examples/web-architecture.d2)) |
|---|---|
| ![Dark chalkboard architecture diagram](examples/dark-chalkboard-api.png) | ![Light whiteboard architecture diagram](examples/web-architecture.png) |

More worked `.d2` sources live in [skills/sketchloop/examples/](skills/sketchloop/examples/), with rendered previews in [examples/](examples/).

## How it works

```
diagram.d2  ->  d2 validate  ->  d2 --sketch + Excalifont  ->  PNG / GIF + SVG  ->  inspect & fix
```

The agent writes `.d2` text and `render.sh` validates it, compiles it offline with D2's built-in rasterizer and bundled Excalifont, and reports dimensions and aspect ratio. For animated diagrams, it also runs `d2 lint --motion` and writes a `<topic>-storyboard.png` contact sheet so the agent can visually inspect every beat.

### The self-correction loop

The loop matters when a first draft comes out wrong. For example, a 9-step JWT flow written as one chain renders as an unreadable 7108 x 336 strip (21.15:1). The agent reads the PNG, sees the strip warning, reorganizes all 9 nodes into three phase columns, and re-renders clean at 1.76:1. It stops after 2-3 passes.

![Before and after one self-correction pass: a 7108x336 strip becomes a clean 1.76:1 three-column diagram with all 9 nodes preserved](demo/before-after.png)

## Credit

Built on [D2](https://d2lang.com) and [Excalifont](https://plus.excalidraw.com/excalifont) (SIL OFL 1.1). The look-and-fix loop was inspired by [`coleam00/excalidraw-diagram-skill`](https://github.com/coleam00/excalidraw-diagram-skill).

## License

MIT for the skill code, docs, and examples ([LICENSE](LICENSE)). The bundled font is licensed separately under [SIL Open Font License 1.1](THIRD_PARTY_LICENSES.md).
