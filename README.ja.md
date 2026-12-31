# Xelapse

[English](README.md) | [简体中文](README.zh-CN.md)

macOS のメニューバーから、プロジェクトごとの作業時間を記録するタイムトラッカーです。

## 画面

<img src="Documentation/Images/ja/dashboard.png" alt="月ごとの作業時間を表示したダッシュボード" width="720">

<img src="Documentation/Images/ja/menu-bar.png" alt="プロジェクトを選んで計測を始めるメニューバー画面" width="664">

- macOS 14 以降
- ローカル保存

## 主な機能

- メニューバーからタイマーを開始・停止。複数プロジェクトの同時計測や、過去の時刻からの開始にも対応しています。
- 一定時間操作がない場合はタイマーを自動停止し、離席時間を記録から除外します。
- 記録に作業内容を付け、リストや月間タイムラインから追加・編集できます。
- 月ごとの作業時間を集計し、CSV で保存できます。
- プロジェクトを管理し、アイドル検知、Mac ログイン時の自動起動、表示言語などを設定できます。
- プロジェクト・記録・作業内容・設定をまとめて 1 つのファイルにバックアップし、そこから復元できます。

## プライバシー

記録は Mac の中に保存され、外部へ送信しません。アイドル検知では入力内容を取得せず、最後のキーボードやマウス操作からの経過時間だけを使います。アクセシビリティ権限と入力監視権限は不要です。

## インストール

[最新のリリース](https://github.com/HappyOnigiri/Xelapse/releases/latest)から `Xelapse-vX.Y.Z.zip` をダウンロードして展開し、`Xelapse.app` を `/Applications` に移動してください。

このアプリは ad-hoc 署名を使用しており、Apple の公証を受けていません。初回起動時は開発元を確認できないため、macOS によって起動を止められる場合があります。一度アプリを開こうとしたあと、**システム設定 > プライバシーとセキュリティ**を開き、「セキュリティ」までスクロールして**このまま開く**をクリックしてください。詳しくは [Apple の「未確認の開発元からの Mac アプリを開く」](https://support.apple.com/ja-jp/guide/mac-help/mh40616/mac)を参照してください。

### ソースからビルド

ソースからのビルドには Xcode と XcodeGen が必要です。XcodeGen は Homebrew でインストールできます。

```sh
brew install xcodegen
```

リポジトリを取得し、アプリをビルドして `/Applications` に配置します。

```sh
git clone https://github.com/HappyOnigiri/Xelapse.git
cd Xelapse
make install
```

`make install` は既存の `/Applications/Xelapse.app` を置き換え、コマンドラインから使うためのラッパースクリプトを `~/.local/bin/xelapse` に作成します。別のディレクトリに置く場合は、`make install BIN_DIR="$HOME/bin"` のように `BIN_DIR` を指定してください。

### コマンドラインから使う

アプリ本体は、データを JSON（`xelapse daily-csv` は CSV）で出力する読み取り専用のコマンドとしても動きます。アプリと同じデータを読み、データを変更せず、計測中のタイマーも止めません。

zip からインストールした場合は、ラッパースクリプトを自分で作成してください。`rm -f` は既存の `~/.local/bin/xelapse` を先に削除します。Xelapse 以外のファイルがある場合は、事前に別の場所へ移してください。

```sh
mkdir -p ~/.local/bin
rm -f ~/.local/bin/xelapse
cat > ~/.local/bin/xelapse <<'EOF'
#!/bin/sh
# Xelapse CLI wrapper
exec "/Applications/Xelapse.app/Contents/MacOS/Xelapse" "$@"
EOF
chmod +x ~/.local/bin/xelapse
```

シンボリックリンクではなくスクリプトにしてください。リンク経由で起動すると、アプリが自分のバンドル（`Bundle.main`）を見つけられず、アプリの設定を読めません。そのため、`xelapse status` の `lastHeartbeat` が null になり、`xelapse daily-csv` のヘッダー行も正しく出力されません。

| コマンド | 出力 |
| --- | --- |
| `xelapse projects` | すべてのプロジェクト |
| `xelapse status` | 計測中のタイマーと開始時刻 |
| `xelapse logs [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | 期間内の記録（既定は今日） |
| `xelapse report [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | プロジェクト別・作業内容別の合計時間 |
| `xelapse daily-csv [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--project NAME\|UUID]` | 日付別の稼働時間と作業内容の CSV（ダッシュボードの「日付別 CSV」と同じ内容） |
| `xelapse doctor` | コマンドが読むデータの場所 |

CSV をファイルに保存するときは、`xelapse daily-csv --from 2025-01-01 --to 2025-01-31 > daily.csv` のように出力をリダイレクトしてください。

日付は日本時間です。出力の項目、既定値、終了コードは `xelapse help` で確認できます。

## コントリビュート

不具合や機能提案は [Issues](https://github.com/HappyOnigiri/Xelapse/issues) へ、変更は Pull Request で送ってください。

Pull Request を作成する前に SwiftLint をインストールし、`make ci` が通ることを確認してください。

```sh
brew install swiftlint
make ci
```

## ライセンス

[MIT License](LICENSE) の下で公開しています。
