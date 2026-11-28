# AGENTS.md

## 本リポジトリについて

単体 Bash スクリプト 5 本: fzf ベースのシェル関数 3 本(`fzf-cd.sh`、`fzf-git-log.sh`、`fzf-git-switch.sh`)と、単体ユーティリティ 2 本(`download.sh`、`dedup_zsh_history.sh`)。ビルドシステム、テスト、CI、設定ファイルは存在しない。

スクリプトは MIT ライセンス(`LICENSE` を参照。README にも MIT のリンクあり)。言語構成はバイリンガル(.sh ファイルのコメントは日本語。README は英語見出し / 日本語箇条書きの混合)。編集時もこの言語構成を維持すること — 翻訳しない。

## Lint とフォーマット

設定ファイルはなし。デフォルト設定を使用する。現在 5 本すべてが両方のチェックをパスしている(確認済み):

- Lint: `shellcheck *.sh`
- フォーマットチェック: `shfmt -d *.sh`(差分なし = パス)。適用は `shfmt -w *.sh`。
- インデントはタブ(shfmt のデフォルト — `-i` を渡さないこと)。
- shellcheck がパスするのは 3 つの fzf スクリプトの 2 行目に `# shellcheck disable=SC2016,SC2155` が含まれているため。この指定は維持すること。

## 使い方モデル(誤解しやすい)

- 3 つの `fzf-*.sh` は実行ではなくシェル設定(`.bashrc`/`.zshrc`)に **source** する。単体実行可能なのは `download.sh` と `dedup_zsh_history.sh` のみ。
- **ファイル名 ≠ 関数名。** source すると以下の関数が定義され、ユーザーはこれで起動する:
  - `fzf-cd.sh` → `cd`(**シェル組み込みの** `cd` を**上書きする**。引数ありの場合は `builtin cd` に委譲し、引数なしの場合は fzf ピッカーを開く)。この二重挙動と、引数なし時のループ継続(ESC/空選択まで終了しない)はいかなる編集でも維持すること。
  - `fzf-git-log.sh` → `fzf_git_log`、`fzf-git-switch.sh` → `fzf_git_switch`。
- `download.sh -u "…{NUM}…" -s … -e …`(オプションは `-h` を実行して確認)。curl の `--user-agent` は `download_increment.sh`(旧名)がハードコードされている — 表面的な不整合にすぎず、2 つ目のファイルや 2 つ目の機能ではない。
- `dedup_zsh_history.sh` は**デフォルトで dry-run**(重複を列出するだけで何も変更しない)。履歴ファイルの書き換えは `--apply` のみ(対象: `${HISTFILE:-$HOME/.zsh_history}`、`-f <path>` で上書き)で、実行前にタイムスタンプ付き `.bak.*` バックアップを作成する。ユーザーの承認なく実在の履歴ファイルに対して `--apply` を実行してはならない。

## 依存関係(外部バイナリ。`curl` 以外に起動時のチェックはなし)

- fzf スクリプト: `fzf`、`delta`(git-log のみ)、`eza`(cd のみ)、`fd`(cd のみ)、`ripgrep`(`rg`、git-switch のみ)。加えて GNU `sed` / `realpath`(`fzf-cd.sh` はヘッダコメントで `@gnu-sed` を宣言するが実際の sed 使用箇所は移植可能な `s|^\./||` のみで、GNU 版専用は下記 macOS 注意点の git-switch だけ)。`awk` は `fzf-git-switch.sh` でリモートブランチ名の抽出に、`fzf-git-log.sh` でコミットグラフの描画に使用する。
- `fzf-git-log.sh` は **fzf 0.74.0 以上**が必要(`result-final` バインドアクションのため)。
- `download.sh`: `curl`(`command -v` で検証する唯一の依存)、加えて `bc`(遅延時間の浮動小数比較)と `realpath`。
- `dedup_zsh_history.sh`: プレーンな `awk`(スクリプト自体が `LC_ALL=C` を設定する)。
- **macOS 注意点**: 各スクリプトは BSD 版を上書きする GNU coreutils 前提 — macOS では `coreutils`/`gnu-sed` をインストールすること。具体的な破綻ポイント: `fzf-cd.sh` のプレビューは `realpath -s` を呼び出す(インラインで `|| echo` のフォールバックあり)。`download.sh` は `set -e` 下で素の `realpath` を呼び出す(フォールバックなし)。`fzf-git-switch.sh` は `sed 's/\x1b\[[0-9;]*m//g'` で ANSI エスケープを除去する(`\x1b` の 16 進エスケープに BSD 版の同等記述はなく、真に GNU 版専用となっている唯一の `sed` 使用箇所)。

## 編集時の注意点

- `fzf-git-log.sh` は 1 行の `EDITOR_CMD` 配列(現在の値: `nvim -d`)経由で外部エディタを開き before/after の差分を表示する。差分ビューアを差し替えるにはこの行を編集する。差分対象は 2 つの `mktemp` ファイルで、拡張子はコミット対象ファイル名から取る(フォールバックは `.txt`)。before/after のいずれかが存在しない側は空のファイルになる。
- `fzf-git-log.sh` は `git log --graph` ではなく、埋め込みの awk プログラム(`GRAPH_AWK`、ヒアドキュメント)で独自のコミットグラフを描画する: ブランチごとに固定レーン、レーンカラー 5 色、`●` がコミット / `○` がマージ、コミットあたり 2 行。ボックス描画文字(`│ ─ ┼ ● ╯ ╰ ╮ ╭ ┤ ├ ┴ ┬ ○`)は内部では**数値コード**として保持し、描画時のみグリフへ変換する — BSD awk(macOS の `awk version 20200816`)は UTF-8 ロケールでこれらのグリフを等しいと判定してしまうため、文字列比較に戻さないこと。
- `fzf-git-log.sh` は fzf に `<full hash>\t<graph + text>` 形式の行を渡す(メッセージ行のハッシュは空)し、fzf を `--delimiter=$'\t' --with-nth=2.. --print-query` で実行するため、出力は 3 行(クエリ / カーソル位置 / 選択行)となる。ファイルピッカーから戻る際、これらを使ってクエリとカーソルを復元する(`result-final:pos(...)+unbind(result-final)`)。Enter は加えて `git diff-tree` が 1 ファイル以上を列出することを条件にするため、**マージコミットは選択不能**になる(diff-tree はマージコミットのファイルを列出しない)。プレビューは `[ -n {1} ]` をチェックするだけである点に注意。
- `fzf-git-log.sh` のファイルピッカー: F9/F10 で前/次の差分ブロックへ移動する。選択ごとに `mktemp -d` で状態ディレクトリを作成する — `--preview` コマンドは delta の出力を `out` に `tee` し、ブロック開始行番号を `starts` に抽出する(`starts.awk`、検出ロジックは telescope.lua の `diff_block_starts` と同一)。`top` は 1 にリセットされ、`jump.sh` が `top` を書き換えて `preview-top`+`preview-down` のキーシーケンスを出力する。ここに状態ファイルを追加した場合は、クリーンアップ用の `rm -f`/`rmdir` の行も合わせて更新すること。`--preview` の 1 行コマンドは delta に渡す前に sed で `+`/`-` 行頭の UTF-8 BOM を除去しているので、プレビュー変更時にこの処理を失わないこと。
- `download.sh` は `set -euo pipefail` を使用し、**ダウンロードが HTTP 200 を返さなかったファイルは削除する**(`rm -f "$SAVE_PATH"`)。
- `fzf-git-switch.sh` は選択された**タグ**を意図的に `feature/<tag>` ブランチへマッピングしている(存在しなければ作成、存在すれば切り替える)。このタグ分岐を「簡素化」しないこと — 意図的な仕様である。
- `fzf-git-switch.sh` の色(緑=ローカル/赤=リモート/黄=タグ)は表示専用。選択行は ANSI を除去(GNU sed)した後、無装飾のリストに対し `rg -qxF` の**完全一致**で分岐を判定する。glob 照合へ戻さないこと — ブランチ名は `/` を含み得る。
- `fzf-git-switch.sh` のリモートブランチ判定は `origin/*` プレフィックスのみを扱う。それ以外のリモートのブランチはローカルブランチ扱いに落ち、`git switch` が失敗する(現状の仕様。編集時に無断で「修正」せず状況を報告する)。
- `fzf-git-switch.sh` にはコメントアウトされたリモートタグ対応(`# support for remote tags` ブロック)がある。意図的に無効化されているだけで、「修正」すべきバグではない(`remote_tags` は宣言・判定されるが常に空)。ブロック本体は廃止済みの一時ファイル `$tmp3` を参照するため**単にコメントを解除しても動作しない**。なお、`tmp2` の言及はリモートブランチ分岐の古いコメントのみ — 現設計は一時ファイルなしで refs を直接取得する。
- `dedup_zsh_history.sh` は複数行コマンド(末尾が `\`)1 レコードへ結合し、`: <ts>:<dur>;` プレフィックス除去後のコマンド本文をキーとして、**最後**(最新)の出現を保持する。ファイルは即座に書き換える(`cat "$TMP_OUT" > "$HIST"`)。変更を反映するにはユーザーが `exec zsh` を実行する(または新規ターミナルを開く)必要がある。
