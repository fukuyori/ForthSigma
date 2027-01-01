# NESエミュレーターの起動と途中セーブ

Sigma 0.15.0の全部入り版を使用します。このフォルダーの実装には、F3/F4による途中セーブを追加しています。

リポジトリのルートで起動します。

```powershell
sigma emu/nes/play.fs "emu/roms/Nes/1942 .nes"
```

別のカレントディレクトリからは、起動用スクリプトも使えます。

```powershell
D:\home\source\zig\forthz\emu\nes\run.ps1 -Game "D:\games\game.nes"
```

`.nes`が1つだけ入ったZIPにも対応します。一般の操作・対応マッパー・互換性と途中セーブは、[日本語説明書](../../docs/emu/nes/README.ja.md)と[英語説明書](../../docs/emu/nes/README.md)にも記載しています。

## 操作

| キー | 操作 |
|---|---|
| 矢印 | 十字キー |
| X／Z | A／B |
| Enter | Start |
| 右Shift／Tab | Select |
| **F3** | **現在の実行状態を保存** |
| **F4** | **保存した実行状態へ戻る** |
| F5 | リセット |
| Esc | 終了 |

F3/F4は予約キーで、`NES-KEY!`ではゲームのボタンへ割り当てられません。押し続けた際のキーリピートでは、最初の保存・復元だけを実行します。

## 途中セーブと再開

標準の保存先はゲームと同じフォルダーの `game.nss` です。`game.nes`でも`game.zip`でも、拡張子を`.nss`へ替えた名前になります。**ゲームごとに1スロットで、F3を押すたびに上書きします。** 保存・復元の結果はコンソールへ表示します。

CPU、メモリ、PPUの走査・描画・スプライト、APUの各チャンネル・DMC・音声生成位相、割り込み予定、コントローラーの読み取り途中の状態、マッパー0〜4のバンクやIRQ状態を保存します。復元すると、保存後に進めた内容は保存時点へ戻ります。

アプリ終了後は、同じゲームを指定して `--load-state FILE` を付けます。

```powershell
sigma emu/nes/play.fs "emu/roms/Nes/1942 .nes" --load-state "emu/roms/Nes/1942 .nss"

# ゲーム別・場面別に保存先を選ぶ
sigma emu/nes/play.fs game.nes --state states/scene1.nss

# 保存先を明示しなければ、読み込んだファイルを以後のF3/F4にも使用
sigma emu/nes/play.fs game.nes --load-state states/scene1.nss

# 起動スクリプトの対応する引数
.\emu\nes\run.ps1 -Game game.nes -State states/scene1.nss
.\emu\nes\run.ps1 -Game game.nes -LoadState states/scene1.nss
```

ROMは引き続き必要です。ZIPから起動したゲームも、同じROM内容であれば状態を読み込めます。終了時の途中セーブは自動では行いません。

電池バックアップの **`.sav`とは別の機能**です。`.sav`はゲームが持つセーブ用RAMを自動保存し、`.nss`はF3を押した場面の実行状態を保存します。途中状態を復元するとセーブ用RAMも戻り、その内容は以後の`.sav`への自動保存・終了時保存にも反映されます。

## ファイルの検査と失敗時の扱い

- 状態はSigma NES独自形式 `SIGNEST1`。最大8 MiBです。他のエミュレーターのステート形式は読み込めません。
- ROMヘッダー・PRG・CHR ROMのCRC32、マッパーとバンク数、状態形式・全体長・データCRC・主要な値やページマップの範囲を検査します。別のROMや壊れた状態ファイルは、ゲームの状態を変更する前に拒否します。
- 保存は一時ファイルへ書いて同期・クローズした後、保存先を置き換えます。ロード中のROM／ZIPと、そのゲームの`.sav`への上書きを拒否します。
- 復元失敗時はメッセージを表示して現在のゲームを続けます。音声の物理キューと実時間の基点は復元時に作り直します。
- ファイルにはホストポインター、実行トークン、OSハンドルを含めません。読み込み後はCPUページ表とPPUの描画用キャッシュを再構築します。

ライブラリーとして使う場合は `play.fs` を読み込んだ後、`NES`内の `NES-STATE-SAVE ( a n -- )`／`NES-STATE-LOAD ( a n -- )`を呼びます。`NES-STATE! ( a n -- )`でF3/F4の保存先を変更できます。

## 検証

```powershell
python emu/nes/tests/test_state.py sigma
sigma emu/nes/play.fs --help
```

自動試験はすべて `emu/nes/build-state/` 内へ出力します。

- マッパー0〜4それぞれ2プログラムで、通常実行／同一プロセスで復元／別プロセスで復元した後の状態ファイルがバイト単位で一致。
- 破損・サイズ超過・版違い・別ROM・不正なページマップなどの拒否後も、現在の状態が一致。保存失敗時にもROMと現在の状態を維持。
- ZIP、電池バックアップの保存先とRAMの復元、F3/F4、キーリピート、実際の起動引数による復元を確認。
- 既存プレイヤーの回帰試験194項目が合格。試験データの出力先だけをこのフォルダー内へ変更したコピーで実施。
- 手元の`1942 .nes`、`scroll.zip`、`moby.zip`、`dropoff7.zip`でも、120画面後に保存し、同じ入力で30画面進めた結果が、同一プロセス・別プロセスの復元後ともに一致。元ファイルのハッシュも不変。
- ネイティブウィンドウとPCM装置を開き、F3/F4と同じ処理を呼ぶ試験でも、CPUサイクル・PC・画面CRCと描画完了が一致。音声ハンドルを再開でき、試験中のキュー切れ・サンプル損失は0。

結果は `build-state/state-validation.json`、`build-state/state-games.json`、`build-state/legacy-play.log`、`build-state/native-state.log`。F3/F4の物理キー操作と、復元後の音声の実聴は、確認は省略（2027-01-01、利用者の判断）。
