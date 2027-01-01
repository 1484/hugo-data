#!/usr/bin/env bash
# Cloudflare Workers Builds向けのビルドスクリプト。
#
# ローカルの docker-compose.yml（ghcr.io/gohugoio/hugo:v0.174.0）と
# バージョンを揃えて、Hugo 本体と SCSS 変換用の Dart Sass を取得して実行する。
set -euo pipefail

HUGO_VERSION="${HUGO_VERSION:-0.174.0}"
HUGO_VERSION="${HUGO_VERSION#extended_}"
HUGO_VERSION="${HUGO_VERSION#v}"
DART_SASS_VERSION="${DART_SASS_VERSION:-1.79.3}"

case "$(uname -s)" in
  Linux)
    HUGO_OS="linux-amd64"
    DART_SASS_OS="linux-x64"
    ;;
  Darwin)
    HUGO_OS="darwin-universal"
    case "$(uname -m)" in
      arm64) DART_SASS_OS="macos-arm64" ;;
      *)     DART_SASS_OS="macos-x64" ;;
    esac
    ;;
  *) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac

TMPDIR_HUGO="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_HUGO"' EXIT

curl -fsSL "https://github.com/gohugoio/hugo/releases/download/v${HUGO_VERSION}/hugo_${HUGO_VERSION}_${HUGO_OS}.tar.gz" \
  | tar -xz -C "$TMPDIR_HUGO" hugo

curl -fsSL "https://github.com/sass/dart-sass/releases/download/${DART_SASS_VERSION}/dart-sass-${DART_SASS_VERSION}-${DART_SASS_OS}.tar.gz" \
  | tar -xz -C "$TMPDIR_HUGO"

export PATH="$TMPDIR_HUGO/dart-sass:$PATH"

sass --version
"$TMPDIR_HUGO/hugo" version
"$TMPDIR_HUGO/hugo" -F "$@"
