#!/usr/bin/env bash
#
# claude-twin — run a second, fully isolated Claude Desktop on macOS.
#
# Creates a copy of /Applications/Claude.app with its own name, icon colour and
# data folder, so two Claude accounts can stay signed in side by side.
#
# https://github.com/elenaescribano-pixel/claude-twin  ·  MIT License
#
set -euo pipefail

VERSION="1.0.0"
SRC_APP="${CLAUDE_TWIN_SOURCE:-/Applications/Claude.app}"
APPS_DIR="${CLAUDE_TWIN_APPS_DIR:-/Applications}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Entitlements that only Anthropic's Apple team can hold. An ad-hoc signed app
# that claims them is killed at launch, so they are removed. Everything else
# (virtualization, JIT, camera, microphone...) is kept.
RESTRICTED_ENTITLEMENTS="com.apple.application-identifier com.apple.developer.team-identifier com.apple.developer.associated-domains keychain-access-groups"

NAME="Claude Work"
COLOR="teal"
ICON_FILE=""
NO_ICON=0
PURGE=0
OPEN_AFTER=1
TMP=""

# ── output helpers ───────────────────────────────────────────────────────────
if [ -t 1 ]; then
  B=$'\033[1m'; DIM=$'\033[2m'; R=$'\033[31m'; G=$'\033[32m'; Y=$'\033[33m'; C=$'\033[36m'; X=$'\033[0m'
else
  B=""; DIM=""; R=""; G=""; Y=""; C=""; X=""
fi
STEP=0; STEPS=0
step() { STEP=$((STEP + 1)); printf '%s[%d/%d]%s %s\n' "$C" "$STEP" "$STEPS" "$X" "$*"; }
info() { printf '      %s%s%s\n' "$DIM" "$*" "$X"; }
ok()   { printf '%s✔%s %s\n' "$G" "$X" "$*"; }
warn() { printf '%s!%s %s\n' "$Y" "$X" "$*" >&2; }
die()  { printf '%s✖%s %s\n' "$R" "$X" "$*" >&2; exit 1; }
cleanup() { if [ -n "$TMP" ]; then rm -rf "$TMP"; fi; }
trap cleanup EXIT

usage() {
  cat <<EOF
${B}claude-twin${X} ${VERSION} — a second, isolated Claude Desktop on macOS

${B}Usage${X}
  claude-twin.sh create    [--name "Claude Work"] [--color teal] [--icon file.icns]
  claude-twin.sh update    [--name "Claude Work"] [--color teal] [--icon file.icns]
  claude-twin.sh status
  claude-twin.sh uninstall [--name "Claude Work"] [--purge]

${B}Commands${X}
  create     Build the twin app next to Claude.app
  update     Rebuild it from the current Claude.app (run after Claude updates).
             Your sign-in and history are kept.
  status     List installed twins and whether they are out of date
  uninstall  Move the twin to the Trash (--purge also trashes its data)

${B}Options${X}
  --name NAME     App name (default: "Claude Work")
  --color COLOR   Icon tint: teal, blue, purple, green, pink, or a hue
                  rotation in radians, e.g. 2.4 (default: teal)
  --icon FILE     Use your own .icns file instead of a tinted icon
  --no-icon       Keep the original orange icon
  --no-open       Do not open the app when finished
  --purge         With uninstall: also move the twin's data folder to the Trash
  -h, --help      Show this help
  -v, --version   Show the version
EOF
}

# ── naming ───────────────────────────────────────────────────────────────────
slug()      { printf '%s' "$1" | tr ' ' '-'; }
app_path()  { printf '%s/%s.app' "$APPS_DIR" "$1"; }
data_dir()  { printf '%s/Library/Application Support/%s' "$HOME" "$(slug "$1")"; }
bundle_id() { printf 'local.claude-twin.%s' "$(slug "$1" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-')"; }

validate_name() {
  case "$1" in
    "" ) die "The name cannot be empty." ;;
    *[!A-Za-z0-9\ _-]* ) die "Use only letters, numbers, spaces, - and _ in the name." ;;
  esac
  [ "$1" != "Claude" ] || die "The twin needs a name other than \"Claude\"."
}

hue_for() {
  case "$1" in
    teal) echo 3.1 ;; blue) echo 3.7 ;; purple) echo 4.4 ;; green) echo 2.1 ;; pink) echo 5.5 ;;
    *) if printf '%s' "$1" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then echo "$1"
       else die "Unknown colour \"$1\". Use teal, blue, purple, green, pink or a number."; fi ;;
  esac
}

plist_get() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true; }
plist_set() {
  /usr/libexec/PlistBuddy -c "Set :$2 $3" "$1" 2>/dev/null ||
    /usr/libexec/PlistBuddy -c "Add :$2 string $3" "$1"
}
version_of() { plist_get "$1/Contents/Info.plist" CFBundleShortVersionString; }

quit_twin() {
  osascript -e "quit app \"$1\"" >/dev/null 2>&1 || true
  pkill -f "$(app_path "$1")/Contents/MacOS/Claude.real" 2>/dev/null || true
  local i=0
  while pgrep -f "$(app_path "$1")/Contents/MacOS/Claude.real" >/dev/null 2>&1 && [ $i -lt 20 ]; do
    sleep 0.5; i=$((i + 1))
  done
}

to_trash() {
  local target="$1" base stamp
  base="$(basename "$target")"; stamp="$(date +%Y%m%d-%H%M%S)"
  case "$base" in
    *.app) mv "$target" "$HOME/.Trash/${base%.app} $stamp.app" ;;
    *)     mv "$target" "$HOME/.Trash/$base $stamp" ;;
  esac
}

tildify() {
  case "$1" in
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *)         printf '%s' "$1" ;;
  esac
}

# ── icon ─────────────────────────────────────────────────────────────────────
make_tinted_icon() { # $1 = hue (radians), $2 = output .icns
  command -v swiftc >/dev/null 2>&1 || { warn "swiftc not found (install Xcode Command Line Tools); keeping the original icon."; return 1; }
  cat > "$TMP/tint.swift" <<'SWIFT'
import AppKit
import CoreImage
let args = CommandLine.arguments
let icon = NSWorkspace.shared.icon(forFile: args[1])
let side = 1024
icon.size = NSSize(width: side, height: side)
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
NSGraphicsContext.restoreGraphicsState()
guard let input = CIImage(bitmapImageRep: rep), let filter = CIFilter(name: "CIHueAdjust") else { exit(1) }
filter.setValue(input, forKey: kCIInputImageKey)
filter.setValue(Float(args[2]) ?? 3.1, forKey: kCIInputAngleKey)
guard let output = filter.outputImage,
      let png = NSBitmapImageRep(ciImage: output).representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: args[3]))
SWIFT
  swiftc -O "$TMP/tint.swift" -o "$TMP/tint" >/dev/null 2>&1 || { warn "Could not compile the icon tool; keeping the original icon."; return 1; }
  "$TMP/tint" "$SRC_APP" "$1" "$TMP/icon.png" || return 1
  local set="$TMP/icon.iconset" s
  mkdir -p "$set"
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$TMP/icon.png" --out "$set/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$TMP/icon.png" --out "$set/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$set" -o "$2"
}

# ── signing ──────────────────────────────────────────────────────────────────
# Sign every Mach-O file deepest-first, keeping each one's own entitlements
# minus the restricted ones; then every nested bundle deepest-first; then the
# outer app last, so each seal covers already-signed contents.
sign_inside_out() {
  local app="$1" n=0 f e depth k

  : > "$TMP/files.tsv"
  while IFS= read -r -d '' f; do
    file -b "$f" | grep -q 'Mach-O' || continue
    n=$((n + 1)); e="$TMP/ent-$n.plist"
    if codesign -d --entitlements - --xml "$f" > "$e" 2>/dev/null && [ -s "$e" ]; then
      for k in $RESTRICTED_ENTITLEMENTS; do
        /usr/libexec/PlistBuddy -c "Delete :$k" "$e" >/dev/null 2>&1 || true
      done
    else
      e="-"
    fi
    depth="$(printf '%s' "$f" | tr -cd '/' | wc -c | tr -d ' ')"
    printf '%s\t%s\t%s\n' "$depth" "$e" "$f" >> "$TMP/files.tsv"
  done < <(find "$app/Contents" -type f \( -perm +111 -o -name '*.dylib' -o -name '*.node' -o -name '*.so' \) -print0)

  info "$n binaries"
  while IFS=$'\t' read -r _ e f; do
    if [ "$e" = "-" ]; then
      codesign --force --sign - "$f" 2>/dev/null || die "Could not sign $f"
    else
      codesign --force --sign - --entitlements "$e" "$f" 2>/dev/null || die "Could not sign $f"
    fi
  done < <(sort -t $'\t' -k1,1nr "$TMP/files.tsv")

  while IFS=$'\t' read -r _ f; do
    codesign --force --sign - "$f" 2>/dev/null || die "Could not sign $f"
  done < <(find "$app/Contents" -type d \( -name '*.framework' -o -name '*.app' -o -name '*.appex' -o -name '*.xpc' \) |
             awk -F/ '{ printf "%d\t%s\n", NF, $0 }' | sort -t $'\t' -k1,1nr)

  codesign --force --sign - "$app" 2>/dev/null || die "Could not sign $app"
  codesign --verify --deep --strict "$app" 2>/dev/null || die "Signature check failed for $app"
}

# ── build ────────────────────────────────────────────────────────────────────
build() { # $1 = create | update
  local mode="$1" app data bid kept_icon="" hue
  validate_name "$NAME"
  [ -d "$SRC_APP" ] || die "Claude Desktop not found at $SRC_APP. Install it from https://claude.ai/download first."
  [ -w "$APPS_DIR" ] || die "No write access to $APPS_DIR."
  app="$(app_path "$NAME")"; data="$(data_dir "$NAME")"; bid="$(bundle_id "$NAME")"

  if [ "$mode" = create ] && [ -e "$app" ]; then
    die "\"$NAME\" already exists. Run: $0 update --name \"$NAME\""
  fi
  if [ "$mode" = update ] && [ ! -e "$app" ]; then
    die "\"$NAME\" is not installed. Run: $0 create --name \"$NAME\""
  fi

  TMP="$(mktemp -d)"
  STEPS=6

  printf '\n%s%s%s  %s→%s  %s%s%s  %s(Claude %s)%s\n\n' "$B" "$(basename "$SRC_APP" .app)" "$X" "$DIM" "$X" "$B" "$NAME" "$X" "$DIM" "$(version_of "$SRC_APP")" "$X"

  step "Preparing"
  if [ -e "$app" ]; then
    quit_twin "$NAME"
    if [ -z "$ICON_FILE" ] && [ "$NO_ICON" = 0 ] && [ -f "$app/Contents/Resources/ClaudeTwin.icns" ] && [ "$COLOR_SET" = 0 ]; then
      cp "$app/Contents/Resources/ClaudeTwin.icns" "$TMP/kept.icns"; kept_icon="$TMP/kept.icns"
      info "keeping your current icon"
    fi
    to_trash "$app"
    info "old copy moved to the Trash"
  fi

  step "Copying Claude.app"
  cp -R "$SRC_APP" "$app"
  xattr -cr "$app" 2>/dev/null || true

  step "Pointing it at its own data folder"
  mv "$app/Contents/MacOS/Claude" "$app/Contents/MacOS/Claude.real"
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' '# claude-twin launcher: always start with this twin'"'"'s own data folder.'
    printf '%s\n' 'APP_DIR="$(cd "$(dirname "$0")" && pwd)"'
    printf 'exec "$APP_DIR/Claude.real" --user-data-dir="$HOME/Library/Application Support/%s" "$@"\n' "$(slug "$NAME")"
  } > "$app/Contents/MacOS/Claude"
  chmod +x "$app/Contents/MacOS/Claude"
  info "$(tildify "$data")"

  step "Giving it its own name and icon"
  local plist="$app/Contents/Info.plist"
  # CFBundleName stays "Claude": Electron uses it to find "Claude Helper.app",
  # and changing it makes the app crash with "Unable to find helper app".
  plist_set "$plist" CFBundleDisplayName "'$NAME'"
  plist_set "$plist" CFBundleIdentifier "$bid"
  plist_set "$plist" ClaudeTwinVersion "$VERSION"
  local icns=""
  if [ -n "$ICON_FILE" ]; then
    icns="$ICON_FILE"
  elif [ -n "$kept_icon" ]; then
    icns="$kept_icon"
  elif [ "$NO_ICON" = 0 ]; then
    hue="$(hue_for "$COLOR")"
    if make_tinted_icon "$hue" "$TMP/tinted.icns"; then icns="$TMP/tinted.icns"; info "$COLOR icon"; fi
  fi
  if [ -n "$icns" ]; then
    cp "$icns" "$app/Contents/Resources/ClaudeTwin.icns"
    plist_set "$plist" CFBundleIconFile ClaudeTwin
    /usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$plist" >/dev/null 2>&1 || true
  fi

  step "Re-signing inside-out (this takes a minute)"
  sign_inside_out "$app"

  step "Registering with macOS"
  touch "$app"
  "$LSREGISTER" -f "$app" >/dev/null 2>&1 || true
  killall Dock >/dev/null 2>&1 || true

  printf '\n'
  ok "${B}$NAME${X} is ready  ${DIM}($app)${X}"
  if [ "$mode" = create ]; then
    cat <<EOF

  Next steps
   1. Open ${B}$NAME${X} and sign in with your other account.
      If the browser sends the sign-in back to the wrong app, quit the
      original Claude (⌘Q) and sign in again.
   2. After that, both apps can stay open at the same time.
   3. When Claude updates, run:  ${C}$0 update --name "$NAME"${X}

EOF
  else
    printf '  Your sign-in and history were kept.\n\n'
  fi
  if [ "$OPEN_AFTER" = 1 ]; then open "$app"; fi
}

# ── status / uninstall ───────────────────────────────────────────────────────
status() {
  local src_v found=0 app name v data
  [ -d "$SRC_APP" ] || die "Claude Desktop not found at $SRC_APP."
  src_v="$(version_of "$SRC_APP")"
  printf '%sClaude%s  %s  %s(original)%s\n' "$B" "$X" "$src_v" "$DIM" "$X"
  for app in "$APPS_DIR"/*.app; do
    [ -f "$app/Contents/MacOS/Claude.real" ] || continue
    found=1
    name="$(basename "$app" .app)"; v="$(version_of "$app")"; data="$(data_dir "$name")"
    if [ "$v" = "$src_v" ]; then
      printf '%s%s%s  %s  %sup to date%s\n' "$B" "$name" "$X" "$v" "$G" "$X"
    else
      printf '%s%s%s  %s  %sout of date → %s update --name "%s"%s\n' "$B" "$name" "$X" "$v" "$Y" "$0" "$name" "$X"
    fi
    printf '      %sdata: %s%s\n' "$DIM" "$(tildify "$data")" "$X"
  done
  [ "$found" = 1 ] || printf '%sNo twins installed yet. Run: %s create%s\n' "$DIM" "$0" "$X"
}

uninstall() {
  local app data
  validate_name "$NAME"
  app="$(app_path "$NAME")"; data="$(data_dir "$NAME")"
  [ -f "$app/Contents/MacOS/Claude.real" ] || die "\"$NAME\" is not a claude-twin app (or is not installed)."
  quit_twin "$NAME"
  to_trash "$app"
  ok "Moved $NAME.app to the Trash"
  if [ "$PURGE" = 1 ] && [ -d "$data" ]; then
    to_trash "$data"
    ok "Moved its data ($(tildify "$data")) to the Trash"
  elif [ -d "$data" ]; then
    info "Its data is still in $(tildify "$data") (use --purge to remove it)"
  fi
}

# ── main ─────────────────────────────────────────────────────────────────────
[ "$(uname -s)" = Darwin ] || die "claude-twin only runs on macOS."

CMD="${1:-help}"; [ $# -gt 0 ] && shift
COLOR_SET=0
while [ $# -gt 0 ]; do
  case "$1" in
    --name)    [ $# -ge 2 ] || die "--name needs a value"; NAME="$2"; shift 2 ;;
    --color)   [ $# -ge 2 ] || die "--color needs a value"; COLOR="$2"; COLOR_SET=1; hue_for "$COLOR" >/dev/null; shift 2 ;;
    --icon)    [ $# -ge 2 ] || die "--icon needs a file"; ICON_FILE="$2"; [ -f "$ICON_FILE" ] || die "Icon not found: $ICON_FILE"; shift 2 ;;
    --no-icon) NO_ICON=1; shift ;;
    --no-open) OPEN_AFTER=0; shift ;;
    --purge)   PURGE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
done

case "$CMD" in
  create)        build create ;;
  update)        build update ;;
  status)        status ;;
  uninstall)     uninstall ;;
  -v|--version)  echo "claude-twin $VERSION" ;;
  help|-h|--help) usage ;;
  *) usage; exit 1 ;;
esac
