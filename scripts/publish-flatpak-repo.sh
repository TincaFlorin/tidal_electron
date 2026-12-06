#!/usr/bin/env bash
set -euo pipefail

# Build, GPG-sign, and prepare a static Flatpak OSTree repository (for GitHub Pages)
# and a standalone .flatpak bundle (for GitHub Releases).
# Required env vars:
#   GPG_PRIVATE_KEY  ASCII-armored GPG private key for signing commits and repo metadata.
# Optional env vars:
#   GPG_PASSPHRASE   Passphrase for GPG_PRIVATE_KEY (leave unset/empty for passphrase-less key).
#   REPO_URL         Public base URL of the Flatpak repo (default: https://tincaflorin.github.io/tidal_electron/)
#   HOMEPAGE_URL     Project homepage URL (default: https://github.com/TincaFlorin/tidal_electron)
#   BUNDLE_VERSION   Version suffix for exported bundle filename (default: latest)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_ID="io.github.TincaFlorin.TidalElectron"
APP_TITLE="TIDAL Max"
MANIFEST="$ROOT_DIR/flatpak/${APP_ID}.yml"
BUILD_DIR="$ROOT_DIR/flatpak-build"
REPO_DIR="$ROOT_DIR/flatpak-repo"
STATE_DIR="$ROOT_DIR/.flatpak-builder"
DIST_DIR="$ROOT_DIR/dist"
RUNTIME_BRANCH="26.08"
APP_BRANCH="stable"

REPO_URL="${REPO_URL:-https://tincaflorin.github.io/tidal_electron/}"
# Ensure trailing slash on REPO_URL.
REPO_URL="${REPO_URL%/}/"
HOMEPAGE_URL="${HOMEPAGE_URL:-https://github.com/TincaFlorin/tidal_electron}"
BUNDLE_VERSION="${BUNDLE_VERSION:-latest}"

BUNDLE_VERSION_RE='^[A-Za-z0-9._+-]+$'
HTTPS_URL_RE='^https://[^[:space:]"'"'"'<>]+$'
if [[ ! "$BUNDLE_VERSION" =~ $BUNDLE_VERSION_RE || "$BUNDLE_VERSION" == "." || "$BUNDLE_VERSION" == ".." ]]; then
  echo "Error: Invalid BUNDLE_VERSION: $BUNDLE_VERSION" >&2
  exit 1
fi
if [[ ! "$REPO_URL" =~ $HTTPS_URL_RE ]]; then
  echo "Error: Invalid REPO_URL (must be an https:// URL without quotes/angle brackets): $REPO_URL" >&2
  exit 1
fi
if [[ ! "$HOMEPAGE_URL" =~ $HTTPS_URL_RE ]]; then
  echo "Error: Invalid HOMEPAGE_URL (must be an https:// URL without quotes/angle brackets): $HOMEPAGE_URL" >&2
  exit 1
fi

if [[ -z "${GPG_PRIVATE_KEY:-}" ]]; then
  echo "Error: GPG_PRIVATE_KEY environment variable is required to sign the Flatpak repository." >&2
  echo "Add your ASCII-armored GPG private key as the GPG_PRIVATE_KEY GitHub Actions secret." >&2
  exit 1
fi

for cmd in flatpak flatpak-builder gpg base64 sha256sum; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: Required command '$cmd' not found." >&2
    exit 1
  fi
done

# Use an isolated temporary GPG home so nothing leaks to host keyrings.
GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
chmod 700 "$GNUPGHOME"
cleanup() {
  gpgconf --kill gpg-agent >/dev/null 2>&1 || true
  rm -rf "$GNUPGHOME"
}
trap cleanup EXIT

cat > "$GNUPGHOME/gpg-agent.conf" <<'EOF'
allow-loopback-pinentry
allow-preset-passphrase
default-cache-ttl 3600
max-cache-ttl 7200
EOF

gpgconf --launch gpg-agent

# Import private signing key without echoing secrets.
if [[ -n "${GPG_PASSPHRASE:-}" ]]; then
  printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --pinentry-mode loopback --passphrase-fd 3 --import 3<<<"$GPG_PASSPHRASE"
else
  printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --import
fi

GPG_KEY_ID="$(gpg --list-secret-keys --with-colons | awk -F: '$1 == "sec" { print $5; exit }')"
if [[ -z "$GPG_KEY_ID" ]]; then
  echo "Error: No secret GPG key found after importing GPG_PRIVATE_KEY." >&2
  exit 1
fi
echo "Imported GPG signing key: $GPG_KEY_ID"

# Preset passphrase for all secret keygrips so ostree/gpgme can sign non-interactively.
if [[ -n "${GPG_PASSPHRASE:-}" ]]; then
  PRESET_BIN=""
  for candidate in /usr/lib/gnupg/gpg-preset-passphrase /usr/libexec/gpg-preset-passphrase; do
    if [[ -x "$candidate" ]]; then
      PRESET_BIN="$candidate"
      break
    fi
  done
  if [[ -z "$PRESET_BIN" ]]; then
    echo "Error: gpg-preset-passphrase binary not found; required when GPG_PASSPHRASE is set." >&2
    exit 1
  fi
  while IFS= read -r keygrip; do
    [[ -n "$keygrip" ]] && printf '%s' "$GPG_PASSPHRASE" | "$PRESET_BIN" --preset "$keygrip"
  done < <(gpg --list-secret-keys --with-colons --with-keygrip | awk -F: '$1 == "grp" { print $10 }')
fi

echo "Ensuring Flathub user remote and runtime ${RUNTIME_BRANCH} dependencies..."
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user --noninteractive -y flathub \
  "org.freedesktop.Platform//${RUNTIME_BRANCH}" \
  "org.freedesktop.Sdk//${RUNTIME_BRANCH}" \
  "org.electronjs.Electron2.BaseApp//${RUNTIME_BRANCH}"

rm -rf "$REPO_DIR" "$DIST_DIR"
mkdir -p "$DIST_DIR"

echo "Building and GPG-signing Flatpak OSTree repository..."
flatpak-builder \
  --user \
  --arch=x86_64 \
  --force-clean \
  --default-branch="$APP_BRANCH" \
  --state-dir="$STATE_DIR" \
  --repo="$REPO_DIR" \
  --gpg-sign="$GPG_KEY_ID" \
  --gpg-homedir="$GNUPGHOME" \
  "$BUILD_DIR" \
  "$MANIFEST"

echo "Generating static deltas and signing repository summary..."
flatpak build-update-repo \
  --title="${APP_TITLE} Flatpak Repository" \
  --generate-static-deltas \
  --prune \
  --gpg-sign="$GPG_KEY_ID" \
  --gpg-homedir="$GNUPGHOME" \
  "$REPO_DIR"

GPG_PUBLIC_KEY_B64="$(gpg --export "$GPG_KEY_ID" | base64 | tr -d '\n')"

# Write .flatpakrepo descriptor for `flatpak remote-add`.
cat > "$REPO_DIR/tidal-electron.flatpakrepo" <<EOF
[Flatpak Repo]
Title=${APP_TITLE}
Url=${REPO_URL}
Homepage=${HOMEPAGE_URL}
Comment=Security-hardened Electron wrapper for TIDAL Max quality on Linux
GPGKey=${GPG_PUBLIC_KEY_B64}
EOF

# Write .flatpakref descriptor for single-command installation.
cat > "$REPO_DIR/${APP_ID}.flatpakref" <<EOF
[Flatpak Ref]
Title=${APP_TITLE}
Name=${APP_ID}
Branch=${APP_BRANCH}
Url=${REPO_URL}
SuggestRemoteName=tidal-electron
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
IsRuntime=false
GPGKey=${GPG_PUBLIC_KEY_B64}
EOF

# Export GPG public key (armored) for manual verification if desired.
gpg --armor --export "$GPG_KEY_ID" > "$REPO_DIR/gpg-key.asc"

# Prevent GitHub Pages Jekyll processing of OSTree files/directories.
touch "$REPO_DIR/.nojekyll"

# Landing page for visitors opening the GitHub Pages URL in a browser.
cat > "$REPO_DIR/index.html" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${APP_TITLE} — Flatpak Repository</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 760px; margin: 3rem auto; padding: 0 1.25rem; background: #0e1116; color: #e6edf3; line-height: 1.6; }
    h1 { color: #00e6ff; }
    pre { background: #161b22; border: 1px solid #30363d; border-radius: 8px; padding: 1rem; overflow-x: auto; }
    a { color: #58a6ff; }
  </style>
</head>
<body>
  <h1>${APP_TITLE} Flatpak Repository</h1>
  <p>GPG-signed Flatpak repository for <a href="${HOMEPAGE_URL}">${APP_TITLE}</a> (<code>${APP_ID}</code>).</p>
  <h2>Install via Flatpak Repository</h2>
  <pre><code>flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-add --user --if-not-exists tidal-electron ${REPO_URL}tidal-electron.flatpakrepo
flatpak install --user tidal-electron ${APP_ID}
flatpak run ${APP_ID}</code></pre>
  <h2>Single-Command Install (.flatpakref)</h2>
  <pre><code>flatpak install --user ${REPO_URL}${APP_ID}.flatpakref</code></pre>
  <p>Public signing key: <a href="gpg-key.asc">gpg-key.asc</a></p>
</body>
</html>
EOF

# Export standalone .flatpak bundle + SHA-256 checksum for GitHub Releases.
BUNDLE_NAME="tidal-electron-${BUNDLE_VERSION}-x86_64.flatpak"
echo "Exporting standalone Flatpak bundle: $DIST_DIR/$BUNDLE_NAME"
flatpak build-bundle \
  --arch=x86_64 \
  --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
  "$REPO_DIR" \
  "$DIST_DIR/$BUNDLE_NAME" \
  "$APP_ID" \
  "$APP_BRANCH"

(cd "$DIST_DIR" && sha256sum "$BUNDLE_NAME" > SHA256SUMS.txt)
echo "Flatpak repository and bundle build complete."
