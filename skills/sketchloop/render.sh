#!/usr/bin/env bash
#
# render.sh: render a D2 diagram to a hand-drawn PNG (or animated GIF), browser-free.
# Requires d2 >= 0.10.0 and uses the bundled Excalifont TTF.
#
# Usage:
#   render.sh <diagram.d2> [output.png | output.gif]
#   render.sh -h | --help
#
# Output:
#   Static (.png):   writes <base>.svg and <base>.png; prints PNG path to stdout.
#   Animated (.gif): writes <base>.gif, <base>.svg, and <base>-storyboard.png;
#                    prints GIF path to stdout (stats + storyboard path to stderr).
#   Auto-selects animated mode when the .d2 sets animate-interval (unless D2_SKETCH_TARGET is set).
#
# Env overrides (d2 also reads D2_THEME, D2_DARK_THEME, D2_LAYOUT, D2_PAD natively):
#   D2_SKETCH_TARGET  single board/step to render as PNG (e.g. "steps.coalesce")
#   D2_SKETCH_SCALE   PNG scale (default: 2) or starting GIF scale (default: 0.8)
#   D2_SKETCH_FONT    custom .ttf font path (default: bundled Excalifont)

set -euo pipefail

die()  { printf 'render.sh: %s\n' "$1" >&2; exit 1; }
warn() { printf 'render.sh: WARN %s\n' "$1" >&2; }

case "${1:-}" in
  -h|--help) awk 'NR >= 3 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]:-$0}"; exit 0 ;;
esac

[ $# -ge 1 ] && [ -f "$1" ] || die "usage: render.sh <diagram.d2> [output.png | output.gif] (see --help)"
IN="$1"

# Resolve real script dir (following symlinks) so the bundled font works from ~/.agents/skills/.
src="${BASH_SOURCE[0]:-$0}"
while [ -L "$src" ]; do
  dir="$(cd -P "$(dirname "$src")" && pwd)"
  src="$(readlink "$src")"
  case "$src" in /*) ;; *) src="$dir/$src" ;; esac
done
FONT="${D2_SKETCH_FONT:-$(cd -P "$(dirname "$src")" && pwd)/assets/Excalifont-Regular.ttf}"
[ -f "$FONT" ] || die "font not found: $FONT"

command -v d2 >/dev/null 2>&1 || die "'d2' not found. Install d2 >= 0.10.0 via brew install d2 or https://d2lang.com"
d2 --help 2>&1 | grep -q 'd2 storyboard' || die "d2 $(d2 --version 2>/dev/null | head -1) is too old; sketchloop requires d2 >= 0.10.0"

TARGET="${D2_SKETCH_TARGET:-}"
SRC="$(grep -vE '^[[:space:]]*#' "$IN" || true)"
has() { grep -qE "$1" <<<"$SRC"; }

OUT="${2:-}"
if [ -z "$OUT" ]; then
  if [ -n "$TARGET" ]; then OUT="${IN%.d2}-${TARGET//[^a-zA-Z0-9_-]/-}.png"
  elif has '(^|[[:space:].])animate-interval[[:space:]]*:'; then OUT="${IN%.d2}.gif"
  else OUT="${IN%.d2}.png"; fi
fi
case "$OUT" in *.png|*.gif) ;; *) die "output path must end in .png or .gif: $OUT" ;; esac

BASE="${OUT%.*}"
mkdir -p "$(dirname "$OUT")"

export D2_SKETCH=1 D2_FONT_REGULAR="$FONT" D2_FONT_BOLD="$FONT" D2_FONT_ITALIC="$FONT" D2_FONT_SEMIBOLD="$FONT"
ARGS=()
[ -z "$TARGET" ] || ARGS+=(--target "$TARGET")

# Run d2 synchronously while filtering noisy "info: font ... loaded" lines from stderr.
run_d2() {
  local out rc=0
  out="$("$@" 2>&1)" || rc=$?
  printf '%s\n' "$out" | grep -vE '^info: font |^$' >&2 || true
  return "$rc"
}

val_out="$(d2 validate --warn unmatched-glob --warn overwritten-style -- "$IN" 2>&1)" || { printf '%s\n' "$val_out" | grep -v '^info: font ' >&2 || true; die "d2 validate failed"; }
printf '%s\n' "$val_out" | grep -qiE 'warn|warning' && { printf '%s\n' "$val_out" | grep -v '^info: font ' >&2 || true; } || true

# Four fast source checks for traps that d2 validate / storyboards miss silently.
has '(^|[[:space:].{;])icon[[:space:]]*:[[:space:]]*["'\'']?https?://' && warn "remote icon URL breaks offline rendering. Remove icon: http(s)://..."
has '(^|[[:space:].{;])shape[[:space:]]*:[[:space:]]*underline([[:space:];}]|$)' && warn "underline annotation collides with box text. Use shape: circle or lasso."
if has '(^|[[:space:].{;])theme[[:space:]]*:[[:space:]]*20[01]([[:space:];}]|$)' || [ "${D2_THEME:-}" = 200 ] || [ "${D2_THEME:-}" = 201 ]; then
  has '(^|[[:space:].{;])fill[[:space:]]*:[[:space:]]*["'\'']?#([a-fA-F][0-9a-fA-F]){3}' \
    && warn "light style.fill on a dark theme breaks contrast. Use bright strokes (#fbbf24, #38bdf8) instead."
fi
LC_ALL=C awk '
  function ms(s) { u = (s ~ /ms$/) ? 1 : 1000; sub(/(ms|s)$/, "", s); return s * u }
  match($0, /animate-interval[[:space:]]*:[[:space:]]*[0-9]+(\.[0-9]+)?(ms|s)/) { s = substr($0, RSTART, RLENGTH); sub(/^[^:]*:[[:space:]]*/, "", s); ri = s; iv = ms(s); hi = 1 }
  match($0, /animate-duration[[:space:]]*:[[:space:]]*[0-9]+(\.[0-9]+)?(ms|s)/) { s = substr($0, RSTART, RLENGTH); sub(/^[^:]*:[[:space:]]*/, "", s); rd = s; dv = ms(s); hd = 1 }
  END { if (hi && hd && iv <= dv) printf("render.sh: WARN animate-interval (%s) <= animate-duration (%s) leaves zero hold time. Use e.g. 1800ms and 450ms.\n", ri, rd) > "/dev/stderr" }
' <<<"$SRC"

report_aspect() {
  local vb
  vb="$(grep -oE 'viewBox="[-0-9. ]+"' "$1" | head -1 || true)"
  [ -n "$vb" ] || return 0
  LC_ALL=C awk -v vb="$vb" -v s="$2" -v ex="${3:-}" 'BEGIN {
    gsub(/viewBox="|"/, "", vb); split(vb, a, /[[:space:]]+/)
    w = a[3] + 0; h = a[4] + 0; if (w <= 0 || h <= 0) exit
    r = (w > h) ? w / h : h / w
    printf("render.sh: %d x %d px (aspect %.2f:1%s)\n", w * s, h * s, r, ex) > "/dev/stderr"
    if (r > 3) printf("render.sh: WARN aspect %.2f:1 exceeds 3:1, likely a thin strip. Merge stages to <=5 per axis, grid-columns peers, try D2_LAYOUT=tala, or split into linked diagrams.\n", r) > "/dev/stderr"
  }'
}

if [ "${OUT##*.}" = png ]; then
  scale="${D2_SKETCH_SCALE:-2}"
  export D2_ANIMATE_INTERVAL=0
  if [ -n "$TARGET" ]; then
    run_d2 d2 "${ARGS[@]}" --scale "$scale" -- "$IN" "$OUT"
    chmod +r "$OUT"
  else
    run_d2 d2 -- "$IN" "$BASE.svg"
    run_d2 d2 --scale "$scale" -- "$IN" "$OUT"
    chmod +r "$BASE.svg" "$OUT"
    report_aspect "$BASE.svg" "$scale"
  fi
else
  lint="$(d2 lint --motion -- "$IN" 2>&1 | grep -v '^info: font ' || true)"
  [ -z "$lint" ] || printf '%s\n' "$lint" | sed 's/^err: motion lint reported warnings/render.sh: WARN motion lint reported warnings/' >&2
  # Render GIF first so a raster-cap failure never pairs a stale GIF with a fresh storyboard.
  for scale in "${D2_SKETCH_SCALE:-0.8}" 0.7 0.6 0.5 fail; do
    [ "$scale" != fail ] || die "GIF exceeded d2 raster limits even at scale 0.5. Remove icon.style.animated or simplify the diagram."
    err="$(d2 --pad "${D2_PAD:-28}" --scale "$scale" -- "$IN" "$OUT" 2>&1)" && break
    case "$err" in
      *'path command count exceeds limit'*) die "GIF hit d2's per-frame glyph limit at scale $scale. Remove icon.style.animated, simplify shapes, or use fewer boards." ;;
      *'resolved fallback font bytes exceed limit'*) die "GIF hit d2's fallback-font cap from non-Excalifont glyphs. Use ASCII (->, <=, !=) and avoid emoji." ;;
      *'clip work'*|*'cumulative-pixel limit'*) printf 'render.sh: GIF hit raster limit at scale %s, retrying smaller...\n' "$scale" >&2 ;;
      *) printf '%s\n' "$err" | grep -v '^info: font ' >&2 || true; die "d2 GIF export failed" ;;
    esac
  done
  run_d2 d2 -- "$IN" "$BASE.svg"
  run_d2 d2 storyboard --pad "${D2_PAD:-24}" -- "$IN" "$BASE-storyboard.png"
  chmod +r "$OUT" "$BASE.svg" "$BASE-storyboard.png"
  report_aspect "$BASE.svg" "$scale" ", scale $scale, GIF $(du -h "$OUT" | awk '{print $1}')"
  printf 'render.sh: storyboard -> %s\n' "$BASE-storyboard.png" >&2
fi

printf '%s\n' "$OUT"
