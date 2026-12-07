# 1489：追加の機能と説明書

## 1695 FX（外付け flash）：対応する（利用者の決定、2026-12-07）

手元の FX 専用ゲームは ArduGolf、Manic Miner、Prince of Arabia（v1.0〜v1.2）、Shadows and Eternity（NoIntro、データ付き）。ROM とデータはコミットしない。

### 1700 メモリー本体（`peripherals/fx.fs`）

- W25Q128（16 MiB）を、chip select = PD1、OLED と同じ SPI につなぐ。`AB@FX-ATTACH` で消去済みの chip を付け、`AB-LOAD` が外す。付けていない時の MISO は従来どおり FF で、snapshot も同じ。
- 命令：03・0B（読出し）、9F（EF 40 18）、AB・B9（復帰・power down）、05・35・15（status）、06・04（WEL）、02（page program）、20（4 KiB erase）。ほかは -4304 で停止する。
- 時間は W25Q128JV の標準値：program 0.7 ms（11,200 cycle）、erase 45 ms（720,000 cycle）。内容は chip select が上がった時に変わる。BUSY の間は status 以外を無視するので、終わりは次に使う時に判定すれば足りる。suspend（75）と reset（66、99）は BUSY 中でも実機が従うので停止する。
- byte の途中で chip select が上がると、その byte は届かず MISO は FF。program と erase は実行しない。
- PD1 が入力の時は選択しない（基板の pull-up）。
- 領域は heap から一度だけ取り、外しても返さない。heap は 32 MiB で、返した所に小さな領域が入ると次の 16 MiB が入らないため。
- snapshot は FX がある時だけ tag 11 が付く（`STATE_FORMAT.md`）。
- 変更された 4 KiB 区画を `AB@FX-DIRTY` に記録する（1702 の保存で使う）。
- 試験：`tests/test-fx.fs`。本体が増えて `run.fs` が命令の上限を超えたので、gpio-cache・pending・lazy-sync・access-cost を `run-host.fs` へ移した。件数は、移した 43,109 と FX の分だけ動いた。
- 1943 の速さ（i7-8700K、窓なし）は 36.8% で前と同じ、終了時の状態も同じ。
- codex のレビュー：4件のうち3件を直した（suspend の診断、ID の途中での復帰、status 2・3 の工場値）。復帰後の tRES1（3 µs）を守らないアクセスを止める案は採らない。その間の動作はデータシートに定めがなく、実機で動くゲームまで止めるおそれがあるため。

参照：Winbond W25Q128JV datasheet、ArduboyFX と Arduboy-Python-Utilities（Mr.Blinky、CC0-1.0。命令の使い方とデータの配置の確認だけに使い、コードは写していない）、利用者の Rust 版 `fx_flash.rs`。

### 1701 データファイル（`fxload.fs`）

- ゲームの実パスの隣で、`game.bin`、`game-fx.bin`（利用者の Rust 版と同じ）、`fxdata.bin`（NoIntro の ZIP の中の名前）の順に探し、最初の1つを使う。`fxsave.bin` は `fxdata.bin` の時だけ、最初のセーブとして読む。どれも読むだけ。なければ chip を付けない。
- 配置は開発用の書込みと同じ：データ（256 byte 単位）、セーブ（4 KiB 単位）、16 MiB の終わり。Manic Miner（FFB5）、Prince of Arabia（v1.0 F15C、v1.1・v1.2 F5B3）、Shadows and Eternity（FF9F）は、プログラムの中のデータの page と一致する。
- flash cart の作成道具と同じく、予約の割込み vector 0x14（データ）と 0x18（セーブファイルがある時）に RETI と page（上位 byte が先）を書く。ArduGolf は組み込みの page（FFB2）がセーブなしの配置で、セーブの組み込みの page は 0 なので、これが要る。
- 大きすぎるファイル、空のファイル、読めないファイルは `phase=fx` で止まり、窓を開かない。
- codex のレビュー：重要な不具合なし。open・read・close の失敗の注入、長いパスの試験はない。

### 1702 FX のセーブ（`fxsave.fs`）

- ゲームの隣の `game.fxs` に、ゲームが変えた 4 KiB の区画だけを保存する。形式はファイルの先頭の注釈にある。header のデータとセーブの page、読み込んだデータの先頭 64 KiB の hash が合わなければ、起動を止めてファイルを残す。
- 正常終了の時に、EEPROM の後で保存する（`AB@PLAY-SAVE`）。片方が失敗しても両方を試し、最初のエラーを投げる。エラーで止まった時は保存せず、警告を出す。
- 置き換えの順は `save.fs` と同じ。違いは、失敗で残った tmp や bak を自動では片付けず、次の保存も起動も止めること。完全なセーブを上書きしない。
- codex のレビューの指摘1件（`AB@FXS-UNCHANGED` が値を1つ余分に使う）は誤りだった。`DUP E <> SWAP H AND OR` は1つ受けて1つ返す。保存の前後の stack の深さを試験に足した。
- 試験は `run.fs`・`run-devices.fs`・`run-host.fs` の3つに分けた。本体が増えるたびに命令の上限（65535）を超えるため。

### 1703 手元の4本での確認（Linux、2026-12-07）

- ボタンを押しながら30仮想秒ずつ、窓なしで動かした。6つの ROM（4本、Prince of Arabia は3つの版）がどれも停止せず、題名の後のゲームの画面まで進む。
- 見つけて直したこと：
  - **始まりの状態。** Arduboy FX の bootloader（Cathy3K）は、DDRD・PORTD を戻さず、flash に power-down を送ってから `jmp 0` でゲームへ移る。Manic Miner・Shadows and Eternity・ArduGolf は `in DDRD; ori D0; out DDRD` だけで、PD1 を出力にしない。chip がある時の reset で、PD1 を high の出力、chip を power-down にした。PD1 を使うことは、4本のプログラムが PORTD の bit 1 を操作することから決めた。bootloader のほかの設定（SPCR など）は写していない。
  - **最後の bit。** mode 0 の最後の bit は、転送の終わりの SCK 半周期前に標本化される。それ以後の CS と D/C の変化は、その byte が届いたものとして受け付ける。ArduGolf は終わりの1 cycle 前に OLED の CS を上げるので停止していた。
- codex のレビューの指摘1件を直した：CS を上げた時刻ではなく、最後の標本化の時刻で status の BUSY を決める。
- 速さ（i7-8700K、窓なし、最初から30仮想秒、ボタンあり、1回）：ArduGolf 16%、Manic Miner 14%、Prince of Arabia v1.2 21%、Shadows and Eternity 12%。
- 確かめていないこと：実際のゲームが FX に書く場面（30秒の間にはなかった。保存は `tests/test-fxsave.fs` で確かめた）、窓と音を付けた FX のゲーム、Windows と Mac。**Windows の試験は、利用者の指示（2026-12-07）でまだ行わない。**
