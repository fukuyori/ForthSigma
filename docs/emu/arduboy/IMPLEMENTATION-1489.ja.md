# 1489：追加の機能と説明書

[English](IMPLEMENTATION-1489.md) · 日本語 · [目次](../README.ja.md)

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
- codex のレビュー：重要な不具合なし。open・read・close の失敗の注入、長いパスの試験がなかったので、1719 で確かめた。
- 1719（2026-12-08、Linux、`strace` で OS の失敗を起こす）：4つの名前で、探す・開く・大きさを調べる・読む・閉じるのどこで失敗しても、`phase=fx` とファイル名を出して止まる。chip と開いたファイルは残らず、続けて別のゲームを読める。途中で読めなくなると `short read`。パスは 4087 byte まで動き、4088〜4095 は `path too long`、4096 以上は -4300 で止まる（`arduboy.fs` の表示は `window, sound or system error`）。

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

## 1696 `.arduboy` と ZIP を直接開く（`archive.fs`、2026-12-08）

- `sigma emu/arduboy/arduboy.fs game.arduboy` のように、HEX と同じく渡す。拡張子ではなく先頭の `PK` で見分ける。Sigma の ZIP の語（1704）を使い、ディスクには広げない。`AB-LOAD` の中で行うので、`AB-HEADLESS` でも使える（FX のデータを付けるのは `AB-PLAY` だけ。広げたファイルと同じ）。
- FX のゲームの ZIP も広げずに開く。追加が少なく、手元の FX の ZIP がそのまま動くため。データは chip の領域へ直接読む。ZIP の時は、ZIP の隣の `.bin` は探さない。
- 選び方は `SPECIFICATION.md` 7.1 の終わり。`ArduboyMini` は配線が違うので選ばない。両方ある時は `info.json` の並びで最初のものを使う。
- `info.json` は小さな JSON の読み手で読む。手書きのものもあるので、BOM、閉じる前の余分なコンマ、文字列の中の改行、終わりの後の文字を許す。選ぶのに使う項目が文字列でも null でもなければ止まる。名前は ZIP の中を探すためだけに使い、ディスクのパスにはしない。
- セーブ（`.eep`、`.fxs`）は ZIP の隣に ZIP の名前で作る。`game.zip` を広げた `game.hex` が同じフォルダーにあれば、同じセーブを使う。
- 制限：HEX と `info.json` は 1 MiB まで、ZIP の中の名前は255バイトまで。
- 試験：`tests/test-archive.fs`（`run-host.fs` に入れた。passed 133280）、`tools/check-play.py` の `.arduboy`（スクリプトと単独の実行ファイル、Linux）。
- 手元の ZIP 532本と `.arduboy` 4ファイルを、そのまま読んだ時と Python で広げてから読んだ時で、プログラムと FX の内容が全部同じ（7本が FX）。
- 利用者が用意した `.arduboy`（SIEGE、Omega Horizon、FX の Omega Monsters - Pocket Pet）は、窓なしでボタンを押しながら30仮想秒を停止せずに進み、ゲームの画面が出る。速さは 19%、25%、19%（i7-8700K、1回）。ROM はコミットしない。
- 1943 の速さは 37.2% で、変更前（37.4%）と同じ。実行体は今の main から作り直した `.work/arduboy/sigma-fast/`。
- codex のレビューの5件：型の違う項目、ZIP を閉じる時の失敗、値の途中の空白を直した。FX の読込みの失敗で前の ROM に戻さないこと、headless で FX を付けないことは、広げたファイルと同じなので変えず、仕様に書いた。
- 確かめていないこと：窓と音を付けた本物の `.arduboy`、Windows と Mac。

## 1697 LED：表示しない（利用者の決定、2026-12-08）

状態（点灯・消灯）は今までどおり `gpio.fs` が持つ。画面・音・操作には影響しない。LED を使うゲームの数は数えていない。

## 1698 利用者向けの README（2026-12-08）

- `README.md` と `README.ja.md`。`docs/README` の両言語からつないだ。
- 設定の例（`-e` で `AB-SCALE`・`AB-MUTE`・`AB-KEY!`）は Linux の仮想画面で動かし、窓が6倍になること、キーの設定が入ることを確かめた。単独の実行ファイルは別のフォルダーへ写して、使い方の表示まで確かめた。
- codex のレビューの3件（残った `.tmp`・`.bak` の片付け方、確かめていない範囲、Zig の案内）を直した。

## 1699 まとめ（2026-12-08）

| 項目 | 結果 |
| --- | --- |
| FX（1695） | 実装済み、Linux で確認 |
| `.arduboy` と ZIP（1696） | 実装済み、Linux で確認 |
| LED（1697） | 表示しない |
| README（1698） | 日本語と英語 |

残っている確認：

- Windows、窓と音、FX のセーブは、下の 1710 で確かめた。
- Mac の画面・キー・音。

次は Windows の確認（1710）と、高速化の試作（1694）。

## 1710 Windows の確認（2026-12-08）

Ryzen 7 7700、Windows 11 Pro 10.0.26300、`0b1f612` を `-Doptimize=fast` でビルド。Windows 側の Claude が実行した。

- 1712：`run.fs` passed 75764086、`run-devices.fs` 5050900、`run-host.fs` 133280、どれも failed 0 で Linux と同じ。`build-app.fs` で `arduboy.exe` ができ、引数なしで使い方を出す。
- 1711・1713：`tools/check-packages.py`（その後、保存の前と読み直した後の中身も比べるように直し、Linux で10ファイルとも合格。保存を省くと失敗になることも確かめた）で、FX の6ファイルと `.arduboy` の4ファイル（2つは同じ中身）を、窓なしでボタンを押しながら30仮想秒動かした。cycle 数と、画面・データメモリー・FX の中身の CRC32、セーブの内容が、10ファイルとも Linux と同じ。日本語の名前のフォルダーでのセーブと読み直しも通る。
- 速さ（4本同時なので目安）：Windows 14.8〜29.8%、Linux の i7-8700K 11.4〜23.4%。
- 30秒の間に FX へ書いたゲームはない。
- 1714：利用者が Windows の `arduboy.exe` で Omega Monsters - Pocket Pet（FX、`.arduboy`）を遊び、**画面・音・キーが動いた**。終了時に `.fxs`（4132 byte、区画1つ）ができ、元のファイルは変わらない。
- もう一度起動すると初めからだった。利用者は移動しただけで、記録の中身も始めの値だった。配布ページによると、このゲームは宇宙船の中のコンピューターでセーブする。移動だけなら初めからになるのが自然で、不具合を示すものは見つかっていない。
- 進んだ状態のセーブ（Linux、窓なし）：記録の値を変えた `.fxs` から始め、コンピューターまで動かした。ゲームは値を読み、自分で次の記録を書き、その `.fxs` は次の起動でも同じ内容で読まれる。8 byte の記録のうち、1・2・4・6・7 byte 目（0から数える）の変更は新しい記録にも残った。5 byte 目の 1 は 0 に書き直され、0 byte 目を `0x50` から `0x40` に変えると全部が始めの値になる。どちらもゲームのプログラムどおり：0 byte 目は版の印、5 byte 目は2匹目の食事の回数で、2匹目がいなければ読まない。
- 利用者がもう一度 Windows で遊ぶと、`.fxs` に変わった記録（`50 00 00 00 03 00 00 00`）が加わった。その写しを窓なしで起動すると、ゲームの RAM の2か所（0x228、0xAEA）だけが 0 から 3 になり、**実際に遊んで変わった値が次の起動で戻る**（Windows 側の Claude が確認）。最初の画面には出ない値なので、利用者には見分けられなかった。値は1匹目の食事の回数。
- 1716 進化した姿のセーブ（Linux、窓なし、`.work/arduboy/1716/evolve.py`）：プログラムによると、1匹目は食事60回で進化する。59回のセーブと食べ物を用意し、残りはゲームに任せた。6通りの乱数の操作のうち3通りで、食事が60回になって進化し、コンピューターで保存し、**起動し直すと進化した姿の絵が出る**。ほかの3通りは時間内に食べ物を与えなかったので、進化していない。進化した3通りは Windows でも、途中の値・画面・セーブが Linux と同じ。直した `check-packages.py` も Windows で10ファイルとも合格し、値は前と同じ。
- 1715：プログラムの直しはない。README の確認の範囲と、セーブの注意を直した。

## 1718 ボタンを押して見つかった停止（2026-12-08）

1670 の410本と BitWars、crates を、ボタンを押しながら10仮想秒動かした（`.work/arduboy/1718/play.py`）。399本は止まらず、13本が止まった。1739 の修正前の版の結果。

1739 の修正後の版では、ArduboyCollection の残り297本（1737、`.work/arduboy/1737/play.py`）を同じ条件で動かした。止まったのは Catacombs of the Damned、Farkle、Arduminer、Ardynia の4本で、場所は下と同じ。412本の方は、186本と、止まったゲームのうち FX 専用の2本を除く全部を流し直した。Lion Tamer と Micro Tower Defense は止まらず、ほかは前と同じ所で止まる。残りの約220本は流し直していない（試験を選んで最小限にする、利用者の指示）。

- エミュレーターの誤り：Lion Tamer（1738、Timer1/3 の PWM の COM=1）、Micro Tower Defense（1739、`OUT SREG` の直後の割り込み）。どちらも直し、試験を足した。直す前の版では、足した試験が失敗する。
- ゲームの範囲外アクセス（決定 1668 により -4303）：Catacombs of the Dead、Farkle（1740）、Dungeons 2（2つの版）、Arduminer（2つの版）、Ardynia。Farkle は名前の先頭の1文字を書込み先の番地として渡し、r0〜r9 を壊す。
- 対象外の機能：Launcher（flash の自己書換え）、Arduboy Visual Novel Demo（watchdog で bootloader へ移る）。
- FX のデータなしで動かしたもの：ArduGolf (FX Only)、Shadows and Eternity。データ付きの実行は上の記録にある。
- 1739 の codex のレビュー：ゲームの実行に関わる不具合なし。ホストからの SREG の書込みの違いは SPECIFICATION に書いた。
- Linux の窓（`.work/arduboy/1718/window.py`・`golf.py`、仮想の X11 の画面、本物のキー、音はファイルへ）：読み込み方の種類ごとに1本。`.arduboy` の Omega Monsters（FX）と、HEX と FX のデータが別のファイルの ArduGolf。2本とも、画面、キー、音、Esc の終了が動き、元のファイルは変わらない。ArduGolf は球を打つところまで動かした。`.eep` もできる。この2回の実行では、ゲームが FX へ書かなかったので `.fxs` はできない（`.fxs` の読み書きは 1710・1716 の記録）。
