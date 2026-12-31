#!/usr/bin/env bash
# Cloudflare Workers Builds向けのビルドスクリプト。
#
# Workers Buildsで HUGO_VERSION に素のバージョン番号を指定すると
# Hugoの標準版が入ってしまい、テーマのSCSS変換（extended版が必要）に
# 失敗するため、extended版を自分でダウンロードして使う。
set -euo pipefail

HUGO_VERSION="${HUGO_VERSION:-0.104.0}"
HUGO_VERSION="${HUGO_VERSION#extended_}"
HUGO_VERSION="${HUGO_VERSION#v}"

case "$(uname -s)" in
  Linux)  HUGO_OS="linux-amd64" ;;
  Darwin) HUGO_OS="darwin-universal" ;;
  *) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac

TMPDIR_HUGO="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_HUGO"' EXIT

curl -fsSL "https://github.com/gohugoio/hugo/releases/download/v${HUGO_VERSION}/hugo_extended_${HUGO_VERSION}_${HUGO_OS}.tar.gz" \
  | tar -xz -C "$TMPDIR_HUGO" hugo

"$TMPDIR_HUGO/hugo" version
"$TMPDIR_HUGO/hugo" -F "$@"
