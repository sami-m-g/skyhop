#!/usr/bin/env bash
# Skyhop bootstrap: sets up everything that is NOT committed to git.
#
#   tools/bootstrap.sh                  # everything (godot check, gut, assets, gdtoolkit, templates)
#   tools/bootstrap.sh --only gut       # one or more steps, comma separated
#   tools/bootstrap.sh --skip templates # everything except some steps
#   tools/bootstrap.sh --force          # re-download even if already present
#
# Steps: godot, gut, assets, gdtoolkit, templates, import
# Idempotent: every step checks for its result first and skips work that is already done.
#
# Environment overrides:
#   GODOT                 Godot binary (default: `godot` on PATH, then /Applications/Godot.app)
#   GUT_VERSION           GUT tag to install, e.g. v9.5.0 (default: newest 9.x+ release)
#   GITHUB_TOKEN          optional, raises the GitHub API rate limit (used in CI)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GODOT_VERSION="$(tr -d '[:space:]' < "$ROOT/.godot-version")"
GODOT_MINOR="${GODOT_VERSION%.*}" # 4.7.2 -> 4.7
ALL_STEPS="godot,gut,assets,gdtoolkit,templates,import"
STEPS="$ALL_STEPS"
SKIP=""
FORCE=0

usage() { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
	case "$1" in
	--only) STEPS="${2:?--only needs a value}"; shift 2 ;;
	--skip) SKIP="${2:?--skip needs a value}"; shift 2 ;;
	--force) FORCE=1; shift ;;
	-h | --help) usage; exit 0 ;;
	*) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
	esac
done

# ---------------------------------------------------------------- helpers

if [[ -t 1 ]]; then
	BOLD=$'\033[1m'; GREEN=$'\033[32m'; YELLOW=$'\033[33m'; RED=$'\033[31m'; RESET=$'\033[0m'
else
	BOLD=""; GREEN=""; YELLOW=""; RED=""; RESET=""
fi
step() { printf '\n%s==> %s%s\n' "$BOLD" "$*" "$RESET"; }
ok() { printf '%s  ok%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() { printf '%s  warn%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die() { printf '%s  error%s %s\n' "$RED" "$RESET" "$*" >&2; exit 1; }

wants() {
	[[ ",$STEPS," == *",$1,"* ]] && [[ ",$SKIP," != *",$1,"* ]]
}

need() {
	command -v "$1" > /dev/null 2>&1 || die "'$1' is required but not installed."
}

# One scratch dir for all downloads; every archive is extracted into its own subfolder.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/skyhop-bootstrap.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

download() { # url dest
	curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 -o "$2" "$1"
}

extract() { # zip dest_dir (fresh, empty)
	mkdir -p "$2"
	unzip -q -o "$1" -d "$2"
}

github_api() { # path
	local auth=()
	if [[ -n "${GITHUB_TOKEN:-}" ]]; then
		auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
	fi
	curl -fsSL --retry 3 ${auth[@]+"${auth[@]}"} \
		-H "Accept: application/vnd.github+json" "https://api.github.com/$1"
}

find_godot() {
	if [[ -n "${GODOT:-}" ]]; then
		echo "$GODOT"
	elif command -v godot > /dev/null 2>&1; then
		command -v godot
	elif [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
		echo "/Applications/Godot.app/Contents/MacOS/Godot"
	else
		return 1
	fi
}

# ---------------------------------------------------------------- steps

check_godot() {
	step "Checking for Godot $GODOT_VERSION"
	local bin version
	if ! bin="$(find_godot)"; then
		die "Godot not found. Install it with:  brew install --cask godot
       (or download $GODOT_VERSION from https://godotengine.org/download and set GODOT=...)"
	fi
	version="$("$bin" --version 2> /dev/null | head -n 1)"
	case "$version" in
	"$GODOT_VERSION".*) ok "$bin ($version)" ;;
	"$GODOT_MINOR".*) warn "$bin is $version; the project pins $GODOT_VERSION (same minor, OK)" ;;
	*) die "$bin is '$version' but Skyhop needs Godot $GODOT_MINOR.x. Try: brew upgrade --cask godot" ;;
	esac
}

resolve_gut_tag() {
	if [[ -n "${GUT_VERSION:-}" ]]; then
		echo "$GUT_VERSION"
		return
	fi
	# Newest release whose major version is 9 or later (GUT 9.x targets Godot 4.x;
	# GUT 7.x is the Godot 3 line and can be released later, so "latest" is not enough).
	github_api "repos/bitwes/Gut/releases?per_page=30" \
		| grep -Eo '"tag_name": *"[^"]+"' \
		| sed -E 's/.*"([^"]+)"$/\1/' \
		| grep -E '^v?(9|[1-9][0-9])\.' \
		| head -n 1
}

install_gut() {
	step "Installing GUT (unit test framework) into addons/gut"
	need curl
	need unzip
	local tag marker="$ROOT/addons/gut/.skyhop-gut-version"
	tag="$(resolve_gut_tag)" || true
	[[ -n "$tag" ]] || die "Could not resolve a GUT release (set GUT_VERSION=v9.x.y to skip the API)."
	if [[ $FORCE -eq 0 && -f "$marker" && "$(cat "$marker")" == "$tag" ]]; then
		ok "GUT $tag already installed"
		return
	fi
	local zip="$WORK/gut.zip" dir="$WORK/gut"
	download "https://github.com/bitwes/Gut/archive/refs/tags/$tag.zip" "$zip"
	extract "$zip" "$dir"
	local src
	src="$(find "$dir" -type d -path '*/addons/gut' | head -n 1)"
	[[ -n "$src" && -f "$src/gut_cmdln.gd" ]] || die "GUT archive $tag has no addons/gut/gut_cmdln.gd"
	rm -rf "$ROOT/addons/gut"
	mkdir -p "$ROOT/addons"
	cp -R "$src" "$ROOT/addons/gut"
	printf '%s\n' "$tag" > "$marker"
	ok "GUT $tag"
}

# Art and audio are ORIGINAL and generated by committed code (tools/art/gen_*.py,
# tools/audio/gen_*.py; `make assets`). The generated files are committed, so a fresh
# clone already has them. This step never downloads or copies third-party art or sound
# over them; it only regenerates them when they are missing (or with --force).
assets_present() {
	[[ -f "$ROOT/assets/art/manifest/characters.json" &&
		-f "$ROOT/assets/art/tiles/meadow.png" &&
		-f "$ROOT/assets/audio/sfx/jump.ogg" &&
		-f "$ROOT/assets/audio/music/title.ogg" ]]
}

install_assets() {
	step "Checking generated art and audio (assets/)"
	if [[ $FORCE -eq 0 ]] && assets_present; then
		ok "generated assets present (regenerate with: make assets)"
		return
	fi
	local py="$ROOT/tools/.venv/bin/python"
	if [[ ! -x "$py" ]]; then
		warn "tools/.venv is missing: create it (python3 -m venv tools/.venv &&" \
			"tools/.venv/bin/pip install pillow numpy scipy), then run: make assets"
		return
	fi
	local gen
	for gen in "$ROOT"/tools/art/gen_*.py "$ROOT"/tools/audio/gen_*.py; do
		"$py" "$gen" > /dev/null || die "asset generator failed: $gen"
	done
	ok "art and audio regenerated (tools/art, tools/audio)"
}

install_gdtoolkit() {
	step "Installing gdtoolkit 4.x (gdformat, gdlint)"
	if command -v gdlint > /dev/null 2>&1 && gdlint --version 2> /dev/null | grep -q ' 4\.'; then
		ok "$(gdlint --version 2> /dev/null | head -n 1)"
		return
	fi
	if ! command -v pipx > /dev/null 2>&1; then
		die "pipx is required for gdtoolkit. Install it with:  brew install pipx && pipx ensurepath"
	fi
	pipx install --force 'gdtoolkit==4.*'
	ok "gdtoolkit installed (make sure ~/.local/bin is on PATH: pipx ensurepath)"
}

templates_dir() {
	if [[ "$(uname -s)" == "Darwin" ]]; then
		echo "$HOME/Library/Application Support/Godot/export_templates/$GODOT_VERSION.stable"
	else
		echo "${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$GODOT_VERSION.stable"
	fi
}

install_templates() {
	step "Installing Godot $GODOT_VERSION export templates"
	local dest
	dest="$(templates_dir)"
	if [[ $FORCE -eq 0 && -f "$dest/version.txt" ]]; then
		ok "already installed at $dest"
		return
	fi
	need curl
	need unzip
	local url="https://github.com/godotengine/godot/releases/download/$GODOT_VERSION-stable/Godot_v$GODOT_VERSION-stable_export_templates.tpz"
	echo "  downloading $(basename "$url") (about 1 GB, one time only)..."
	download "$url" "$WORK/templates.tpz"
	extract "$WORK/templates.tpz" "$WORK/templates"
	[[ -f "$WORK/templates/templates/version.txt" ]] || die "Unexpected export template archive layout"
	mkdir -p "$dest"
	cp -R "$WORK/templates/templates/." "$dest/"
	ok "$dest"
}

import_project() {
	step "Importing the project (builds .godot/ and the class cache)"
	local bin
	bin="$(find_godot)" || die "Godot not found (see the godot step)."
	"$bin" --headless --path "$ROOT" --import > /dev/null 2>&1 || true
	ok "imported"
}

# ---------------------------------------------------------------- main

if wants godot; then check_godot; fi
if wants gut; then install_gut; fi
if wants assets; then install_assets; fi
if wants gdtoolkit; then install_gdtoolkit; fi
if wants templates; then install_templates; fi
if wants import; then import_project; fi

step "Done"
echo "  make run    # play"
echo "  make test   # unit tests"
echo "  make help   # everything else"
