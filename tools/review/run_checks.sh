#!/usr/bin/env bash
# PR review checks (docs/REVIEW.md, R1–R6).
#
# Usage: tools/review/run_checks.sh [BASE]        BASE defaults to origin/main
# Env:   GODOT=path/to/godot                      defaults to `godot` on PATH
#        REVIEW_LOG_DIR=dir                       defaults to /tmp/review_logs
#        REVIEW_TIER=docs|assets|map|code         force a tier instead of detecting it
#        REVIEW_STEPS=all|preflight|r1,r6,...     subset of steps to run (default: all)
#        REVIEW_SHARD=INDEX/TOTAL                 1-based test shard for R3 (e.g. 1/6)
#        REVIEW_JOBS=N                            parallel workers for R3 (0/empty = auto)
#        REVIEW_TEST_TIMEOUT=SEC                  per-test timeout for R3/R4 (default: 240)
#        REVIEW_SKIP_FIXTURE=1                    skip fixture_test in R3 (covered by R4)
#        REVIEW_NO_BASELINE=1                     skip the fixture baseline run on BASE
#        REVIEW_GITHUB_OUTPUT=path                if set, writes `tier=<name>` for CI
#
# Prints a short summary only; full logs go to REVIEW_LOG_DIR. Exit code is 1 if
# any check FAILs. WARN lines do not fail the run; the reviewer must look at them.
# Runs on a clean checkout of the PR head. It regenerates maps/ for R5 and then
# restores maps/, and creates a temporary worktree of BASE for the fixture baseline.

set -u
BASE="${1:-origin/main}"
GODOT="${GODOT:-godot}"
command -v "$GODOT" > /dev/null 2>&1 || [ ! -x "$HOME/.local/bin/godot" ] || GODOT="$HOME/.local/bin/godot"
LOG="${REVIEW_LOG_DIR:-/tmp/review_logs}"
TEST_TIMEOUT="${REVIEW_TEST_TIMEOUT:-240}"
STEPS="${REVIEW_STEPS:-all}"
[ "$STEPS" = "preflight" ] && STEPS="r1,r6,r5"
ROOT="$(git rev-parse --show-toplevel)" || exit 2
cd "$ROOT"
rm -rf "$LOG" && mkdir -p "$LOG"

FAILS=0
WARNS=0
fail() { echo "FAIL  $*"; FAILS=$((FAILS + 1)); }
warn() { echo "WARN  $*"; WARNS=$((WARNS + 1)); }
ok()   { echo "ok    $*"; }
info() { echo "      $*"; }

want_step() {
	case ",$STEPS," in
		*,all,*|*,"$1",*) return 0 ;;
		*) return 1 ;;
	esac
}

# Only compute merge-base and diff when needed (tier auto-detection or r1/r6/r5).
NEED_DIFF=0
[ -z "${REVIEW_TIER:-}" ] && NEED_DIFF=1
(want_step r1 || want_step r6 || want_step r5) && NEED_DIFF=1

CHANGED=""
ADDED=""
if [ "$NEED_DIFF" = 1 ]; then
	MB="$(git merge-base "$BASE" HEAD)" || { echo "cannot find merge base with $BASE"; exit 2; }
	git diff --name-status -M "$MB" HEAD > "$LOG/changed.txt"
	CHANGED="$(cut -f2- "$LOG/changed.txt" | tr '\t' '\n' | sort -u)"
	ADDED="$(awk -F'\t' '$1=="A"{print $2} $1 ~ /^R/{print $3}' "$LOG/changed.txt")"
	# Added lines of text files, with their file names, for the grep checks below.
	git diff -U0 --no-color "$MB" HEAD -- . ':!*.glb' ':!*.blend' ':!*.png' ':!*.jpg' ':!*.jpeg' ':!*.webp' \
		':!*.wav' ':!*.ogg' ':!*.mp3' ':!*.ttf' ':!*.otf' ':!*.zip' \
		| awk '/^\+\+\+ b\//{f=substr($0,7); next} /^\+/ && !/^\+\+\+/{print f ":" substr($0,2)}' > "$LOG/added_lines.txt"
	echo "== review checks: $(git rev-parse --short HEAD) against $BASE ($(git rev-parse --short "$MB"))"
	info "$(echo "$CHANGED" | grep -c . ) files changed, $(wc -l < "$LOG/added_lines.txt") added text lines"
else
	echo "== review checks: $(git rev-parse --short HEAD) (steps=$STEPS)"
fi

# ---------------------------------------------------------------- tier
tier_of() {
	case "$1" in
		.github/workflows/*|tools/review/*) echo 3 ;;
		*.md|docs/*|LICENSE*|.github/*|.cursor/*|.specs/*|.audit/*) echo 0 ;;
		assets/*|art_source/*) echo 1 ;;
		maps/*|tools/gen_zones.py) echo 2 ;;
		*) echo 3 ;;
	esac
}
TIER=0
while IFS= read -r f; do
	[ -z "$f" ] && continue
	t="$(tier_of "$f")"; [ "$t" -gt "$TIER" ] && TIER="$t"
done <<< "$CHANGED"
case "${REVIEW_TIER:-}" in docs) TIER=0;; assets) TIER=1;; map) TIER=2;; code) TIER=3;; esac
TIER_NAME=(docs assets map code)
echo "== tier: ${TIER_NAME[$TIER]}"
if [ -n "${REVIEW_GITHUB_OUTPUT:-}" ]; then
	echo "tier=${TIER_NAME[$TIER]}" >> "$REVIEW_GITHUB_OUTPUT"
fi

if [ "$NEED_DIFF" = 1 ]; then
	# Prompts for targeted checks and separate maintainer approval (docs/REVIEW.md section 4).
	SHARED="$(grep -E '^(ARCHITECTURE\.md$|docs/adr/|autoload/|project\.godot$|components/collision_layers\.gd$)' <<< "$CHANGED")"
	POLICY="$(grep -E '^(CONTRIBUTING\.md$|AGENTS\.md$|docs/REVIEW\.md$|\.github/|\.cursor/|tools/review/)' <<< "$CHANGED")"
	REMOVED="$(awk -F'\t' '$1 == "D" || $1 ~ /^R/ {print $2}' "$LOG/changed.txt")"
	[ -n "$SHARED" ] && warn "targeted review (shared contracts): $(paste -sd ',' <<< "$SHARED")"
	[ -n "$REMOVED" ] && warn "targeted review (removed paths): $(paste -sd ',' <<< "$REMOVED")"
	[ -n "$POLICY" ] && warn "maintainer approval (review rules or tooling): $(paste -sd ',' <<< "$POLICY")"
fi

# ---------------------------------------------------------------- R1 merge
if want_step r1; then
	echo "== R1 merge with $BASE"
	if git merge-tree --write-tree --quiet "$BASE" HEAD > /dev/null 2>&1; then
		ok "merges cleanly"
	else
		fail "conflicts with $BASE"
		git merge-tree --write-tree --name-only "$BASE" HEAD 2>/dev/null | sed -n '2,20p' | sed 's/^/      /'
	fi
fi

# ---------------------------------------------------------------- R6 hygiene (every tier)
if want_step r6; then
	echo "== R6 file hygiene"
	r6=0
	bad_paths="$(echo "$CHANGED" | grep -E '(^|/)\.godot/|(^|/)export_presets\.cfg$|\.(zip|rar|7z|unitypackage)$|^third_party_sources/')"
	[ -n "$bad_paths" ] && { fail "files that must not be committed: $(echo $bad_paths)"; r6=1; }

	# Repo-wide .gd.uid check on HEAD (excludes hidden dirs like .audit/.specs/.godot and .gdignore subtrees).
	missing_uids="$(python3 -c '
import os, subprocess
tracked = set(subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "HEAD"], text=True).splitlines())
ignored = set()
for p in tracked:
    if os.path.basename(p) == ".gdignore":
        ignored.add(os.path.dirname(p))
for f in sorted(p for p in tracked if p.endswith(".gd")):
    parts = f.split("/")
    if any(part.startswith(".") for part in parts) or parts[0] == "third_party_sources":
        continue
    d = os.path.dirname(f)
    skip = False
    while d:
        if d in ignored:
            skip = True
            break
        d = os.path.dirname(d)
    if not skip and f"{f}.uid" not in tracked:
        print(f)
')"
	if [ -n "$missing_uids" ]; then
		while IFS= read -r f; do
			[ -z "$f" ] && continue
			fail "$f has no $f.uid"
			r6=1
		done <<< "$missing_uids"
	fi

	while IFS= read -r f; do
		[ -z "$f" ] && continue
		case "$f" in
			assets/*.glb|assets/*.gltf)
				git cat-file -e "HEAD:$f.import" 2>/dev/null || { fail "$f has no $f.import"; r6=1; }
				git show HEAD:docs/ASSETS.md 2>/dev/null | grep -qF "$(basename "$f")" \
					|| info "$f has no entry in docs/ASSETS.md (treated as self-made model)" ;;
			assets/*.png|assets/*.jpg|assets/*.jpeg|assets/*.webp|assets/*.wav|assets/*.ogg|assets/*.mp3|assets/*.ttf|assets/*.otf)
				git cat-file -e "HEAD:$f.import" 2>/dev/null || { fail "$f has no $f.import"; r6=1; }
				git show HEAD:docs/ASSETS.md 2>/dev/null | grep -qF "$(basename "$f")" \
					|| { fail "$f is not listed in docs/ASSETS.md"; r6=1; } ;;
		esac
	done <<< "$ADDED"
	grep -E '^docs/ASSETS\.md:.*(待确认|待定|未知|不明|TBD|TODO|unknown|\?\?)' "$LOG/added_lines.txt" > "$LOG/r6_license.txt" \
		&& { fail "docs/ASSETS.md has an unconfirmed source or license:"; head -5 "$LOG/r6_license.txt" | sed 's/^/      /'; r6=1; }
	grep -E '(/home/[a-z]|/Users/[A-Za-z]|[A-Z]:\\\\(Users|Program)|/mnt/[a-z]/)' "$LOG/added_lines.txt" | grep -vE '^(docs|tools/review|\.specs|\.audit)/' > "$LOG/r6_paths.txt" \
		&& { fail "absolute local paths outside docs/:"; head -5 "$LOG/r6_paths.txt" | sed 's/^/      /'; r6=1; }
	grep -E '(BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|github_pat_|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|(api[_-]?key|secret|password|token)[[:space:]]*[:=][[:space:]]*["'"'"'][^"'"'"']{8,})' "$LOG/added_lines.txt" | grep -v '^tools/review/' > "$LOG/r6_secrets.txt" \
		&& { fail "looks like a secret:"; cut -c1-120 "$LOG/r6_secrets.txt" | head -5 | sed 's/^/      /'; r6=1; }
	[ "$r6" = 0 ] && ok "no hygiene problems"

	# Architecture hints from added lines. Heuristics: WARN, the reviewer decides.
	grep -E '^(components|weapons|actors)/[^:]*\.gd:.*\bRunState\b' "$LOG/added_lines.txt" > "$LOG/arch_runstate.txt" \
		&& { warn "rule 1: RunState used in components/weapons/actors:"; head -5 "$LOG/arch_runstate.txt" | sed 's/^/      /'; }
	grep -E '^(components|weapons|actors|zone|buffs)/[^:]*\.gd:.*(get_node\("/root|get_tree\(\)\.get_nodes_in_group|get_first_node_in_group)' "$LOG/added_lines.txt" > "$LOG/arch_lookup.txt" \
		&& { warn "rule 1: path or group lookup:"; head -5 "$LOG/arch_lookup.txt" | sed 's/^/      /'; }
	grep -E '^(components|weapons|actors)/[^:]*\.gd:.*\b(ZoneDirector|zone_director|HUD|ui/)' "$LOG/added_lines.txt" > "$LOG/arch_direction.txt" \
		&& { warn "rule 4: lower layer refers to zone/ui:"; head -5 "$LOG/arch_direction.txt" | sed 's/^/      /'; }
	grep -E '^(zone|actors|components|weapons|buffs)/[^:]*\.gd:.*(randomize\(\)|Time\.get_ticks_|Time\.get_unix_time|OS\.get_unix_time|Time\.get_datetime)' "$LOG/added_lines.txt" > "$LOG/arch_clock.txt" \
		&& { warn "rule 5 (AC-07): wall clock or randomize():"; head -5 "$LOG/arch_clock.txt" | sed 's/^/      /'; }
	grep -E '\.gd:.*collision_(layer|mask)[[:space:]]*=[[:space:]]*[0-9]' "$LOG/added_lines.txt" > "$LOG/arch_layers.txt" \
		&& { warn "collision layer as a number, use CollisionLayers:"; head -5 "$LOG/arch_layers.txt" | sed 's/^/      /'; }
fi

# ---------------------------------------------------------------- R5 maps (pure Python, no Godot)
if want_step r5 && [ "$TIER" -ge 2 ] && echo "$CHANGED" | grep -qE '^(maps/|tools/gen_zones\.py)'; then
	echo "== R5 maps come from tools/gen_zones.py"
	if python3 tools/gen_zones.py > "$LOG/gen_zones.log" 2>&1; then
		drift="$(git status --porcelain -- maps/)"
		if [ -n "$drift" ]; then
			fail "regenerating changes maps/ (edited by hand, or not regenerated):"
			echo "$drift" | head -10 | sed 's/^/      /'
		else
			ok "regenerated maps/ match the commit"
		fi
		git checkout -q -- maps/ && git clean -qfd -- maps/
	else
		fail "tools/gen_zones.py failed:"; tail -5 "$LOG/gen_zones.log" | sed 's/^/      /'
	fi
fi

# ---------------------------------------------------------------- Godot helpers
run_godot_isolated() { # name, timeout, workdir, args...
	local name="$1" t="$2" workdir="$3"; shift 3
	local tmp_xdg
	tmp_xdg="$(mktemp -d)"
	mkdir -p "$tmp_xdg/data" "$tmp_xdg/config"
	(
		cd "$workdir" || exit 2
		XDG_DATA_HOME="$tmp_xdg/data" XDG_CONFIG_HOME="$tmp_xdg/config" \
			timeout "$t" "$GODOT" --headless "$@"
	) > "$LOG/$name.log" 2>&1
	local rc=$?
	rm -rf "$tmp_xdg"
	return "$rc"
}

# Leak reports printed at exit exist on main already (weapons_test); they are not PR errors.
godot_errors() {
	grep -E '^(SCRIPT )?ERROR|^USER ERROR|Parse Error|Failed to load' "$1" \
		| grep -vE 'resources still in use at exit|ObjectDB instances leaked at exit|RID allocations .* leaked at exit'
}

check_godot_bin() {
	if ! command -v "$GODOT" > /dev/null 2>&1 && [ ! -x "$GODOT" ]; then
		fail "Godot not found (set GODOT)"
		return 1
	fi
	return 0
}

# ---------------------------------------------------------------- R2 import
if want_step r2 && [ "$TIER" -ge 1 ]; then
	echo "== R2 import"
	if check_godot_bin; then
		had_godot_cache=0
		[ -d "$ROOT/.godot" ] && had_godot_cache=1
		cold_retry=0
		run_godot_isolated import 600 "$ROOT" --import --path .
		rc=$?
		errs="$(godot_errors "$LOG/import.log")"
		if { [ "$rc" != 0 ] || [ -n "$errs" ]; } && [ "$had_godot_cache" = 1 ]; then
			err_count=0
			[ -n "$errs" ] && err_count="$(printf '%s\n' "$errs" | grep -c .)"
			cp -f "$LOG/import.log" "$LOG/import_cached.log"
			info "cached .godot/ import failed (exit $rc, $err_count error lines); clearing .godot/ and retrying cold import"
			rm -rf "$ROOT/.godot"
			cold_retry=1
			run_godot_isolated import 600 "$ROOT" --import --path .
			rc=$?
			errs="$(godot_errors "$LOG/import.log")"
		fi
		if [ "$rc" != 0 ] || [ -n "$errs" ]; then
			err_count=0
			[ -n "$errs" ] && err_count="$(printf '%s\n' "$errs" | grep -c .)"
			if [ "$cold_retry" = 1 ]; then
				fail "cold import retry exit $rc, $err_count error lines (after clearing .godot/)"
			else
				fail "import exit $rc, $err_count error lines (cold)"
			fi
			[ -n "$errs" ] && printf '%s\n' "$errs" | sort | uniq -c | sort -rn | head -10 | sed 's/^/      /'
		elif [ "$cold_retry" = 1 ]; then
			ok "cold import retry succeeded after clearing stale .godot/ cache ($("$GODOT" --version 2>/dev/null | head -1))"
		elif [ "$had_godot_cache" = 1 ]; then
			ok "imports with no errors using cached .godot/ ($("$GODOT" --version 2>/dev/null | head -1))"
		else
			ok "cold import succeeded with no errors ($("$GODOT" --version 2>/dev/null | head -1))"
		fi
	fi
fi

fixture_hashes() { sed -n '/^== hashes/,$p' "$1" | grep -E '^   FX-' ; }

# ---------------------------------------------------------------- R3 headless tests
if want_step r3 && [ "$TIER" -ge 3 ]; then
	echo "== R3 headless tests"
	if check_godot_bin; then
		# Ensure .godot/ exists if R3 is run standalone without R2 (e.g. cache miss in CI shard).
		if [ ! -d "$ROOT/.godot" ]; then
			info "warming .godot/ import cache before R3"
			run_godot_isolated import_warm 600 "$ROOT" --import --path . || true
		fi
		r3_args=(--godot "$GODOT" --log-dir "$LOG" --timeout "$TEST_TIMEOUT" --summary-json "$LOG/r3_summary.json")
		[ -n "${REVIEW_JOBS:-}" ] && r3_args+=(--jobs "$REVIEW_JOBS")
		[ -n "${REVIEW_SHARD:-}" ] && r3_args+=(--shard "$REVIEW_SHARD")
		[ "${REVIEW_SKIP_FIXTURE:-0}" = 1 ] && r3_args+=(--skip-fixture)
		python3 "$ROOT/tools/review/run_tests.py" "${r3_args[@]}"
		r3_rc=$?
		if [ -f "$LOG/r3_summary.json" ]; then
			r3_fails="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["failed"])' "$LOG/r3_summary.json")"
			r3_warns="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["warned"])' "$LOG/r3_summary.json")"
			FAILS=$((FAILS + r3_fails))
			WARNS=$((WARNS + r3_warns))
		elif [ "$r3_rc" != 0 ]; then
			FAILS=$((FAILS + 1))
		fi
	fi
fi

# ---------------------------------------------------------------- R4 fixture hashes (AC-07)
if want_step r4 && [ "$TIER" -ge 3 ]; then
	echo "== R4 fixture hashes (AC-07)"
	if check_godot_bin; then
		if [ ! -d "$ROOT/.godot" ]; then
			info "warming .godot/ import cache before R4"
			run_godot_isolated import_warm 600 "$ROOT" --import --path . || true
		fi
		if [ ! -f "$LOG/fixture_test.log" ]; then
			s=$SECONDS
			run_godot_isolated fixture_test "$TEST_TIMEOUT" "$ROOT" --fixed-fps 60 --path . res://tests/fixture_test.tscn
			fx_rc=$?
			if [ "$fx_rc" != 0 ]; then
				fail "fixture_test exit $fx_rc ($((SECONDS - s))s)"
				grep -E '\[FAIL\]|SCRIPT ERROR|^ERROR' "$LOG/fixture_test.log" | head -8 | cut -c1-160 | sed 's/^/      /'
			else
				ok "fixture_test passed ($((SECONDS - s))s)"
			fi
		fi
		fixture_hashes "$LOG/fixture_test.log" > "$LOG/hashes_head.txt"
		if [ ! -s "$LOG/hashes_head.txt" ]; then
			fail "no '== hashes' section in fixture_test output"
		elif [ "${REVIEW_NO_BASELINE:-0}" = 1 ]; then
			info "baseline skipped; head hashes:"; sed 's/^/      /' "$LOG/hashes_head.txt"
		else
			# Hashes depend on the machine, so compare with BASE run here, not with docs.
			wt_root="$(mktemp -d)"
			wt="$wt_root/base"
			if git worktree add -q --detach "$wt" "$BASE" > /dev/null 2>&1; then
				if [ -d "$ROOT/.godot" ] && cmp -s "$ROOT/project.godot" "$wt/project.godot"; then
					cp -a "$ROOT/.godot" "$wt/.godot"
				fi
				run_godot_isolated base_import 600 "$wt" --import --path . || true
				run_godot_isolated fixture_base "$TEST_TIMEOUT" "$wt" --fixed-fps 60 --path . res://tests/fixture_test.tscn || true
				git worktree remove --force "$wt" > /dev/null 2>&1 || rm -rf "$wt"
				rm -rf "$wt_root"
				fixture_hashes "$LOG/fixture_base.log" > "$LOG/hashes_base.txt"
				if [ ! -s "$LOG/hashes_base.txt" ]; then
					warn "baseline fixture run on $BASE produced no hashes"
				elif diff -q "$LOG/hashes_base.txt" "$LOG/hashes_head.txt" > /dev/null; then
					ok "hashes unchanged from $BASE"
				else
					warn "targeted review (fixture hashes changed; verify expected behavior and repeatability):"
					diff "$LOG/hashes_base.txt" "$LOG/hashes_head.txt" | grep -E '^[<>]' | sed 's/^/      /'
				fi
			else
				rm -rf "$wt_root"
				warn "could not create a worktree for $BASE; baseline skipped"
			fi
		fi
	fi
fi

echo "== summary: tier ${TIER_NAME[$TIER]}, $FAILS FAIL, $WARNS WARN, logs in $LOG"
[ "$FAILS" = 0 ]
