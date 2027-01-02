# 1484：AVR CPU・bus・HEX・窓なし実行

[English](IMPLEMENTATION-1484.md) · 日本語 · [目次](../README.ja.md)

実装・検査日：2026-11-28。作業ディレクトリはリポジトリ直下。
エミュレータ本体はすべて外部 Forth である。Sigma 本体・Zig・native core は変更していない。
Git 操作、Sigma の再ビルド、外部 ROM の取得、Rust 版の実行、速度測定は行っていない。

## ファイル

| ファイル | 内容 |
| --- | --- |
| `arduboy.fs` | ARDUBOY 語彙、読込み環境の保存・復元、公開 runner |
| `preflight.fs` | 語彙・公開名・予約名の衝突検査。上書きせず -4300 |
| `state.fs` | flash 32768 byte、data 2816 byte、EEPROM 1024 byte、PC/cycle/IRQ/sleep/reset |
| `bus.fs` | data/flash/register/SP/SREG、I/O hook、時刻同期、診断、256件の環状 trace |
| `cpu.fs` | 仕様4.1の全形式、flag/cycle、decode cache、stack/skip/IRQ/sleep/停止 |
| `loader.fs` | Intel HEX の一時領域での全検証と置換、headless LOAD |
| `tests/run.fs` | 窓・音声を開かない検査入口、group ごとの CATCH と集計 |
| `tests/test-cpu.fs` | 命令・bus・runner・IRQ の検査 |
| `tests/test-loader.fs` | HEX の正常・異常系、ROM 保持、手組みプログラム |
| `tests/roms/sum.md` | 手組み word、各命令の注釈、33命令／43cycle の期待値 |
| `tools/generate-cpu.py` | 専用ハンドラと cold decode の Forth ソース生成 |
| `tools/preflight.py` | 実装の定義名から衝突検査を生成 |
| `tools/fixtures.py` | 手組み HEX と正常7種類・異常35種類の入力を生成 |
| `tools/prepare-checks.py` | 環境復元検査、LOGO の出力先だけを変えた検査コピーを生成 |

生成済み `cpu.fs`、`preflight.fs` を置いているため、通常の利用に Python は不要。
Python はソース生成と検査データの準備だけに使い、命令実行・HEX の解析には使わない。
ソースは UTF-8／LF。HEX の CRLF・不正 CR・BOM 等は、その形式自体を調べる意図的な入力である。
生成物・ログ・LOGO の保存アプリを含む検査出力は `.work/arduboy/1484/` に限定した。

## 実装範囲と動作

仕様4.1の全行を実装した。BSET/BCLR の全別名、q=0 を含む LDD/STD、全乗算形式、
32bit の LDS/STS/JMP/CALL、skip、相対・間接制御、RETI、SLEEP を含む。
WDR は1cycleの無操作。BREAK は -4305、SPM/SPM Z+ と表にない opcode は -4302 で未commitの停止。
停止後の AB-STEP は reset まで同じ例外を返す。host hook の元例外も保持する。

実行時は opcode ごとの専用ハンドラを使い、PC ごとの cache に xt、d/r/K/q、長さ、
cycle、制御フロー区分、第2word由来の値を保存する。hot な CPU 語に locals はない。
flash の公開書込みと正常 LOAD で cache 全体を失効する。
bench の平坦な64KiB RAMや未知命令の無操作処理は流用していない。

SP/SREG は data 上の正本だけを持つ。stack は SRAM の上下限を先に検査する。
return PC は low byte→high byte の順に積む。更新付き間接命令の operand 重複も先に拒否する。
分岐先、長命令の不足、skip 先、bus 範囲を検査し、可能な限り register/PC の更新前に停止する。
IRQ は18 source の flag/mask と vector 順で選び、受付4cycle、idle wake はさらに4cycle。
SEI/RETI の直後は受付せず、次の1命令の完了境界から受け付ける。

公開語は AB-LOAD、AB-RESET、AB-STEP、AB-RUN-CYCLES、AB-RUN-INSTRUCTIONS、
AB-RUN-UNTIL、AB-HEADLESS、AB-REG@/!、AB-DATA@/!、AB-PC@、AB-SP@、AB-SREG@、
AB-TRACE-ON、AB-TRACE-OFF、AB-CYCLES@、AB-FLASH!、AB-EEPROM@/!、AB-SEED!、AB-BUTTONS!、AB-DISPOSE。
命令数 runner の actual は実行命令数であり、IRQ/wake を数えない。
イベントのない sleep は実行済み数で戻る。AB-RUN-CYCLES はその場合も予算まで時刻を進める。
命令や IRQ の完了が予算を超えた分は actual に含め、捨てない。

```powershell
.\zig-out\bin\sigma.exe emu/arduboy/arduboy.fs -e 'ALSO ARDUBOY S" .work/arduboy/1484/sum.hex" AB-LOAD 33 AB-RUN-INSTRUCTIONS . AB-PC@ . AB-CYCLES@ . BYE'
```

結果は `33 7 43`。条件付き実行は例えば `: DONE? AB-PC@ 7 = ;` を定義し、
`100 ' DONE? AB-RUN-UNTIL` とする。predicate は `( -- flag )` を守る。

## 1485 との境界

I/O を単なる RAM として開放していない。SP/SREG、CPU が使う SMCR、仕様6.6に
明記された状態保持専用 USB register だけを登録済みにした。SMCR の予約bitは保持しない。
その他の I/O は read、非0 write、**0 write も** -4304。Timer/SPI 等も現段階では拒否する。
IN/OUT の全番地検査には test 専用 hook を一時登録し、終了時に元の表へ戻す。
これは周辺の実装済み判定には使わない。

1485 は `AB@BUS-INSTALL ( read-xt write-xt check-xt address -- )` を使う。
read は `( address -- byte )`、write/check は `( byte address -- )`。
check は任意の副作用を始める前の設定検査であり、write 側で再び設定を推測しない。
I/O は現在 cycle へ同期してから check/read/write する。

`AB@STATE-SYNC-XT ( -- )` は AB-CYCLES@ までのイベントを時刻順にまとめて反映する。
`AB@STATE-NEXT-XT ( -- absolute-cycle|-1 )` は最も近い未処理イベントを返す。
`AB@STATE-RESET-XT ( -- )` は周辺を reset する。
stub は同期/reset が無操作、次イベントが -1。毎cycleの callback は設けていない。
sleep の予算実行は最大4096cycleごとに同期し、将来のイベントへ予算を越えて飛ばない。
IRQ は全同期後の命令境界で受け付け、その4cycleにも同期する。

flag/mask は `AB@STATE-FLAGS` / `AB@STATE-MASKS` の source 順の cell に真偽値を置く。
source 順は仕様4.3の vector 表順である。機械は単一インスタンス、hook 内の再入実行は対象外。
診断用の `AB@BUS-TRACE-DUMP` は直近256件を古い順に出す。event=0 が命令、1 が bus read、2 が write。

## HEX と診断

最大1MiB、LL/長さ/全hex桁/checksum、EOF、02/04 base置換、03/05長さ、重複、
16bit address境界と32KiB範囲を検査する。空白・改行だけで EOF や data を代用できない。
最終行の改行省略は許すが、LFを伴わない CR は拒否する。
正常時だけ一時 flash を移し、EEPROMをFFにして reset する。
異常時は既存 flash 全体と既存 ROM の診断用パスを保持する。eep の disk I/O は行わない。
file close/free でも最初の例外を維持する。

診断は `ARDUBOY error phase=... code=... file=... line=... pc=... opcode=... cycle=...`。
checksum、重複、長さ等の理由を出す。CPU の PC/bytepc/opcode は16進、cycle/lineは十進。
負例の検査ログに出る ARDUBOY error は意図した診断で、FAIL とは区別する。

## 検査結果

準備と実行はリポジトリ直下の PowerShell で行った。

```powershell
python emu/arduboy/tools/fixtures.py
.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs
.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs
```

両方の最終行は **`passed 4541045 failed 0 skipped 0`**、終了状態は両方 **0**。
ログは `.work/arduboy/1484/standard-final.log` と `fast-final.log`。

- ADD/ADC/SUB/SUBI/SBC/SBCI/CP/CPC/CPI は全 byte 入力対×carry。SBC系は旧Zの両値。
  ADC は旧Z=0でも結果0ならZを立てる。単項8形式は全byte×全初期SREG。
  これらの総当たりは実際の専用ハンドラを直接実行し、算術の桁上がり・借り・符号範囲による独立式と比較した。
- STEP 経由では全 register pair、全即値位置・定数、全q・間接形式、全bit/IO位置、
  ADIW/SBIWの全Kとword境界、乗算の符号/fractional/C/Zを検査した。
- 32bit全形式のskip、不成立・16bit skip・末端、全branch offset正負、stack上下限、
  return PCの両byte、全18 IRQ vector、同時pending優先、SEI/CLI/RETI、I=0、sleep/wakeと予算境界を検査した。
- 正常 HEX 7種類・異常35種類。異常ごとに既存 flash 32768byteを比較した。
- 手組み sum ROM は33命令、43cycle、R17/SRAM[0300]=55。全2816byteを独立期待値と比較し、
  STEP／cycle runner／HEADLESS で一致した。
- 検査は CPU/HEX の範囲。実 timer/端子/PCM の STEP/batch 比較を実施済みとはしていない。

実行体は既存のものを使った。fast のビルド条件の再検証や速度評価は行っていない。

| 実行体 | byte | SHA256 |
| --- | ---: | --- |
| `zig-out/bin/sigma.exe` | 15864320 | `744def2a4252e6dfc77765fe292176c233baa49db472cb608af8659441f451f1` |
| `.work/arduboy/fast/bin/sigma.exe` | 2610688 | `a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f` |

環境復元は別processで、HEX BASE・別語彙の検索順・定義先を保存し、正常、予約名衝突、
途中で例外を注入した読込みを検査した。いずれも復元して終了0。
再現入力は `python emu/arduboy/tools/prepare-checks.py` で用意できる。

| 既存検査 | 最終行 | 終了状態 |
| --- | --- | ---: |
| `emu/chip8/test-chip8.fs` | `passed 3257 failed 0` | 0 |
| `emu/logo/test-turtle.fs` | `passed 3415 failed 0` | 0 |
| `.work/arduboy/1484/test-logo.fs` | `passed 19830 failed 0` | 0 |

LOGO は `.work/1479` に出力するため、出力先だけを `.work/arduboy/1484/logo` に変えたコピーを使用した。
そのコピーが呼ぶ test-savesys も同様に出力先だけ変更した。SAVESYS の検査用アプリ作成は含むが、
Sigma のコンパイル・再ビルドは行っていない。元の `emu/logo/`、`emu/chip8/` は変更せず、
検査前後の SHA256 比較でも変更0件。既存検査が出す同名語の WARNING はそのままログに残した。

## 仕様の追記・差異・残件

仕様書の変更は8.1の公開語表の2行だけ。

1. `AB-RUN-INSTRUCTIONS ( limit -- actual )` を追加。
2. `AB-RUN-UNTIL ( limit predicate-xt -- actual )` を追加。

理由は、1484 の依頼にある命令数指定・条件付き実行について、従来の公開語表には名前と
stack効果がなかったため。いずれも命令数、sleep/IRQの扱い、0予算を明記した。
CPU の命令表・flag・cycle・HEX の許容範囲は変更していない。

1484 の実装範囲における仕様からの既知の逸脱はない。
Timer/PLL/ADC/SPI/EEPROMの実動作、USB ready/GPIO/OLED/音声、UI、eep保存、
AB-SNAPSHOT の全周辺payloadと STATE_FORMAT、AB-MAIN の通常起動・SAVESYS は後続タスクの範囲で未実装。
stub を全周辺対応と扱わない。avr-gcc と Rust 比較・実ゲーム・実UI/音声検査も実施していない。

利用者の追加判断が必要な事項はない。推奨は仕様どおり1485で hook を実周辺へ接続して検査し、
仮想cycleを保持する Forth 実装を続けること。速度不足を理由とする本体側への実装移動は行わない。

## 1606: bus trace の任意記録

記録は読込み時にOFF。`AB-TRACE-ON ( -- )` は毎回件数を0へ戻し、その時点から新しく記録する。
`AB-TRACE-OFF ( -- )` は記録を止める。OFF中はbufferと件数を変更しない。
設定はAB-RESET/AB-LOADをまたいで保持する。記録ON中の7-cell形式とdumpの出力形式は従来どおり。
`AB@BUS-TRACE-DUMP` はOFF中、`ARDUBOY trace disabled; use AB-TRACE-ON to start recording.`
の1行だけを表示し、残っている記録は表示しない。診断には実行前に `AB-TRACE-ON` を呼ぶ。
