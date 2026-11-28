# shell scripts

## Setup

- `fzf-*.sh`(3本)は実行ではなくシェル設定(`.bashrc`/`.zshrc`)にsourceする。sourceすると以下の関数が定義され、この名前で起動する:
  - `fzf-cd.sh` → `cd`(シェル組み込みの`cd`を上書き。引数ありは標準動作に委譲)
  - `fzf-git-log.sh` → `fzf_git_log`
  - `fzf-git-switch.sh` → `fzf_git_switch`
- 単体で実行可能なのは`download.sh`と`dedup_zsh_history.sh`のみ
- macOSではBSD版と互換性のない部分があるためGNU版が必要: `brew install coreutils gnu-sed bc`(`realpath`・ANSIエスケープ除去・遅延時間の浮動小数比較でGNU版を使用)

## Linter / Formatter

```shell
shellcheck *.sh
shellcheck <TARGET>.sh
shfmt -w *.sh
shfmt -w <TARGET>.sh
```

## [fzf-cd.sh](fzf-cd.sh)

**`cd`** extension shell.

- 無引数で実行するとfzfによるディレクトリ選択UIが起動
- `fd`でサブディレクトリ・シンリンクを検出し、ezaでプレビュー表示
- 選択後自動的に移動し、連続してループ継続可能
- 通常通り引数を渡すと`builtin cd`として標準動作

## [fzf-git-log.sh](fzf-git-log.sh)

**`git log --all --graph`** extension shell.

- `git log --all --topo-order`の結果をawkで独自にグラフ描画し、fzfでフィルタ選択
- グラフはgitgraph.nvim風: ブランチごとにレーン固定・レーン単位で5色に色分け・罫線(`│ ─ ╭ ╮ ╰ ╯ ┼`)で分岐/合流を表示、通常コミット`●`/マージコミット`○`
- 1コミット2行表示(1行目: ハッシュ・日時・作者・ref、2行目: メッセージ)、メッセージ行ではEnter/プレビュー無効
- ファイル選択からESCで戻ると、コミット一覧のカーソル位置と検索文字列を復元
- 2段階選択: まずコミット、次に該当ファイルを選択
- ファイル選択はdeltaで差分プレビュー、F9/F10で前/次の差分ブロックへ移動。決定後はコミット前後差分を`EDITOR_CMD`で設定したエディタ(デフォルト`nvim -d`、VS Code等に変更可)で比較
- マージコミットはファイル選択の対象外(Enter無効)

## [fzf-git-switch.sh](fzf-git-switch.sh)

**`git switch`** extension shell.

- ローカルブランチ・リモートブランチ・タグを統合表示
- タグを選択:`feature/<tag>`ブランチを自動作成（既存時は切り替え）
- リモートブランチ選択時はtrack付きでcheckout

## [dedup_zsh_history.sh](dedup_zsh_history.sh)

**`.zsh_history`** dedup shell.

- 履歴内の重複コマンドを列挙し、最新の1件だけを残して削除
- デフォルトはドライラン(変更なし)、`--apply`で実削除(タイムスタンプ付きバックアップを自動作成)
- 対象は`${HISTFILE:-$HOME/.zsh_history}`、`-f <path>`で変更可能
- 反映にはターミナルを閉じるか`exec zsh`を実行

## [download.sh](download.sh)

**curl** sequential-number batch download shell.

- URLテンプレートの`{NUM}`に`-s`/`-e`の連番を嵌めて一括ダウンロード(ステップ幅`-t`、ゼロ埋め`-z`は`-s 001`から自動検出可)
- 既存ファイルはデフォルトでスキップ、`-f`で上書き / 保存先は`-o`(デフォルト`./downloads`)
- ダウンロード間隔`-d`、リトライ`-r`、ログ`-l`、ドライラン`-n`に対応
- HTTP 200以外の失敗ファイルは自動削除され、サマリーに失敗URLを一覧表示

## Dependencies

- [bc](https://www.gnu.org/software/bc/)
- [coreutils](https://www.gnu.org/software/coreutils/)(macOSはGNU版が必要、`realpath`用)
- [curl](https://curl.se/)
- [delta](https://github.com/dandavison/delta)
- [eza](https://github.com/eza-community/eza)
- [fd](https://github.com/sharkdp/fd)
- [fzf](https://github.com/junegunn/fzf) (fzf-git-logは0.74.0+)
- [gnu-sed](https://www.gnu.org/software/sed/)
- [ripgrep](https://github.com/BurntSushi/ripgrep)

## License

[MIT License](LICENSE)
