---
title: "HugoのサイトをCloudflare PagesからCloudflare Workersへ移管した"
date: 2026-12-31T17:40:00+09:00
draft: false
categories: ["cloud"]
tags: ["hugo", "cloudflare"]
toc: true
fmContentType: bundle-post
---

このサイト（keruru.net）はHugoで生成した静的サイトで、GitHubのリポジトリにpushするとCloudflare Pagesがビルドして公開する形で運用してきました。今回、Cloudflare PagesからCloudflare Workers（static assets）へ移管したので、手順とハマりどころをまとめておきます。

## なぜ移管するのか

Cloudflareは「Pagesは引き続きサポートするが、今後の投資・機能追加はWorkersに集中する」と明言していて、新規プロジェクトはWorkersが推奨になっています。Pagesの終了時期が発表されているわけではないので、急いで移管する必要はありません。ただ、静的アセットのリクエストはWorkersでもPagesでも無料で、コスト構造もほぼ同じです。移管作業自体も小さかったので、頃合いを見て移しておくことにしました。

公式の移行ガイドもあります。

- [Migrate from Pages to Workers](https://developers.cloudflare.com/workers/static-assets/migration-guides/migrate-from-pages/)

今回のサイトの前提は次のとおりです。

- Hugoの静的サイトで、Pages Functionsは使っていない
- `_headers` / `_redirects` も使っていない
- ドメインのDNSはCloudflareで管理している（Workersのカスタムドメインは、DNSがCloudflare管理でないと使えません）
- テーマはgit submoduleで取得している
- テーマがSCSSを使うため、Hugo extended版が必要（ここが今回のハマりどころでした）

## 手順1: wrangler.jsoncを追加する

リポジトリのルートに `wrangler.jsonc` を追加します。

```jsonc
{
  "name": "hugo-data",
  "compatibility_date": "2026-12-31",
  "assets": {
    // Hugoのビルド出力先
    "directory": "./public",
    // layouts/404.html があるので、存在しないパスでは404ページを返す
    "not_found_handling": "404-page"
  },
  "previews": {}
}
```

ポイントは2つです。

- Pagesは `404.html` の有無から挙動を自動判定してくれましたが、Workersでは `not_found_handling` で明示する必要があります。404ページがあるサイトは `"404-page"` です
- `"previews": {}` はプレビュービルド（`wrangler preview`）に必要なブロックです。これがないと、ビルドは成功してもプレビューのデプロイが `Your Wrangler configuration is missing a previews block` で失敗します。中身は空で大丈夫です
- `pages_build_output_dir` を書いていないため、既存のPagesデプロイはこのファイルを本番設定として使わず、ダッシュボード側の既存設定のまま動きます。つまり、このファイルを先にマージしても現在のサイト配信には影響しません。並行構築が安全にできるわけです

## 手順2: Workers Buildsにリポジトリを接続する

CloudflareダッシュボードでWorkersを作成し、GitHubのリポジトリを接続します。Worker名は `wrangler.jsonc` の `name` と合わせます。ビルド設定はPagesのときの設定を引き継ぎました。

- ビルドコマンド: `hugo -F`（あとで変更します）
- デプロイコマンド: `npx wrangler deploy`
- ルートディレクトリ: `/`
- ビルド変数: `BASEURL`、`HUGO_ENV`、`HUGO_VERSION`（Pages側から引き継ぎ）

テーマのgit submoduleは、Workers Buildsのクローン時に取得されていました。ここは心配していたのですが大丈夫でした。

## ハマりどころ: Hugo extended版が入らない

最初のビルドは次のエラーで失敗しました。

```text
Detected the following tools from environment: hugo@0.104.0
Installing hugo 0.104.0
Executing user build command: hugo -F
...
ERROR ... Hugo NexT 主题使用了 SCSS 框架，请到官方地址下载 Hugo Extended 版本
Error: Error building site: TOCSS: failed to transform "main.scss" (text/x-scss).
Check your Hugo installation; you need the extended version to build SCSS/SASS.
```

原因は、Workers Buildsで `HUGO_VERSION` に素のバージョン番号（`0.104.0`）を指定すると、Hugoの**標準版**が入ってしまうことです。Pages側では同じ指定で通っていたので、ここはPagesとWorkers Buildsの地味な違いです。ちなみにWorkers BuildsのデフォルトHugoはextended版なのですが、バージョンを明示すると標準版になってしまいます。`HUGO_VERSION=extended_0.104.0` と書く方法も、試した人の報告では効かなかったそうです。

対処として、extended版を自分でダウンロードして使うビルドスクリプト `build.sh` をリポジトリに追加しました。

```bash
#!/usr/bin/env bash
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
```

バージョンはPages側と同じ0.104.0に揃えています。新しいHugoに上げるとテーマや設定の互換性で別の問題が出る可能性があるので、移管のついでにバージョンは上げないのが安全だと思います。

あとはWorkers Buildsのビルドコマンドを `hugo -F` から `bash build.sh` に変更して再実行すると、ビルドが通りました。`workers.dev` のURLで表示も確認できました。

なお、プレビュービルド（本番ブランチ以外のブランチのビルド）のビルドコマンドは本番用とは別に設定を持っています。本番用だけ変更すると、プルリクエストのプレビュービルドが古いコマンドのまま失敗します。プレビュー側のビルドコマンドも `bash build.sh` に変更しておきましょう。

ついでに、プレビュー用のbaseURLについても触れておきます。ビルド変数に `BASEURL` と書いてもHugoには効きません。環境変数で上書きするなら `HUGO_BASEURL` という名前が必要です。今回は `config.yaml` の `baseURL`（本番URL）のままにしました。プレビューの絶対リンクやcanonicalが本番を指す形になりますが、表示確認には支障がなく、検索エンジンにプレビューを拾われてもcanonicalが本番を指すので安全側です。プレビュー専用ドメインを用意する必要もありませんでした。

## 手順3: カスタムドメインを付け替える

`workers.dev` で表示確認できたら、カスタムドメインをPagesからWorkerへ付け替えます。

1. PagesプロジェクトのCustom domainsからドメインを削除する
2. DNSレコードにpages.dev宛てのCNAMEが残っていたら削除する
3. WorkerのSettings → Domains & Routes → Add → Custom Domainでドメインを追加する。DNSレコードと証明書はCloudflareが自動で作ってくれます

今回はapex（keruru.net）とwww（www.keruru.net）の両方を付け替えました。www側はpages.dev宛てのCNAMEが残っていたので、それを削除してから追加しています。

付け替え直後はwwwだけ表示できず焦りましたが、外部から確認すると表示できていて、結局は手元のキャッシュでした。付け替え直後に表示できないときは、少し待つかプライベートウィンドウで確認するのがおすすめです。

## 後片付け

Pagesプロジェクトはすぐには消さず、しばらくロールバック用に残しておきます。その際、Pages側の自動デプロイを止めておくと、pushのたびに二重にビルドが走らなくなります。安定したらPagesプロジェクトを削除する予定です。

## まとめ

- 静的サイトならPagesからWorkersへの移管は小さい作業で済む。`wrangler.jsonc` を追加してWorkers Buildsを接続し、カスタムドメインを付け替えるだけ
- `pages_build_output_dir` を書かなければ、既存のPagesデプロイに影響を与えずに並行構築できる
- 一番のハマりどころはHugo extended版。`HUGO_VERSION` を指定すると標準版が入るので、SCSSを使うテーマでは `build.sh` でextended版を取ってくる形が確実
- ドメイン付け替え直後の表示不良はキャッシュのことがある。外部からの確認も併用すると切り分けが早い
