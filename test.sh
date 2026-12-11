#!/usr/bin/env bash
#
# test.sh: focused offline test suite for skills/sketchloop/render.sh.
# Requires only d2 >= 0.10.0. Run: bash test.sh
set -uo pipefail

DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
SKILL_DIR="$DIR/skills/sketchloop"
R="$SKILL_DIR/render.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok() { printf 'ok   - %s\n' "$1"; pass=$((pass+1)); }
no() { printf 'FAIL - %s\n' "$1"; fail=$((fail+1)); }
run() { bash "$R" "$1" "$2" 2>&1 >/dev/null; }

printf 'grid-columns: 3\na;b;c;d;e;f;g;h;i\n'                  > "$TMP/block.d2"
printf 'direction: right\na -> b -> c -> d -> e -> f -> g\n' > "$TMP/strip.d2"
printf 'note: |md\n  ## Check\n  - works -> ok <= 5 ✓\n|\n'  > "$TMP/md.d2"
cat <<'EOF' > "$TMP/anim.d2"
vars.d2-config: { layout-engine: tala; theme: 200; animate-interval: 1800ms; animate-duration: 450ms }
direction: right
a: Edge -> b: Cache -> c: Origin { shape: cylinder }
steps.hit: { annotation: "Cache hit."; b.annotation: "singleflight" { shape: circle; style.stroke: "#fbbf24" } }
EOF

# 1. --help prints usage and env overrides.
help_out="$(bash "$R" --help 2>&1)"
[ $? -eq 0 ] && grep -q 'D2_SKETCH_TARGET' <<<"$help_out" \
  && ok "--help prints usage and env overrides" || no "--help failed"

# 2. Balanced static render: PNG + SVG non-empty, no WARN.
err="$(run "$TMP/block.d2" "$TMP/block.png")"
[ -s "$TMP/block.png" ] && [ -s "$TMP/block.svg" ] && ! grep -q WARN <<<"$err" \
  && ok "static: PNG + SVG non-empty, no WARN" || no "static: failed or unexpected WARN ($err)"

# 3. Strip fixture triggers aspect WARN.
grep -q 'WARN aspect' <<<"$(run "$TMP/strip.d2" "$TMP/strip.png")" \
  && ok "strip: aspect gate WARNs" || no "strip: aspect gate missed"

# 4. Native D2_THEME=200 dark render + Markdown/Unicode render cleanly.
dark_err="$(D2_THEME=200 bash "$R" "$TMP/block.d2" "$TMP/dark.png" 2>&1 >/dev/null)"
[ -s "$TMP/dark.png" ] && ! grep -q WARN <<<"$dark_err" \
  && ok "D2_THEME=200: dark PNG clean" || no "D2_THEME=200: failed ($dark_err)"

md_err="$(run "$TMP/md.d2" "$TMP/md.png")"
[ -s "$TMP/md.png" ] && ! grep -q WARN <<<"$md_err" \
  && ok "markdown + unicode: PNG clean" || no "markdown + unicode: failed ($md_err)"

# 5. Animated auto-detect writes GIF, SVG, and storyboard with stats and no font noise.
anim_out="$(bash "$R" "$TMP/anim.d2" 2>"$TMP/anim.err")"
[ "$anim_out" = "$TMP/anim.gif" ] && [ -s "$TMP/anim.gif" ] && [ -s "$TMP/anim.svg" ] && [ -s "$TMP/anim-storyboard.png" ] \
  && grep -qE 'aspect [0-9.]+:1, scale [0-9.]+, GIF ' "$TMP/anim.err" && ! grep -q '^info: font ' "$TMP/anim.err" \
  && ok "animated: GIF, SVG, storyboard + stats clean" || { cat "$TMP/anim.err" >&2; no "animated: failed"; }

# 6. D2_SKETCH_TARGET exports a single step PNG without leaving a stray .svg.
step_out="$(D2_SKETCH_TARGET=steps.hit bash "$R" "$TMP/anim.d2" "$TMP/step.png" 2>"$TMP/step.err")"
[ "$step_out" = "$TMP/step.png" ] && [ -s "$TMP/step.png" ] && [ ! -e "$TMP/step.svg" ] && ! grep -q WARN "$TMP/step.err" \
  && ok "D2_SKETCH_TARGET: single step PNG clean (no stray .svg)" || { cat "$TMP/step.err" >&2; no "D2_SKETCH_TARGET: failed"; }

# 7. Failed compile preserves previous PNG.
cp "$TMP/block.d2" "$TMP/keep.d2"
bash "$R" "$TMP/keep.d2" "$TMP/keep.png" >/dev/null 2>&1
orig_sz="$(wc -c < "$TMP/keep.png")"
printf 'broken: { unclosed\n' > "$TMP/keep.d2"
if bash "$R" "$TMP/keep.d2" "$TMP/keep.png" >/dev/null 2>&1; then
  no "broken input should exit non-zero"
else
  [ "$(wc -c < "$TMP/keep.png")" -eq "$orig_sz" ] \
    && ok "failed compile keeps previous PNG" || no "failed compile clobbered PNG"
fi

# 8. Four source WARN checks fire on known traps.
printf 'a: App { icon: https://example.com/x.svg }\n' > "$TMP/w-icon.d2"
grep -q 'WARN remote icon' <<<"$(bash "$R" "$TMP/w-icon.d2" "$TMP/w-icon.png" 2>&1 >/dev/null || true)" \
  && ok "warn: remote icon URL" || no "warn: missed remote icon"

printf 'a -> b\na.annotation: "note" { shape: underline }\n' > "$TMP/w-under.d2"
grep -q 'WARN underline' <<<"$(run "$TMP/w-under.d2" "$TMP/w-under.png")" \
  && ok "warn: underline annotation" || no "warn: missed underline"

printf 'vars.d2-config.theme: 200\na: API { style.fill: "#fff3bf" }\nb: DB\na -> b\n' > "$TMP/w-fill.d2"
grep -q 'WARN light style.fill' <<<"$(run "$TMP/w-fill.d2" "$TMP/w-fill.png")" \
  && ok "warn: light style.fill on dark theme" || no "warn: missed light fill"

printf 'vars.d2-config: { animate-interval: 450ms; animate-duration: 450ms }\na -> b\nsteps.s1: { a.style.stroke: "#fbbf24" }\n' > "$TMP/w-time.d2"
grep -q 'WARN animate-interval' <<<"$(bash "$R" "$TMP/w-time.d2" "$TMP/w-time.png" 2>&1 >/dev/null || true)" \
  && ok "warn: animate-interval <= animate-duration" || no "warn: missed timing"

# 9. All 3 shipped static examples + 1 animated example target render with zero WARNs.
ex_warns=0
for ex in "$SKILL_DIR"/examples/*.d2; do
  case "$ex" in
    *animated*) e="$(D2_SKETCH_TARGET=steps.coalesce bash "$R" "$ex" "$TMP/ex-anim.png" 2>&1 >/dev/null)" ;;
    *)          e="$(run "$ex" "$TMP/$(basename "$ex" .d2).png")" ;;
  esac
  grep -q WARN <<<"$e" && { printf '  WARN in %s:\n%s\n' "$ex" "$e" >&2; ex_warns=$((ex_warns+1)); }
done
[ "$ex_warns" -eq 0 ] && ok "examples: all 4 skill examples render with zero WARNs" || no "examples: $ex_warns warned"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
