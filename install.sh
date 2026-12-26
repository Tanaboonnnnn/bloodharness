#!/bin/sh
# Install bloodharness from a GitHub Release (linux x86_64), or build it from source.
set -eu

REPO="Tanaboonnnnn/bloodharness"
ASSET="bloodharness-linux-x86_64"
VERSION=""
FROM_SOURCE=0
INSTALL_DIR="${BLOODHARNESS_INSTALL_DIR:-$HOME/.local/bin}"

usage() {
  cat <<EOF
Usage: install.sh [--from-source] [--version vX.Y.Z]

  --from-source     build bloodharness from source (needs Blood 0.0.22 + clang-19)
  --version vX.Y.Z  install a specific release instead of the latest
  -h, --help        show this help

Installs to \$BLOODHARNESS_INSTALL_DIR or \$HOME/.local/bin.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --from-source) FROM_SOURCE=1; shift ;;
    --version)
      [ $# -ge 2 ] || { echo "error: --version needs a tag like v0.1.0" >&2; exit 1; }
      VERSION="$2"; shift 2 ;;
    --version=*) VERSION="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    echo "error: install.sh installs the Linux/macOS build; on Windows use PowerShell 7:" >&2
    echo "       pwsh -File install.ps1" >&2
    echo "       or run inside WSL2, which uses the Linux binary: sh install.sh" >&2
    exit 1
    ;;
esac

download() {
  url="$1"; out="$2"
  if command -v curl >/dev/null 2>&1; then
    curl --retry 3 -fsSL -o "$out" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$out" "$url"
  else
    echo "error: need curl or wget to download releases" >&2; exit 1
  fi
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

if [ "$FROM_SOURCE" -eq 1 ]; then
  if [ -f package.blood ] && [ -f env.sh ] && [ -d src ]; then
    SRC="$PWD"
  else
    command -v git >/dev/null 2>&1 || { echo "error: --from-source needs git" >&2; exit 1; }
    SRC="$TMP/src"
    if [ -n "$VERSION" ]; then
      git clone --depth 1 --branch "$VERSION" "https://github.com/$REPO.git" "$SRC"
    else
      git clone --depth 1 "https://github.com/$REPO.git" "$SRC"
    fi
  fi
  (
    cd "$SRC"
    . ./env.sh
    blood build bloodharness.main -o ./bloodharness
  )
  cp "$SRC/bloodharness" "$TMP/bloodharness"
else
  os="$(uname -s)"
  arch="$(uname -m)"
  if [ "$os" != "Linux" ] || [ "$arch" != "x86_64" ]; then
    echo "error: prebuilt binary is Linux x86_64 only (detected $os/$arch)." >&2
    echo "       Build from source instead: sh install.sh --from-source" >&2
    exit 1
  fi
  if [ "${VERSION:-v0.3.0}" = "v0.3.0" ]; then
    url="https://raw.githubusercontent.com/$REPO/375d971a99df47c403f53e02d0777644ae35df17/$ASSET"
  else
    url="https://github.com/$REPO/releases/download/$VERSION/$ASSET"
  fi
  echo "Downloading $url"
  download "$url" "$TMP/bloodharness" || {
    echo "error: download failed (check that the release asset exists)" >&2; exit 1
  }
fi

if [ "$FROM_SOURCE" -eq 0 ] && [ "${VERSION:-v0.3.0}" = "v0.3.0" ]; then
  printf "%s  %s\n" "3cc6ee24f07743ca4f30a06051a3854dfa631988c8fa8313cc04097abe0cc6b4" "$TMP/bloodharness" | sha256sum -c -
fi

mkdir -p "$INSTALL_DIR"
cp "$TMP/bloodharness" "$INSTALL_DIR/bloodharness"
chmod +x "$INSTALL_DIR/bloodharness"
"$INSTALL_DIR/bloodharness" --version

case ":${PATH:-}:" in
  *":$INSTALL_DIR:"*) ;;
  *)
    echo "Installed to $INSTALL_DIR, which is not on your PATH. Add it with:"
    echo "  export PATH=\"$INSTALL_DIR:\$PATH\""
    ;;
esac
