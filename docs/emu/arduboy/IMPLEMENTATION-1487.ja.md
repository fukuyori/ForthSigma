# 1487：実ゲーム起動のUSB対応と互換性検証

[English](IMPLEMENTATION-1487.md) · 日本語 · [目次](../README.ja.md)

## 結論（2026-12-07）

- ArduboyCollection 317本は、3秒の実行で315本が完走する。止まるのは Arduminer と Ardynia だけで、ゲームがメモリの範囲外にアクセスするため対象外（1668）。
- FX collection と NoIntro の、中身の違う410本は、406本が3秒を完走する。止まる4本も、完走しても画面が真っ黒の6本も、対象外の理由が分かっている（1670）。
- core set 20本の10秒の確認（入力あり・なし）は、40回すべて完走し、画面も正しい（1679）。
- 対象外のまま：FX flash、flash の自己書き換え、製品版と違う配線、data 範囲外のアクセス。
- datasheet と違うと分かっていて変えないもの：Timer0/1/3 の出力 OCnx は一致と同時に変わる（1677）。datasheet に定めがないもの：Timer4 の counter が OCR4C を超えると次の tick で0に戻す（1676）。
- 以下は時系列の記録で、途中の節の「残り」「未検証」「確認待ち」はその時点のもの。

## 2026-11-28 の記録

実装日：2026-11-28。この時点ではタスク全体は未完了。以下は実測済みの範囲と実施待ちを区別した記録。
すべてのAVR実行・周辺処理・入力・画面取得は外部Forthで行う。
Sigma本体の変更・再ビルド、Git操作、Rust版の実行、ROMの複製・再配布は行っていない。
書込みは`emu/arduboy/`と`.work/arduboy/`内だけ。

## 実装とファイル

- `peripherals/usb.fs`：仕様6.6のホスト未接続USB起動用近似、endpoint選択、ready応答、送信記録。
- `arduboy.fs`：USB読込みとreset接続。
- `snapshot.fs`：tag10へ件数とcycle/endpoint/byteの送信記録を格納。既定version1の形式を維持。
- `bus.fs`：data範囲外の診断addressを、直前の正常アクセスではなく要求された番地にする。
- `peripherals/irq.fs` / `tools/generate-peripherals.py`：対象外のwatchdog IRQ有効化を診断停止し、TWCRの無効状態だけを受理する。
- `tests/test-usb.fs`：ROMを含まない手組みAVRのUSB初期化/poll、WDT無効化、ready/config、endpoint、送信上限/reset、snapshot。
- `tools/game-runner.fs`：AB-LOAD、AB-RUN-CYCLES、cycle指定AB-BUTTONS!、8192byteのframebuffer、短い診断行。
- `tools/run-games.ps1`：fast版を1件ずつ逐次実行、ゲームごとのcheckpoint・exit・wall時間・結果JSON。重い実行を並列化しない。
- `tools/core-set.json`：game.iniの記載から選んだ許容的ライセンス20本。ROM内容は含まない。
- `tools/framebuffer-png.py`：Forthが書いた8192byte画面だけをPNGへ変換。AVR実行には使わない。
- `preflight.fs`、`tools/preflight.py`：新しい予約語の衝突確認。

## 根拠と仕様変更

主根拠は同梱SPECIFICATION.mdの6.6（承認済み起動用近似）。
GitHubの[avr-libc iom32u4.h](https://github.com/avrdudes/avr-libc/blob/main/include/avr/iom32u4.h)を読取り、
WDTCSRの60、WDE/WDCE/WDIEのbit番号、SMCRのSE/SMを確認した。header本文の取込みはない。TWCR=BC、TCCR4AのPWM4A/COM4Aのbitも同headerで照合。
[Atmel ATDFのGitHubミラー](https://github.com/avr-rust/avr-mcu/blob/40d15c1c56c34926f0ee3a00cff2ceda491d8389/packs/atmega/ATmega32U4.atdf)もregister名/bitfield確認に読取り、本文は取り込んでいない。
USB ready固定値を実機datasheetの正確な状態と扱わない。その他のWeb参照はしていない。

SPECIFICATION.md 6.6へ登録番地と近似の限界を補足した。

| register（16進） | 動作 |
| --- | --- |
| UHWCON D7、USBINT DA | 状態保持 |
| USBCON D8 | USBE/FRZCLK/OTGPADE（B0）保持 |
| USBSTA D9 | 08固定 |
| UDCON E0、UDINT E1、UDIEN E2 | 状態保持。USB IRQなし |
| UDADDR E3 | 書込み値 OR 80を返す |
| UEINTX E8 | A1固定、clear受理後もready |
| UENUM E9 | 下位3bit、0..6受理、7は-4304 |
| UERST EA、UECONX EB、UECFG0X/1X EC/ED、UEIENX F0 | 共通の状態保持latch。実endpoint bank/FIFOなし |
| UESTA0X/1X EE/EF | 61/00固定 |
| UEDATX F1 | read=0。ep>=3 writeは最大65536件のcycle/ep/byte記録とhexログ |
| UEBCLX/HX F2/F3 | 40/00固定 |

TWCR=BCはread=0/write=0だけを追加し、TWI通信やIRQは生成しない。非0 writeは-4304。

PLLCSRの既存PLLE即PLOCKを使用。USB時計/実列挙/ホスト接続/受信を実装した意味ではない。
USB ready値はPLL/attachによらない起動用近似である。
WDTCSRは無効化準備/無効化のみ受理しread=0。WDCEなしWDEとWDIEは-4304。
watchdog reset、idle以外のsleep、その他対象外のアクセスは診断停止を維持する。
STATE_FORMAT.mdにもtag10の必要容量189034+10×件数を追記した。

## 回帰テスト

初回USB実装時：

| コマンド | 最終行 | 終了状態 |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170432 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170432 failed 0 skipped 0` | 0 |

使用した既存実行体（再ビルドなし）：

| path | byte | SHA256 |
| --- | ---: | --- |
| `.work/arduboy/fast/bin/sigma.exe` | 2610688 | `a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f` |
| `zig-out/bin/sigma.exe` | 15864320 | `744def2a4252e6dfc77765fe292176c233baa49db472cb608af8659441f451f1` |

ログは`.work/arduboy/1487/fast-test.log`と`standard-test.log`。
WDIE負例・診断address・TWCR無効状態を含む最終fast結果は
`passed 5170449 failed 0 skipped 0`、終了0（`fast-final.log`）。通常版も同じ最終行、終了0（`standard-final.log`）。
手組みsum ROMのcycle10/20でA押下/解放するrunner検査も`RUNNER PASS`、終了0。
PowerShell逐次scriptも手組み43cycle HEXでprocess終了0・checkpoint生成を確認した。
負例のARDUBOY errorは意図した診断である。

## 変更前の全件調査（指定どおり3仮想秒予算）

ArduboyCollectionの実際の.hex件数は317。入力なし、48000000cycle予算。
全件が予算到達前に診断停止。batchのprocess終了状態は0（各ゲームの例外をrunnerが捕捉）。
`.work/arduboy/1487/before.log`に全結果。

| 結果 | 本数 |
| --- | ---: |
| ok | 0 |
| -4304 / D8 USBCON write | 312 |
| -4304 / 4E SPDR write | 2 |
| -4304 / C0 TCCR4A write | 1 |
| -4304 / BC read | 1 |
| -4303 / data範囲外 | 1 |
| 合計 | 317 |

範囲外の旧ログaddress=07B3は直前のアクセスが残っており、失敗要求番地を示さない。
1487でbusの診断更新順を修正した。原因の確定は修正後の再実行とtraceで行う。
USBCON以外の5件はUSB実装前から現れていた停止であり、USB修正の効果とは別に扱う。

## 起動の追加診断と時間

1943（作者・ライセンスは下表）は
1600000cycle=仮想0.1秒を停止なしで実行。
code=0、cycle=1600000、点灯979画素、PCM4800標本、process終了0、wall=44.1337378秒。
`.work/arduboy/1487/pilot.log`、`pilot.raw`、`pilot.png`に記録。
PNGを目視すると白い輪郭の大きな文字の一部が画面外へ続く。起動表示の途中であり、タイトルやゲーム画面の合格判定には使わない。

※推計：この1回の速度を単純に延長すると、317本×3秒は約116時間、
20本×10秒×入力あり/なし2条件は約49時間。ROMごとの速度差や停止により実際の時間は変わる。
32,000cycleの全件起動診断を追加で実施するが、これは**3仮想秒の調査の代用ではない**。
変更後の3秒調査件数・20本の合格数は未確定であり、起動成功数をそのまま合格数にしない。

32,000cycle（仮想0.002秒）の全317本追加診断は完了し、process終了0。

| 追加診断の結果 | 本数 |
| --- | ---: |
| 32,000cycle以上へ到達 | 314 |
| -4304 / 4E | 2 |
| -4303 / data範囲外 | 1 |
| 合計 | 317 |

`.work/arduboy/1487/startup.log`。最終番地修正前の実行体なので範囲外addressは旧値07B3。
この表は上の3秒予算表と実行条件が異なる。互換性の修正前後比較や3秒完走とは扱わない。

### 個別traceで確認した残りの停止

> 途中の記録。ここに挙げた残りは、その後すべて対応するか対象外と決めた（冒頭の「結論」）。

`.work/arduboy/1487/probe.log`に400,000cycle予算と各停止時の直近256traceを記録。

| title/source | 確認した停止条件 | 残件 |
| --- | --- | --- |
| Evade 2 / ArduboyCollection | cycle172588、TCCR4A=C0へ42を書込み。PWM4AとCOM4A=1 | 仕様6.1で初期非対応のPWM COM=1。datasheetの出力表と照合して拡張を判断する |
| Pipe Boy / ArduboyCollection | cycle351658、TWCR=BC読出し | TWCRのread=0/write=0だけを追加後、400,000cycleへ到達。非0 writeは-4304を維持 |
| Ardynia / ArduboyCollection | cycle11001、data 18C6へSTS | data上限0AFFを越えることを確認。対象機種/ビルドの確認が必要で、RAM拡大では回避しない |
| Starduino / ArduboyCollection | cycle12661、SPCR=5C（master/MSB/SPI mode3）でSPDR write | 仕様6.2はmode0だけ。SSD1306のclock条件を一次資料で確認してから拡張する |

StarduinoTurboも変更前は同じPC/opcode/addressの停止。今回の個別traceはStarduinoのみ。
これらの確認待ち部分を推測で実装したり、対象外と断定して除外したりしていない。

## Core set（7ジャンル、20本）

game.iniの記載をそのまま使用し、ライセンス本文の再監査や作者名の推測はしない。
受入条件は入力なし10秒と、3秒A/5秒B/7秒Rightを各0.5秒押す10秒を同じseedで比較する。
両条件が無停止、最終画面が非空、入力あり/なしの最終画面が異なること、PNG目視を要求する。
単なる時間変化を入力反応と誤認しないため同cycleの対照実行を置く。

| title | author | license | genre | 結果 | 画面 |
| --- | --- | --- | --- | --- | --- |
| 1943 | Simon Holmes (filmote) | MIT | Arcade | 未検証（10秒条件） | 確認前（後に確認済み） |
| Bangi | Ignacio Viña (igvina) | Apache-2.0 | Action | 未検証（10秒条件） | 確認前（後に確認済み） |
| Choplifter | Simon Holmes (filmote) | BSD-3-Clause | Action | 未検証（10秒条件） | 確認前（後に確認済み） |
| Fire | Simon Holmes (filmote) and Stephane C (vampirics) | MIT | Action | 未検証（10秒条件） | 確認前（後に確認済み） |
| Helii | BHSPitMonkey | MIT | Action | 未検証（10秒条件） | 確認前（後に確認済み） |
| 1944 | Press Play On Tape (Filmote and Vampirics) | MIT | Arcade | 未検証（10秒条件） | 確認前（後に確認済み） |
| Ardu-man | Seth Robinson | MIT | Arcade | 未検証（10秒条件） | 確認前（後に確認済み） |
| Pong | Taylor Hansen (CrazyGuy108) | MIT | Arcade | 未検証（10秒条件） | 確認前（後に確認済み） |
| CastleBoy | jlauener | MIT | Platformer | 未検証（10秒条件） | 確認前（後に確認済み） |
| Nohzdyve | Daniel C (Electro L.I.B) | MIT | Platformer | 未検証（10秒条件） | 確認前（後に確認済み） |
| ARDecipher | databhor | MIT | Puzzle | 未検証（10秒条件） | 確認前（後に確認済み） |
| ArduLO | Jon Thysell | MIT | Puzzle | 未検証（10秒条件） | 確認前（後に確認済み） |
| Minesweeper | Pharap | Apache-2.0 | Puzzle | 未検証（10秒条件） | 確認前（後に確認済み） |
| Reversi | obono | MIT | Puzzle | 未検証（10秒条件） | 確認前（後に確認済み） |
| Ard-Drivin | Rem and LP | MIT | Racing | 未検証（10秒条件） | 確認前（後に確認済み） |
| Ardu-Racer | tonym128 | MIT | Racing | 未検証（10秒条件） | 確認前（後に確認済み） |
| Dark & Under | Garage Collective (Cyril Guichard (Luxregina), Simon Holmes (Filmote), Pharap) | BSD-3-Clause | RPG | 未検証（10秒条件） | 確認前（後に確認済み） |
| Rogue | BlueMax | MIT | RPG | 未検証（10秒条件） | 確認前（後に確認済み） |
| Galaxion | tako2 | MIT | Shooter | 未検証（10秒条件） | 確認前（後に確認済み） |
| Night Raid | Evan Barger | MIT | Shooter | 未検証（10秒条件） | 確認前（後に確認済み） |

## 再実行

リポジトリ直下のPowerShellから、既存fast版だけを用いる。保存先は新規ディレクトリを指定する。

```powershell
.\emu\arduboy\tools\run-games.ps1 -Mode survey -Output .work/arduboy/1487/after
.\emu\arduboy\tools\run-games.ps1 -Mode core -Output .work/arduboy/1487/core
python emu/arduboy/tools/framebuffer-png.py .work/arduboy/1487/core
```

`-Resume`は同じForthソース・runner・fast実行体・ROM hash・設定で完了したゲームを飛ばす。中断中の1本は最初から実行する。
実行結果は各`NNN.log`/`NNN-status.json`、集計は`results.json`。process exit=0だけでゲーム合格としない。
HEXは元のパスをAB-LOADへ渡し、ROMファイルや隣接EEPROMを書き換えない。
FX collection/NoIntroは今回まだ実行していない。FXの.binは対象外。ライセンス不明ROMはtitle/sourceだけを記録する。

## 残件と推奨

> 途中の記録。ここに挙げた残りは、その後すべて対応するか対象外と決めた（冒頭の「結論」）。

- 変更後の317本×3秒の完走、停止原因histogramと修正前後比較。
- 20本×10秒の対照/入力実行、入力反応とPNG目視。現在の合格数は未確定。
- SPDR、Timer4、data範囲外の追加根拠の照合。TWCR修正後のPipeBoyの長時間確認。原因を確認してから対象内の不足を修正する。
- USBホスト/実CDC接続、watchdog reset、FX flashは対象外。無操作で握り潰さない。
- FX collectionの任意調査は通常版の受入れ後とする。

推奨はForthのまま上記の逐次検証を継続し、長時間実行のcheckpointを次回調査にも使うこと。
本記録は1487完了や全ゲーム互換を宣言するものではない。

## 一次資料へのアクセスの残件

SPI mode3とTimer4 PWM COM=1の意味を実装へ反映するには、一次資料のclock/output表を確認する必要がある。
GitHubで[SSD1306 datasheetのファイル](https://github.com/libdriver/ssd1306/blob/main/datasheet/ssd1306_datasheet.pdf)を特定したが、
GitHub connectorはPDFをunsupported/too largeとして取得できず、Web取得もcache miss、PowerShellのGitHub通信も接続拒否で本文未読。
SPI/Timer4を推測で拡張せず、現状の診断を維持した。
推奨は仕様書に載っているMicrochip/AtmelとSSD1306の公式資料PDFへの読取りアクセスを許可して照合すること。

## 長時間検証の実行状態

`.work/arduboy/1487/long-run.ps1`で、まず`after-usb-twi/`へ317本×3秒を逐次実行し、
終了後に`core/`へ20本×10秒の対照/入力条件を逐次実行するジョブを開始した。
現在のphaseは`.work/arduboy/1487/long-run-state.txt`、完了した本数と結果は各`results.json`で確認する。
ジョブ開始時点では変更後3秒調査の完了本数0、coreの実行本数0。
この実行中状態を合格・作業完了と扱わない。
途中でForth/runner/fast実行体/ROMが変われば、次のゲームへ進む前に停止し、異なる条件を混ぜない。
再実行時は新しい出力先を使うか、条件が同一の場合だけ`-Resume`を使う。
自動実行後もPNGの目視・停止原因の修正・必要な再調査・本記録の最終表は残る。

## 2026-12-05 Linux での全件調査と Timer4 の対応

### 調査の条件

- 実行体：main `303171c`（1614 U8 まで）の fast 版（`-Doptimize=fast -Dfast-loop=on -Dnative-code=l1`、i7-8700K）。
- 1491〜1614 の高速化で、1943 の0.1仮想秒は 44.1秒（11/28、Windows）から 0.49秒になった。3仮想秒は14秒。
- runner は `tools/game-runner.fs` のまま。Linux 用の逐次の代わりに、`.work/arduboy/1487/run_survey.py` で1本1プロセスを6本並べて実行した（結果は決定的）。
- 条件：入力なし、48000000 cycle（3仮想秒）。

### 317本×3秒の結果（`.work/arduboy/1487/survey-3s/`）

| 結果 | 本数 |
| --- | ---: |
| 3秒分を停止なしで完走 | 304 |
| -4304 TCCR4A=42（Timer4 COM4A=01 の PWM） | 5 |
| -4304 TCCR1B=10／12（Timer1 の PWM の TOP=ICR1 が0） | 2 |
| -4304 SPSR（0x4D）の直後（SPI 転送中の端子の検査の疑い。確認前（後に確認済み）） | 2 |
| -4304 SPDR 書込み（SPCR=5C、SPI mode3） | 2 |
| -4303 data 範囲外（0x0AFF より上） | 2 |
| 合計 | 317 |

- 完走304本のうち画面が空のまま終わったのは3本。完走は入力なしで止まらないことだけを示し、遊べることの確認ではない。
- Tiny 系5本（Tiny Depth、Tiny NS-Tower、Tiny Sokoban、Tiny Asteroids、Tiny Digital Invader）は完走するが、3仮想秒に約820秒かかる（1943 の約60倍）。プロファイルでは時間の大半が Timer の同期（AB@TIMER-ADVANCE、AB@IRQ-SYNC がほぼ1命令ごと）。
- 停止したゲーム：TCCR4A は Evade 2、BiriBiriBeat、abSynth FM、Sensitive、Ardletics。TCCR1B は HP35boy、CyberHack。SPSR は TTyGO、Little Rook Chess。SPI mode3 は Starduino、Starduino Turbo。範囲外は Ardynia（cycle 11001、0x18C6 へ STS）、Arduminer（cycle 18385048、0x286F へ ST）。

### Timer4 の対応

一次資料は Microchip の ATmega16U4/32U4 datasheet（Atmel-7766J、04/2016）の PDF。2026-12-05 に利用者の許可を得て取得し、手元で文字に起こして読んだ（本文は取り込んでいない）。

- COM4A=01 かつ PWM4A（Table 15-6／15-7）：OC4A（PC7）は COM4A=10 と同じ波形、/OC4A（PC6）はその反転。ArduboyTones の大音量の出し方。channel B/D の相補出力は対象外として停止を続ける。DT4=0 だけを受け付けるので dead time はない。
- TCCR4E の ENHC4（15.6.2）：OCR4A/B/D は書いた値を読み返し、比較には右へ1bitずらした値を使う。LSB による同じ timer clock の逆側の端での一致（半 clock の遅れ）は表さない。OC4OE（PWM6）は停止を続ける。
- TCCR4B の PWM4X（15.12.2）：PWM の channel の OC4x と /OC4x を両方反転する。
- 試験：`tests/test-peripherals.fs` に PC6/PC7 の波形、COM4A=10 での PC6 の切離し、ENHC4 の比較値、channel B と OC4OE の停止、PWM4X の反転を追加。Arduboy の試験は fast 版の既定と `--no-native-code` で passed 75992706 failed 0。arduboy-long の命令数は +0.008%。
- 5本を3秒で再実行（`.work/arduboy/1487/t4-3s/`）：Evade 2、abSynth FM、Sensitive、Ardletics は完走し、音の標本は無音と異なる。BiriBiriBeat は PWM4X で止まったので PWM4X を加え、完走を確認した。

### 残り

> 途中の記録。ここに挙げた残りは、その後すべて対応するか対象外と決めた（冒頭の「結論」）。

- TCCR1B（ICR1=0 の PWM）、SPSR の直後の停止、SPI mode3、data 範囲外の各2本は、原因の確定と仕様の判断が要る。
- Tiny 系の Timer の同期の速さ。
- core set 20本の10秒の入力あり／なしの比較と PNG の目視は実施前（後に実施済み）。

## 2026-12-06 core set の受け入れ確認（Linux、10仮想秒）

- runner は `.work/arduboy/1487/run_core.py OUTDIR [JOBS]`（入力なしと入力あり：3秒A・5秒B・7秒Right を各0.5秒。run-games.ps1 の core と同じ）。実行体は `sigma-u8-native`（src は `303171c` から不変）。結果は `.work/arduboy/1487/core-10s/`。
- 20本×2回の40回すべてが停止なしで10秒を完走（reason=budget）。12本並べて約37分。
- 入力で最終画面が変わったのは18本。変わらなかったのは2本：
  - Nohzdyve：両方とも ACCEPT/REFUSE の画面（A・B・Right では先へ進まない画面と見られる）。
  - Ardu-Racer：両方ともタイトルの menu（Cont が選ばれたまま）。A が効いていないように見える。原因は未調査。
- Helii の入力ありの最終画面は大部分が黒で、白い帯だけが残る。場面の切り替えの途中か崩れかは確認前（後に確認済み）。
- **画面の向き**：AB-FRAMEBUFFER は SSD1306 の chip から見た向き（A1・C8 を仕様書どおりに適用）。Arduboy のゲームは起動時に A1・C8 を送り、実機は panel を180度回して付けているので、PNG は全部が180度回って見える。180度回すと、40枚すべてがタイトル・menu・遊んでいる画面として正しく見える。
- Tiny 以外にも遅い ROM がある：Bangi・Helii・Ardu-man・Nohzdyve・Galaxion は10秒に約15〜37分かかる。
- **利用者の決定（2026-12-06）：AB-FRAMEBUFFER は Arduboy の実機で人が見る向きの画面を返す。** `ssd1306.fs` の AB-FRAMEBUFFER は、画面の(x,y)に panel の(127−x,63−y)を置く。AB@OLED-PIXEL と GDDRAM は panel の座標のまま。仕様書 6.4、`tests/roms/display-sound.md`、`tests/test-devices.fs` の期待 index を画面の向きに直した。試験は fast 版の既定と `--no-native-code` で passed 75992706 failed 0。1943 のタイトルが正立して出ることを確かめた。`core-10s/` の raw・PNG は直す前の向き（180度回って見える）。
- 残った3本を、0.5秒ごとの画面で確かめた（`.work/arduboy/1487/timeline.py OUTDIR ROM "秒:mask,…" "秒,…"`、結果は `.work/arduboy/1487/tl/`）。3本ともエミュレータの不具合ではなく、入力の時刻とゲームの進み方による。
  - Ardu-Racer：3秒の A で Level 1 の画面へ進み、5秒の B でタイトルへ戻る。7秒の Right はタイトルの menu では効かない。
  - Nohzdyve：起動の演出（作者表示 → PLEASE WAIT … IS LOADING → 顔の絵）が約10秒続き、10秒でやっと ACCEPT/REFUSE が出る。入力はすべて演出の間だった。
  - Helii：3秒の A で始まる。A を離すとヘリが落ち、約5.5秒でぶつかる。そのあとは得点の表示が点滅する画面になる（10秒の画面は点滅の消えている時）。
- これで core set 20本の受け入れ確認は、40回すべて完走、画面はすべて正しい、入力で進まなかった3本も理由がわかった、とする。

## 2026-12-06 まだ止まる8本の原因

止まった命令の前後を `.work/arduboy/1487/avrdis.py ROM 語番地 [前] [後]`（小さな逆アセンブラ）で読んだ。

| 種類 | ROM | 原因 |
| --- | --- | --- |
| Timer1 の PWM の TOP=0 | HP35boy、CyberHack | 初期化で TCCR1B（WGM13=1）を先に書き、その数命令後に ICR1 を書く順番。HP35boy は TCCR1B=10（clock なし）の後に TCCR1A=0。CyberHack は TCCR1A=F2、TCCR1B=12（clk/8）の約6 cycle 後に ICR1=00FF。TOP=0 の時間は数 cycle だけ。今は TOP=0 の PWM の設定を書いた時点で停止する |
| OLED の command 2E | TTyGO、Little Rook Chess | SPI の転送の完了時に、SSD1306 が command 2E（Deactivate scroll）で停止（`ARDUBOY OLED byte=46`）。仕様 6.4 は scroll 26..2F を停止としている。SPSR の待ちループは、転送の完了がそこで起きるだけ |
| SPI mode3 | Starduino、Starduino Turbo | SPCR=5C（CPOL=1、CPHA=1）で SPDR を書いて停止。仕様 6.2 は OLED に mode0 だけを受理 |
| data 範囲外 | Ardynia、Arduminer | Ardynia：`sts 0x18C6,r28`（r28=FF）。番地が命令に埋め込まれた定数で、ゲームの不具合。Arduminer：`ldd r24,Z+0`、Z=0x08C7＋（32bit 値 mod 20000）。0x08C7 から2万バイトの範囲を読むので、SRAM の外（0x286F）を読む。どちらも実機でどうなるかは datasheet に書かれていない |
- **利用者の決定（2026-12-06）：PWM の TOP=0 で停止せず、TOP が0でなくなるまで timer を止める。** `generate-peripherals.py` に AB@TIMER-FROZEN?（PWM かつ TOP=0）を足し、AB@TIMER-DIV がそのとき0（clock なしと同じ）を返す。TOP=0 を停止にしていた2か所の検査（ICR/OCR の low の書込み、制御 register の書込み）を外した。試験 AB@TEST-BAD-ZERO-TOP を、HP35boy・CyberHack の順番で書いて数えないこと、ICR1 を書くと数え、0に戻すとそこで止まることを確かめる AB@TEST-ZERO-TOP に置き換えた。passed 75992713 failed 0（既定・`--no-native-code`）。
  - HP35boy は3秒を完走し、電卓の画面が出る。
  - CyberHack は先へ進み、cycle 440207 の TIMSK1=21（ICIE1・TOIE1）で停止（仕様 6.2 は capture の有効化を停止としている）。WGM1=1010（phase correct、TOP=ICR1）。datasheet の TIFR1 の ICF1 の説明では、ICR1 を TOP に使う動作では counter が TOP に達した時に ICF1 が立つ。CyberHack は TIMER1_CAPT の処理（0x2C1D）を持ち、これを周期の割込みとして使っていると見られる。
- **利用者の決定（2026-12-06）：ICR を TOP に使う WGM でだけ Timer1/3 の CAPT を受け付け、counter が TOP に達した時に ICF を立てる。** 根拠は ATmega16U4/32U4 datasheet（Atmel-7766J、04/2016。利用者の許可を得て取り直した）の TIFRn の ICFn の説明「ICRn が TOP のとき、counter が TOP に達すると ICFn が立つ」と、CTC・fast PWM・phase correct・phase and frequency correct の各節。
  - 割込みの source を18→20に増やし（18＝Timer1 CAPT、vector 0020。19＝Timer3 CAPT、vector 003E）、AB@CPU-PENDING で vector の順を保つ（`generate-cpu.py`）。`state.fs`、`generate-peripherals.py`（TIFR/TIMSK の bit5、TOP での ICF、CTC で TOP に止まる距離、ほかの WGM での停止）。
  - 検査 snapshot を version 2 にした（flags・masks が20個、189038 byte）。`docs/STATE_FORMAT.md` の offset を直した。
  - 試験：AB@TEST-CAPTURE-TOP を追加。1485 の独立 oracle（`generate-peripheral-tests.py`）に ICF を足し、WGM 8/10/12/14 の期待値が +32。pending の順の試験、snapshot の版・大きさの試験を直した。passed 75992758 failed 0（既定・`--no-native-code`）。
  - CyberHack は3秒を完走し、起動画面（PRESS PLAY ON TAPE）が出る。約200万 cycle の間に CAPT の vector へ480回入り、間隔は約4060 cycle（phase correct、ICR1=FF、clk/8 の周期 4080 cycle）。
  - 速さ：arduboy-long（`.work/arduboy/1609/long.fs`、1943 を400万 cycle）を、今日の timer の変更の前（`511ffc5` の emu）と比べた。PC と GDDRAM の hash は同じ。この Linux の機械は perf が使えない（perf_event_paranoid=4）ので時間で比べ、5回ずつの中央値は 1.277秒→1.281秒（+0.35%、ばらつきの範囲）。
- **利用者の決定（2026-12-06）：SSD1306 の command 2E（Deactivate scroll）を受け付け、何もしない。** 根拠は SSD1306 datasheet（Solomon Systech、Rev 1.5、Aug 2010。GitHub の libdriver/ssd1306 の PDF を利用者の許可を得て取得）の 9章の scroll の表と 10.2.3：引数のない1バイトの command で、26h/27h/29h/2Ah で設定した scroll を止める。scroll を始める command（26/27/29/2A/2F）と A3 は今までどおり停止する。`ssd1306.fs`、仕様 6.4、`tests/test-devices.fs`（2E の後の byte が command として読まれること、2F の停止）。passed 75992761 failed 0（既定・`--no-native-code`）。TTyGO と Little Rook Chess は3秒を完走し、起動画面と menu が出る。
- **利用者の決定（2026-12-06）：OLED への SPI 転送で mode3（CPOL=1、CPHA=1、MSB first）も受け付ける。** 根拠：SSD1306 datasheet（Rev 1.5）8.1.3「SDIN は SCLK の立ち上がりごとに D7..D0 の順で 8bit の shift register へ入る」、ATmega16U4/32U4 datasheet Table 17-2：mode0 は立ち上がり（leading）で標本化、mode3 は立ち下がり（leading）で setup し立ち上がり（trailing）で標本化。どちらも SSD1306 が読む立ち上がりで同じ bit が届く。mode1/2 と LSB first は今までどおり停止。`generate-peripherals.py`→`spi.fs` の AB@SPI-CHECK（SPCR の DORD|MSTR|CPOL|CPHA が 16 か 28）、仕様 6.2、試験（`test-devices.fs` の mode3 転送、`test-peripherals.fs` の mode1/mode2 停止）。passed 75992766 failed 0（既定・`--no-native-code`）。
  - Starduino と Starduino Turbo は10秒を完走（3秒A・6秒Right）。title から A で game が始まり、score が増える（`.work/arduboy/1487/tl/Starduino*`）。
  - 速さ：arduboy-long の5回の中央値は変更前後とも 1.27秒、PC と GDDRAM の hash は同じ。

## 2026-12-06 codex のレビュー（6ブロック）

利用者の指示で、Claude が実装したブロックごとに codex（`codex exec -s read-only`）へレビューを頼む。依頼文と結果は `.work/arduboy/1487/review/`（`*-prompt.md`、`*-result.md`）。今日の5つと前回の Timer4（`f2ac93b`）を頼んだ。画面の向きと 2E は重要な指摘なし。

指摘を確かめ、仕様の判断が要らないものを直した：
- CAPT：`test-cpu.fs` の全 vector の試験が 18 source のままだった → 20。`test-peripherals.fs` の比較用 snapshot が flags/masks を 18 cell しか見ていなかった → 20。仕様 9 と STATE_FORMAT の tag10 の必要容量が 189034 のままだった → 189038。
- TOP=0：Timer4 の PLL（1 CPU cycle に複数 tick）で、buffer から TOP=0 を受けた後も同じ呼び出しの残りの tick を数え、比較の flag を立てていた → 受けた時点で残りを捨てる。制御の書き込みで TOP=0 に入ると AB@TIMER-ENDPOINTS が OCR=TOP と見て出力を変えていた → TOP=0 では何もしない（仕様 6.1「flag・出力・IRQ も起こさない」どおり）。
- 2E：引数の位置の 2E（`81 2E`）が引数として読まれる試験を追加。
- 試験：passed 75992841 failed 0（既定・`--no-native-code`）。直す前の timers.fs では新しい試験が失敗する（出力 latch 1、PLL では OCF4A が立ち TCNT4=0）。速さ：arduboy-long の中央値 1.27秒→1.28秒（ばらつきの範囲）、PC と hash は同じ。

仕様の判断が要るので残したもの：
- TOP=0（`49a0cce`）：OCR を TOP にする PWM（Timer1/3 の WGM 15 など、Timer0 の WGM 5/7、Timer4 の OCR4C）では、OCR の書き込みが buffer に入り TOP/BOTTOM で移る。凍結中は TOP/BOTTOM に来ないので抜けられない。
- Timer4（`f2ac93b`）：ENHC4 を切り替えても、今の比較値を計算し直さない。PC6 で OC3A と /OC4A が両方有効な時に出力を OR している（datasheet の優先の確認が要る）。
- SPI mode3（`6cc5a95`）：転送中の SPCR の書き換え（mode や分周の変更）を検査していない（以前からの漏れ）。
- `632b461` の codex のレビュー（`review/fix1-result.md`）：新たな重要な指摘なし。
- **利用者の決定（2026-12-06）：TOP=0 で止まっている間の OCR の書き込みは、buffer を待たずにすぐ移す。** TOP=0 では counter が常に TOP かつ BOTTOM にあるので、実機でも次の timer clock で移るはず。これで OCR を TOP にする mode（Timer1/3 の WGM 15 など、Timer0 の WGM 5/7、Timer4 の OCR4C）も抜けられる。`AB@TIMER-THAW`（生成器→`timers.fs`）、仕様 6.1、試験（Timer1 WGM15、Timer0 WGM7、Timer4 fast PWM の OCR4C）。passed 75992847 failed 0（既定・`--no-native-code`）。直す前の timers.fs では新しい試験が失敗する（TCNT1 が 0 のまま）。arduboy-long の中央値は前後とも 1.28秒、PC と hash は同じ。
  - codex のレビュー（`review/thaw-result.md`）：抜けた直後に端の出力（OCR=TOP の 100% duty など）を更新していなかった。AB@TIMER-THAW で buffer の後に AB@TIMER-ENDPOINTS を呼ぶよう直し、COM1A=2・OCR1A=TOP・clock なしで出力 latch が 1 になる試験を足した。passed 75992848 failed 0（既定・`--no-native-code`）。直す前では失敗する。
- `c29d488` の codex のレビュー（`review/thaw2-result.md`）：重要な指摘なし。
- **利用者の決定（2026-12-06）：Timer4 の ENHC4 を切り替えたら、使用中の比較値をすぐ作り直す（codex の指摘、datasheet 15.6.2）。** buffer に待ちのない channel は最後に書いた値から作り直す。待ちのある channel は、ENHC4 を 1 にした時に使用中の値を右へ1bitずらす。待ちのある channel がある時に ENHC4 を 0 にすると、使用中の値の LSB が残っていないので -4304 で止める。`AB@TIMER-REENHANCE` と AB@TIMER-CHECK（生成器→`timers.fs`）、仕様 6.1、試験 `AB@TEST-T4-ENHC4-SWITCH`。passed 75992858 failed 0（既定・`--no-native-code`）。直す前の timers.fs では失敗する（比較値 9 のまま）。
  - codex のレビュー（`review/enhc4-result.md`）：実装の不具合なし。試験が clock を進めず、本当の buffer 転送も通らないとの指摘で、試験を足した。clock を進めて比較値が counter を飛び越える場合（OCF4A は次の周回で立つ）、ENHC4=1 の再書き込みで二重にずれないこと、TOP での転送（待ちの 16 が 8 で入る）、OCR4C だけが待ちの時は ENHC4=0 を受け付けること。passed 75992866 failed 0（既定・`--no-native-code`）。
  - 2回目の codex のレビュー（`review/enhc4b-result.md`）：不具合なし。TOP での転送の時点（19 tick では 4、20 tick の TOP で 8）、次の周回で 8 に一致、ENHC4=0 で 4→9 になり同じ周回の 9 で一致、比較値が TOP になった時に出力がすぐ変わること（OCR4A=41→20、OC4A が High）の試験を足した。passed 75992876 failed 0（既定・`--no-native-code`）。
  - 3回目の codex の確認（`review/enhc4c-result.md`）：比較値が 0 になる時の出力の試験だけ足りないとの指摘で追加（OCR4A=1→0、BOTTOM から High の OC4A がすぐ Low）。passed 75992879 failed 0（既定・`--no-native-code`）。
- `4142933` までの ENHC4 の codex の確認（`review/enhc4c-result.md`）の指摘は、同じ commit で対応済み。
- **利用者の決定（2026-12-06）：PC6 で Timer3 の OC3A（COM3A≠0）と Timer4 の /OC4A（COM4A=01 の PWM）を同時に有効にする書き込みは -4304 で止める（codex の指摘）。** datasheet（Atmel-7766J 04/2016）の Table 10-7 は、PC6 の PVOV に OC3A だけを挙げ、/OC4A は出てこない（ATmega32U4 にない外部メモリの SRE/XMM の式が残っていて、ほかの品種の表を写したものに見える）。10.3.2 の本文も、両方の時の動きを書いていない。PB7 の OC1C と OC0A（16章の modulator）と違い、定めがない。AB@TIMER-CHECK（生成器→`timers.fs`）、仕様 6.1、試験 `AB@TEST-PC6-SHARED`（どちらの順に書いても止まる。片方ずつと、COM4A=10 と OC3A の組み合わせは受け付ける）。passed 75992883 failed 0（既定・`--no-native-code`）。
  - 影響の確認：/OC4A を使えるのは Timer4 の相補出力を使うゲームだけで、3秒の調査でそれに当たったのは5本（相補出力の対応の前に止まっていた）。BiriBiriBeat、Evade 2、abSynth FM、Sensitive、Ardletics を3秒流し、5本とも完走（`.work/arduboy/1487/pc6-3s/`）。
  - codex のレビュー（`review/pc6-result.md`）：(1) TCCR4C の bit7..4（COM4A1S/0S、COM4B1S/0S）は datasheet 15.12.3 で「COM4A/COM4B の shadow bits」・R/W とあるが、今の実装は黙って捨てる（前からの漏れ）。shadow bits を書いた時に TCCR4A が変わるのかは datasheet に書かれていないので、利用者の判断を待つ。(2) 拒否した書き込みが残らないこと、override が戻ること、DDRC6 によらないことの試験を足した。passed 75992890 failed 0（既定・`--no-native-code`）。
- `a1533e7` の codex の確認（`review/pc6b-result.md`）：重要な指摘なし。
- **利用者の決定（2026-12-06）：TCCR4C の bit7..4（COM4A1S/0S・COM4B1S/0S）は、TCCR4A の今の COM4A/COM4B と同じ値の書き込みだけ受け付け、違えば -4304 で止める。読むと TCCR4A の COM4A/COM4B を返す（codex の指摘）。** datasheet 15.12.3 は「shadow bits」・R/W とだけ書き、書いた時に TCCR4A が変わるかを書いていない。同じ値ならどちらの解釈でも結果は同じ。今までは黙って捨てていたので、TCCR4C 経由で PC6 の停止を通り抜けられた。AB@TIMER-CHECK と AB@TIMER-READ（生成器→`timers.fs`）、仕様 6.1、試験 `AB@TEST-T4-SHADOW`。既存の FOC の試験は COM4A=01 のまま shadow を 0 で書いていたので、shadow に 64 を足した。passed 75992898 failed 0（既定・`--no-native-code`）。Timer4 を使う5本は3秒を完走（`.work/arduboy/1487/shadow-3s/`）。arduboy-long の中央値 1.27秒→1.28秒（ばらつきの範囲）、PC と hash は同じ。
  - codex のレビュー（`review/shadow-result.md`）：不具合なし。COM4B の場合（TCCR4A=32 で 32 は受理、0 は停止、読むと 32）と、停止の後に override が戻ることの試験を足した。passed 75992903 failed 0（既定・`--no-native-code`）。
- `9bed074` の後、shadow の codex の確認の指摘には同じ commit で対応済み。
- **利用者の決定（2026-12-06）：転送の途中（SPIF が立つ前）の SPCR の書き込みで、SPIE 以外のビット（SPE/DORD/MSTR/CPOL/CPHA/SPR）を変えるものは -4304 で止める（codex の指摘）。** datasheet に定めがないため。SPIE だけの変更と同じ値の書き込みは受け付ける。AB@SPI-CHECK（生成器→`spi.fs`）、仕様 6.2、試験（mode・分周・SPE・DORD・MSTR の停止、SPIE の受付と割り込み、完了の直前と直後の境界）。passed 75992918 failed 0（既定・`--no-native-code`）。
  - codex のレビュー（`review/spcr-result.md`）：不具合なし。境界と SPIE の割り込みの試験を足した。SPSR の SPI2X の途中の変更も速さを変えるが、今回の決定は SPCR だけなので、次の判断として残す。
  - 影響の確認：core set と SPCR を2か所以上で書く ROM の156本を3秒（`.work/arduboy/1487/spcr-3s/`、時間切れの49本は単独で `spcr-3s-rerun/`）。新しい検査で止まったものは0本。止まったのは Arduminer（既知の data 範囲外、-4303）だけ。
- **利用者の決定（2026-12-06）：転送の途中の SPSR の書き込みで SPI2X を変えるものも -4304 で止める。** 同じ値の書き込みと、SPIF の後の変更は受け付ける。AB@SPI-CHECK（生成器→`spi.fs`）、仕様 6.2、試験（両方向の停止、同じ値、SPIF の後、完了の直前と直後の境界）。passed 75992925 failed 0（既定・`--no-native-code`）。
  - codex のレビュー（`review/spi2x-result.md`）：不具合なし。境界の試験を足した。新しい指摘（転送中に DDRB で SCK/MOSI を入力にしても配送する）は tque 1667 として残す。
  - 影響の確認：SPSR を2か所以上で書く46本を3秒（`.work/arduboy/1487/spi2x-3s/`）。新しい検査で止まったものは0本。止まったのは Arduminer（既知の -4303）だけ。SPSR を1か所だけで書く270本は、普通は起動時に1回書くだけなので流していない。
- tque：利用者の指示で 1487 の進み具合を auto にし、子タスク 1658〜1670 を作った。1658〜1665 は完了。
- **利用者の決定（2026-12-06、tque 1667）：SPI の転送を始める時（SPE=1、PRSPI=0 の SPDR の書き込み）に SCK（PB1）か MOSI（PB2）が DDRB で出力でなければ -4304 で止める。転送の途中に DDRB でどちらかを入力にする書き込みも止める（codex の指摘、datasheet Table 17-1：master の SCK/MOSI の向きは User Defined）。** 転送していない時の DDRB の書き込みは変わらない。AB@SPI-CHECK（生成器→`spi.fs`）、AB@GPIO-CHECK（`gpio.fs`、手書き）、仕様 6.2、試験 `AB@TEST-SPI-DIRECTION`。
  - 既存の試験は SPI の前に DDRB=6 を置いた。周辺だけの試験（AB@IRQ-CONNECT の reset）は音の状態を戻さないため、本物の GPIO の書き込みで -4300（時計の逆行）になった。そこで生の書き込み（AB@BUS-RAW!）を使い、AB@TEST-PERIPHERAL-RESET で AB@SOUND-RESET も呼ぶ。`run.fs` は group のエラーの時に試験名も出す。
  - codex のレビュー（`review/ddrb-result.md`）：不具合なし。MOSI だけを入力にする場合、完了の直前と直後の境界、PRSPI の場合の試験を足した。passed 75992940 failed 0（既定・`--no-native-code`）。arduboy-long の中央値 1.27秒→1.28秒、PC と hash は同じ。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/ddrb-3s/`）で、315本が完走。新しい検査で止まったものは0本。止まったのは Arduminer と Ardynia（既知の data 範囲外、-4303）だけ。
- **利用者の決定（2026-12-07、tque 1668）：data 範囲外（0x0AFF より上）へのアクセスは、今までどおり -4303 で止める。Ardynia と Arduminer は「ゲームがメモリの範囲外にアクセスするため対象外」とする。** 範囲外の書き込みを捨てて読み出しに 0 を返す案は、実機と同じという根拠が datasheet になく、ほかの不具合も見つけにくくなるので採らない。コードの変更はない。
- **tque 1669：遅いゲームの原因と対策（2026-12-07）。** Tiny 系だけでなく、Bangi、Blocks、Galaxion なども遅かった。原因は、Timer1 か Timer3 が CTC・TOP=0・分周なし・COM=0・割り込み無効のまま動いていること。毎 cycle 一致の予定が入り、すでに立っている flag を立て直すだけの同期を繰り返していた。tick で何も変わらない間は予定を入れないようにした（`AB@TIMER-QUIET?`、生成器→`timers.fs`、仕様 6.1）。割り込みの受付は無効な source の flag を消さず、timer の register の書き込みは必ず予定を作り直すので、抜け漏れはない。
  - 効果：4,000,000 cycle で Tiny Depth 74.9秒→1.0秒、Tiny NS-Tower 75.0秒→0.9秒、Galaxion 44.8秒→1.4秒。19本（この原因で遅かった14本と、そうでない5本）で、結果の行と snapshot（189038 byte）の hash が変更前と全部同じ（`.work/arduboy/1487/quiet-before.txt`、`quiet-after.txt`）。
  - 試験：`AB@TEST-TIMER-QUIET`。passed 75992991 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は前 1.28秒、後 1.28〜1.29秒、PC と hash は同じ。
  - `preflight.fs` は 1487 で足した word の名前が抜けていたので、`tools/preflight.py` で作り直した。
  - codex のレビュー（`review/quiet-result.md`）：不具合なし。TCNT を書いた後の1 tick の抑制と、CPU の本当の割り込み受付の試験を足した。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/quiet-3s/`）で、結果の行と画面が前回（`ddrb-3s/`）と全部同じ。全体は17分で終わり、一番長いものは 1827秒→103秒（12本並列）。
- **利用者の決定（2026-12-07、tque 1671）：Timer0/1/3 の CTC・fast PWM で counter が TOP を超えている時は、最大値まで数えてから0に戻す（1669 の codex のレビューで見つかった、以前からの不具合）。** 今までは次の tick で0に戻していた。datasheet 13.6.2・14.8.2（CTC、MAX からの wrap で TOV）、14.8.3（fast PWM、TOV は TOP に達した時だけ）。途中の OCR とは一致する。`AB@TIMER-LIMIT`（生成器→`timers.fs`）、仕様 6.1。Timer4 と両方向 PWM は datasheet に定めがなく、変えていない。
  - 試験：1 tick ずつ数える独立の oracle（`AB@TEST-ABOVE-*`、16 mode×22時点）と、TOP を下げる `AB@TEST-TIMER-LOWER`。直す前の timers.fs では17件とも失敗する。
  - codex のレビュー（`review/above-result.md`）：TOP を超えている間に、別の channel の一致をきっかけに OCR=TOP の定常出力が出ていた。`AB@TIMER-ENDPOINTS` を、TOP を超えている間は何もしないように直した。2回目（`review/above2-result.md`）は不具合なし。Timer0 の buffer 転送の時の出力の試験を足した。
  - passed 75994072 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は前後とも 1.29秒、PC と hash は同じ。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/above-3s/`）で、止まるのは既知の2本だけ。`quiet-3s/` と比べて40本で3秒後の状態が変わり、うち11本は画面も違う。40本とも、起動時の PWM の TCNT が残ったまま TOP=0 の CTC に切り替えるなど、TOP を超える場面を通っていた（`above-trace.txt`）。画面を見比べた4本（Fanboat、Quadrastic、Evade、Bangi）は、場面は同じで進み具合が違う。
  - 割り込みのずれは約50µs なのに進み具合が大きく違う理由を調べ、以前からの別の不具合を見つけた（tque 1672）。Quadrastic の `delay(2000)` が、直す前は54ms、後は410ms で終わる。fast PWM の TOV を TOP に達した時に立てているので、TCNT0=255 の間に Timer0 の割り込みが走り、Arduino の `micros()` が逆戻りして `delay()` が早く終わる。datasheet Figure 13-8・13-9・14-12・14-13 では、TOV は TOP から BOTTOM に移る時に立つ。試しに TOV を0に戻る時に移すと、`delay(27)` の呼び出しは約30ms ごとに揃った。図では OCF・ICF も一致の次の tick で立つ（Figure 13-10・13-11・14-12）。
- **利用者の決定（2026-12-07、tque 1672）：Timer0/1/3 の fast PWM の TOV を、TOP に達した時ではなく、TOP から0へ移る tick で立てる（datasheet Figure 13-8・13-9・14-12・14-13）。** 今までは Arduino の `micros()` が TCNT0=255 の間に逆戻りし、`delay()` が早く終わっていた。TOP を逃して MAX から0に戻る時は立てない。生成器→`timers.fs`、仕様 6.1、両方の oracle。古い時点を固定していた試験3つは図に合わせて直した。
  - 効果：Quadrastic の `delay(2000)` は 2000.011ms、`delay(27)` は 27.004〜27.015ms、`delay(750)` は 750.010ms（直す前は `delay(2000)` が54ms や410ms）。
  - 試験：`AB@TEST-FAST-OVF-EDGE`、`AB@TEST-MICROS`、AVR の命令で本当の Timer0 の割り込みを走らせる `AB@TEST-MICROS-IRQ`。passed 76069129 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は 1.29秒で変わらない。割り込みの時刻が変わったので、BENCH-STATE の基準は `4729 583833198 189038 2130493700` になった。
  - codex のレビュー（`review/tov-result.md`）：(1) 本当の割り込みの試験がない → 足した。(2) Timer1/3 で TCNT=TOP の間に ICR を書き換えると、次の tick で新しい TOP と比べ直す（以前からの動き）。OCF・ICF の時点と一緒に判断する。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/tov-3s/`）で、止まるのは既知の2本だけ。待ち時間が変わったので、234本で3秒後の状態が、89本で画面が変わった。Arduminer は約1.15秒ではなく約2.34秒（cycle 37425643、番地 0x4FA3）で止まる。
- **利用者の決定（2026-12-07、tque 1673）：Timer0/1/3 の OCF と、ICR を TOP に使う時の ICF を、一致した時ではなく次の timer clock で立てる（datasheet 13.4・14.6、Figure 13-10・13-11・14-10〜14-13）。** 今までは一致と同時だったので、分周8以上では TCNT が TOP のうちに割り込みが走り、その中で TOP を下げると 1671 の「最大値まで数える」動きに入った。一致を cell 15（Timer0/1/3 では空いていた）に残し、次の tick で立てる。`AB@TIMER-DELIVER`、`AB@TIMER-RELATCH`（生成器→`timers.fs`）、仕様 6.1。出力（OCnx）の時点と Timer4 は変えていない。
  - 試験：両方の oracle を直し、最初の34 tick を1つずつ見る `AB@TEST-EDGES-*`（24 mode）と `AB@TEST-FLAG-TICK` を足した。一致と同時に flag が立つ前提や、OCR=0 のまま最初の flag を見ていた既存の試験は、datasheet に合わせて期待値か設定を直した。passed 76070902 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は 1.29秒で変わらない。BENCH-STATE の基準は `4729 583833198 189038 1023269999` になった。
  - codex のレビュー（`review/ocf-result.md`〜`ocf5-result.md`、5回）：TOP=0 で止まる時の flag の時点、mode の変更と TOP=0 から抜けた時の比べ直し、TCNT の書き込みが flag を2回ぶん止めていたこと、リセット直後の一致を直した。5回目は不具合なし。
  - 残した指摘：Timer0 の fast PWM と、TOP で buffer を移す両方向 PWM は、TCNT が TOP に達した時に buffer を移す。図ではその次の timer clock なので、TOP にいる間に書いた OCR の反映が1周期遅れる（以前からの動き）。次の判断とする。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/ocf5-3s/`）で、止まるのは既知の2本だけ。`tov-3s/` と比べて、3秒後の画面は317本とも同じ。結果の行（PC や cycle など）は27本で変わった。
- **利用者の決定（2026-12-07、tque 1674）：Timer0/1/3 の PWM の OCR の buffer を、TOP（WGM 8・9 は BOTTOM）に達した時ではなく、そこを離れる tick で移す（datasheet Figure 14-12・14-13、1673 の codex のレビューの指摘）。** 今までは Timer0 の fast PWM と両方向 PWM で1 tick 早く、TOP にいる間に書いた値の反映が1周期遅れていた。Timer1/3 の fast PWM は以前から0に戻る tick で移していた。生成器→`timers.fs`（両方向 PWM は cell 16 で待つ）、仕様 6.1。Timer4 は変えていない。
  - 試験：任意の tick で OCR を書く独立の模型 `AB@TEST-BUFFERED-*`（14 mode×400 tick、TCNT・TIFR・使用中の OCR を毎 tick 照合）、一括と1 cycle ずつの比較 `AB@TEST-CATCH-DUAL`。古い時点を前提にした試験4つは図に合わせて直した。passed 76098171 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は 1.29〜1.30秒、BENCH-STATE は同じ。
  - 模型で見つけた以前からの不具合：両方向 PWM で TOP が下がり、それより上から下る間、新しい TOP より大きい OCR との一致を見落としていた。`AB@TIMER-DIST` で直した（Timer0/1/3）。
  - codex のレビュー（`review/buf-result.md`、`buf2-result.md`）：TOP・BOTTOM で TCNT に同じ値を書き戻すと転送が消えていたので直した。2回目は不具合なし。一括進行の試験を足した。
  - 残り：両方向 PWM の TOV は、BOTTOM に達した時に立てている。Figure 14-12 の説明（TOV を BOTTOM で立てる mode も同じ読み替え）では、その次の timer clock。次の判断とする。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/buf-3s/`）で、止まるのは既知の2本だけ。結果の行と画面は `ocf5-3s/` と全部同じ。
- **利用者の決定（2026-12-07、tque 1675）：Timer0/1/3 の両方向 PWM の TOV を、BOTTOM に達した時ではなく、BOTTOM を離れる tick で立てる（datasheet Figure 14-12 の説明）。** cell 15 の bit 4 に残し、次の tick で `AB@TIMER-DELIVER` が立てる（生成器→`timers.fs`）、仕様 6.1。BOTTOM で TCNT に同じ 0 を書けば残り、違う値を書くか両方向 PWM でない mode に変えると消える（1674 の転送と同じ）。Timer4 は変えていない。
  - 試験：両方の oracle と既存の1つを図に合わせ、`AB@TEST-DUAL-TOV` を足した。passed 76098264 failed 0（既定・`--no-native-code`）。arduboy-long の中央値は 1.29秒、BENCH-STATE は同じ（どちらも次の ICR の修正の前に測った）。
  - codex のレビュー（`review/dtov-result.md`、`dtov2-result.md`）：ICR に 0 を書いて TOP=0 で止める時に、待っている flag が残っていたので直した。2回目は不具合なし。
  - 影響の確認：全317本×3秒（`.work/arduboy/1487/dtov-3s/`）で、止まるのは既知の2本だけ。`buf-3s/` と比べて、結果の行は2本（MUGICGEN POCKET、Petitseq）、画面は1本（MUGICGEN POCKET）で変わった。
  - MUGICGEN POCKET は起動のロゴから進まなくなった。16個の音を乱数で変え、1つも変わらなければやり直すループ（word 3335〜3394）で、16個全部が対象外の値だと抜けられない。乱数の種（`AB-SEED!` 6〜35）を変えると、直す前の版でも30のうち6、後の版で3が同じ所で止まる。ゲームの不具合で、時点の変更で既定の種がその並びに当たった。
- **利用者の決定（2026-12-07、tque 1676・1677）：Timer4 の counter が OCR4C を超えた時の扱い（次の tick で0に戻す）と、Timer0/1/3 の出力 OCnx が一致と同時に変わることは、今のまま変えない。** 前者は datasheet に定めがない。後者はずれが1 timer clock だけで、ゲームへの影響はほとんどない見込み。

## 2026-12-07 FX collection と NoIntro の確認（tque 1670）

- 対象：`arduboy-fx-collection` の .hex 233本と `NoIntroArduboy` の zip 532本。flash の中身で重複を除き（`.work/arduboy/1487/tools1670/collect.py`）、ArduboyCollection と同じ351本と、互いに同じ4本を省いた **410本**（FX collection 225、NoIntro 185）を3秒ずつ流した（`run_survey_1670.py`、`new-3s/`、実装は `264007a`）。FX のデータは使わない。
- **FX collection の225本は、HEX の EOF record がない。** 今の loader は仕様（EOF は必ず1個）どおり -4301 で断る。確認では、手元の写しにだけ EOF record を足した。1678 で、注意を出して受け付けるようにした（下）。
- 結果：406本が3秒を完走、4本が停止。
  - Arduminer、Ardynia（FX collection）：既知の data 範囲外（-4303、1668 で対象外）。
  - Launcher（FX collection）：SPMCSR への書き込み（-4304）。flash の自己書き換えは対象外。
  - ArduGolf (FX Only)（NoIntro）：SPI の転送中に PORTD の OLED の端子を変える（-4304）。FX 専用なので対象外。
- 完走したが画面が真っ黒の6本（10秒でも同じ）：
  - Prince of Arabia (v1.0・v1.1・v1.2)、Shadows and Eternity（NoIntro）：FX 専用で、データがない。Shadows and Eternity は3秒より後の cycle 65316756 で -4303 になる。
  - Chrome Dino (World)（NoIntro）：PD6 を RESET、PD7 を CS として使う。製品版（CS=PD6、RESET=PD7）と逆の配線用で、対象外（別配線）。ほかの Chrome Dino は動く。
  - 1nvader (v1.0)（NoIntro）：PD6 を入力のまま、PD7（RESET）を low の出力にする。別の配線用で、対象外。(v1.0) (Alt) と (v1.1) は動く。
- 完走した残りの400本の画面を一覧で目視し、崩れて見えるものはなかった（題名、起動のロゴ、遊んでいる画面）。入力ありでは動かしていない。

## 2026-12-07 EOF record のない HEX（tque 1678）

- **利用者の決定（2026-12-07）：EOF record のない HEX も、ほかの検査をすべて通れば読み込み、注意を1行出す。** `loader.fs` の `AB@LOAD-WARN`、仕様 7.1。途中で切れた行、data のないファイル、EOF の後の行、2つの EOF は今までどおり -4301 で断る。行の切れ目で途切れたファイルは見分けられない（注意だけで読み込む）。
- 試験：`no-eof.hex`（読める）、`bad-no-eof-cut.hex`・`bad-no-eof-empty.hex`（断る）、出力の `AB@TEST-HEX-WARNING`。passed 76098279 failed 0（既定・`--no-native-code`）。
- FX collection の225本をそのまま読み込み、160,000 cycle の結果の行が、EOF を足した写しと全部同じ。注意は1本に1行。
- codex のレビュー（`review/eof-result.md`）：実装の不具合なし。注意の出力を見る試験がないとの指摘で足した。

## 2026-12-07 core set の最終確認（tque 1679）

- 条件は 2026-12-06 と同じ（20本、10秒、入力なしと、3秒A・5秒B・7秒Right）。実装は `2b0ea58`（1678 の loader の変更の前。20本とも EOF があり、影響しない）。runner は `.work/arduboy/1487/run_core_wt.py`、結果は `core-final/`。
- 40回すべてが停止なしで10秒を完走。12本並べて約8分（2026-12-06 は約37分）。画面は40枚とも正しく見える。
- 入力で最終画面が変わらなかったのは Nohzdyve と Ardu-Racer で、2026-12-06 と同じ。理由も確認済み（演出の途中、B でタイトルへ戻る）。
