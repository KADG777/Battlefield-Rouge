#!/usr/bin/env bash
# Sync runtime-only project files from WSL to a local Windows NTFS folder so
# Windows Godot opens and plays the project without scanning across 9P.
#
# Usage:
#   tools/sync_win_play.sh [options]
#
# Options:
#   --dest <path>    Target directory (default: ${WSL_MNT_ROOT}/${WIN_DRIVE}/Game_Dev/Battlefield_Rouge_Play)
#   --import         Warm the target .godot/ cache with Windows Godot --headless --import
#   --launch         Open the synced project in Windows Godot editor via PowerShell Start-Process
#   --clean-cache    Remove target .godot/ before syncing (forces a full re-import)
#   --dry-run        Preview rsync changes without modifying the target directory
#   -h, --help       Show this help message
#
# Environment overrides:
#   WIN_DRIVE              Windows drive letter for default paths (default: d)
#   WSL_MNT_ROOT           WSL mount root (default: /mnt)
#   SYNC_WIN_DEST          Default target directory (overridden by --dest)
#   GODOT_WIN_EXE          Windows Godot GUI executable for --launch
#   GODOT_WIN_CONSOLE_EXE  Windows Godot console executable for --import

set -euo pipefail

WSL_MNT_ROOT="${WSL_MNT_ROOT:-/mnt}"
WIN_DRIVE="${WIN_DRIVE:-d}"
DEFAULT_DEST="${WSL_MNT_ROOT}/${WIN_DRIVE}/Game_Dev/Battlefield_Rouge_Play"
DEFAULT_GODOT_GUI="${WSL_MNT_ROOT}/${WIN_DRIVE}/Godot/Godot_v4.7.2-stable_win64.exe"
DEFAULT_GODOT_CONSOLE="${WSL_MNT_ROOT}/${WIN_DRIVE}/Godot/Godot_v4.7.2-stable_win64_console.exe"

DEST="${SYNC_WIN_DEST:-$DEFAULT_DEST}"
GODOT_GUI="${GODOT_WIN_EXE:-$DEFAULT_GODOT_GUI}"
GODOT_CONSOLE="${GODOT_WIN_CONSOLE_EXE:-$DEFAULT_GODOT_CONSOLE}"
DO_IMPORT=0
DO_LAUNCH=0
CLEAN_CACHE=0
DRY_RUN=0

usage() {
	sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
}

die() {
	echo "error: $*" >&2
	exit 1
}

while [ $# -gt 0 ]; do
	case "$1" in
		--dest)
			[ $# -ge 2 ] || die "--dest requires a path argument"
			DEST="$2"
			shift 2
			;;
		--dest=*)
			DEST="${1#--dest=}"
			shift
			;;
		--import)
			DO_IMPORT=1
			shift
			;;
		--launch)
			DO_LAUNCH=1
			shift
			;;
		--clean-cache)
			CLEAN_CACHE=1
			shift
			;;
		--dry-run)
			DRY_RUN=1
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			die "unknown option: $1 (use --help)"
			;;
	esac
done

# Convert Windows-style path (e.g. D:\Game_Dev\...) if passed via --dest.
if [[ "$DEST" =~ ^[A-Za-z]:\\ ]]; then
	command -v wslpath > /dev/null 2>&1 || die "wslpath not found to convert Windows path: $DEST"
	DEST="$(wslpath -u "$DEST")"
fi

command -v rsync > /dev/null 2>&1 || die "rsync is required but not installed. Install it with: sudo apt-get update && sudo apt-get install -y rsync"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
[ -f "$SRC_ROOT/project.godot" ] || die "project.godot not found at repo root: $SRC_ROOT"

# Guard against destructive --delete targets.
DEST="${DEST%/}"
[ -n "$DEST" ] || die "destination path must not be empty"
[ "$DEST" != "/" ] || die "refusing to sync into /"
[ "$DEST" != "$HOME" ] || die "refusing to sync into HOME"
[ "$DEST" != "$SRC_ROOT" ] || die "refusing to sync repo onto itself"

# Exclude VCS, docs, tests, offline tooling, and target-side caches.
# Keep .godot/ and .runtime/ on the destination so repeated opens reuse import cache.
RSYNC_EXCLUDES=(
	--exclude='/.godot/'
	--exclude='/.runtime/'
	--exclude='/.git'
	--exclude='/.github/'
	--exclude='/.cursor/'
	--exclude='/.qoder/'
	--exclude='/.specs/'
	--exclude='/.audit/'
	--exclude='/.local-user/'
	--exclude='/docs/'
	--exclude='/third_party_sources/'
	--exclude='/tests/'
	--exclude='/verification/'
	--exclude='/prototypes/'
	--exclude='/tools/'
	--exclude='/art_source/'
	--exclude='/artifacts/'
	--exclude='/android/'
	--exclude='/import.log'
	--exclude='/export_presets.cfg'
	--exclude='/.gitignore'
	--exclude='/.gitattributes'
	--exclude='/*.md'
	--exclude='/启动游戏.cmd'
	--exclude='__pycache__/'
	--exclude='*.pyc'
	--exclude='*.tmp'
	--exclude='.DS_Store'
	--exclude='Thumbs.db'
)

if [ "$CLEAN_CACHE" = 1 ]; then
	if [ "$DRY_RUN" = 1 ]; then
		echo "[dry-run] would remove cache: $DEST/.godot"
	elif [ -d "$DEST/.godot" ]; then
		echo "== cleaning target .godot/ cache: $DEST/.godot"
		rm -rf "$DEST/.godot"
	fi
fi

if [ "$DRY_RUN" = 0 ]; then
	mkdir -p "$DEST"
fi

RSYNC_ARGS=(
	-a
	--delete
	--no-perms
	--no-owner
	--no-group
	--modify-window=1
	"${RSYNC_EXCLUDES[@]}"
)

if [ "$DRY_RUN" = 1 ]; then
	RSYNC_ARGS+=(--dry-run --itemize-changes --stats)
	echo "== dry-run sync: $SRC_ROOT -> $DEST"
else
	echo "== syncing runtime project: $SRC_ROOT -> $DEST"
fi

t0="$(date +%s%3N)"
rsync "${RSYNC_ARGS[@]}" "$SRC_ROOT/" "$DEST/"
t1="$(date +%s%3N)"
sync_ms=$((t1 - t0))
echo "ok    sync finished in ${sync_ms}ms"

to_win_path() {
	command -v wslpath > /dev/null 2>&1 || die "wslpath is required on WSL to invoke Windows Godot"
	wslpath -w "$1"
}

if [ "$DO_IMPORT" = 1 ]; then
	if [ "$DRY_RUN" = 1 ]; then
		echo "[dry-run] would run headless import with: $GODOT_CONSOLE"
	else
		[ -x "$GODOT_CONSOLE" ] || [ -f "$GODOT_CONSOLE" ] || die "Windows Godot console executable not found: $GODOT_CONSOLE (set GODOT_WIN_CONSOLE_EXE)"
		WIN_DEST="$(to_win_path "$DEST")"
		RUNTIME_DIR="$DEST/.runtime"
		mkdir -p "$RUNTIME_DIR"
		IMPORT_LOG="$RUNTIME_DIR/sync-import.log"
		echo "== warming .godot/ import cache via Windows Godot (--headless --import)"
		ti0="$(date +%s%3N)"
		set +e
		"$GODOT_CONSOLE" --headless --editor --path "$WIN_DEST" --import < /dev/null > "$IMPORT_LOG" 2>&1
		import_rc=$?
		set -e
		ti1="$(date +%s%3N)"
		import_ms=$((ti1 - ti0))
		if [ "$import_rc" != 0 ]; then
			echo "FAIL  import exited with code $import_rc (${import_ms}ms). See $IMPORT_LOG" >&2
			tail -n 30 "$IMPORT_LOG" >&2
			exit "$import_rc"
		fi
		if grep -Eq '^(SCRIPT )?ERROR|^USER ERROR|Parse Error|Failed loading resource:|Failed to load script|Error importing|Failed to instantiate an autoload' "$IMPORT_LOG"; then
			echo "FAIL  import reported errors (${import_ms}ms). See $IMPORT_LOG" >&2
			grep -E '^(SCRIPT )?ERROR|^USER ERROR|Parse Error|Failed loading resource:|Failed to load script|Error importing|Failed to instantiate an autoload' "$IMPORT_LOG" | head -n 20 >&2
			exit 1
		fi
		[ -f "$DEST/.godot/global_script_class_cache.cfg" ] || die "import completed without generating $DEST/.godot/global_script_class_cache.cfg"
		echo "ok    import cache warmed in ${import_ms}ms ($IMPORT_LOG)"
	fi
fi

resolve_powershell() {
	if [ -n "${POWERSHELL_EXE:-}" ] && [ -x "$POWERSHELL_EXE" ]; then
		echo "$POWERSHELL_EXE"
		return 0
	fi
	if command -v powershell.exe > /dev/null 2>&1; then
		command -v powershell.exe
		return 0
	fi
	local sys_drive="${WIN_SYS_DRIVE:-c}"
	local candidate="${WSL_MNT_ROOT}/${sys_drive}/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
	if [ -x "$candidate" ]; then
		echo "$candidate"
		return 0
	fi
	return 1
}

if [ "$DO_LAUNCH" = 1 ]; then
	if [ "$DRY_RUN" = 1 ]; then
		echo "[dry-run] would launch Windows Godot editor: $GODOT_GUI ($DEST)"
	else
		[ -x "$GODOT_GUI" ] || [ -f "$GODOT_GUI" ] || die "Windows Godot executable not found: $GODOT_GUI (set GODOT_WIN_EXE)"
		PS_BIN="$(resolve_powershell)" || die "powershell.exe not found on PATH or standard Windows location (set POWERSHELL_EXE)"
		WIN_DEST="$(to_win_path "$DEST")"
		WIN_GODOT="$(to_win_path "$GODOT_GUI")"
		# Escape single quotes for PowerShell single-quoted literals.
		PS_GODOT="${WIN_GODOT//\'/\'\'}"
		PS_DEST="${WIN_DEST//\'/\'\'}"
		echo "== launching Windows Godot editor on $WIN_DEST"
		"$PS_BIN" -NoProfile -NonInteractive -Command \
			"Start-Process -FilePath '${PS_GODOT}' -ArgumentList @('--editor','--path','${PS_DEST}') -WorkingDirectory '${PS_DEST}'" \
			< /dev/null
		echo "ok    editor launch requested"
	fi
fi
