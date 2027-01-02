# 1485：Timer0/1/3/4、IRQ、PLL、ADC、SPI、EEPROM

[English](IMPLEMENTATION-1485.md) · 日本語 · [目次](../README.ja.md)

実装・検査日：2026-11-28。リポジトリ直下のPowerShellから既存実行体を使用。
実行処理はすべてARDUBOY語彙内のForth。Sigma本体・Zigは変更せず、再ビルド、Git操作、
速度測定、外部ROM取得、他リポジトリ参照、Web/GitHub参照は行っていない。
今回の数値・register・vectorの根拠は同梱SPECIFICATION.mdであり、外部headerの取込みはない。

## ファイル

| ファイル | 内容 |
| --- | --- |
| `peripherals/timers.fs` | 4タイマ、全指定WGM、分周、方向、OCR/TOP buffer、FOC、COM出力、W1C、16/10bit latch、PRR |
| `peripherals/irq.fs` | 最短イベントで分割する時刻同期、次イベント、reset、IRQ受付通知、GTCCRと限定共通register |
| `peripherals/pll-adc.fs` | PLL即lock、Timer4時計比、ADC即完了、ADIF/ADIE、ADCL/H latch、xorshift seed |
| `peripherals/spi.fs` | 8×分周の完了期限、WCOL、read-clear、PRSPI停止、CS/DC保持、配送hook、転送記録 |
| `peripherals/eeprom.fs` | 4cycle未満の許可窓、busy、3mode、開始時latch、CPU追加cycle、ready level、dirty |
| `state.fs` / `bus.fs` | IRQ受付hook、EEPROM公開書込みで同値の場合dirtyを増やさない処理 |
| `arduboy.fs` | 周辺include、reset接続、AB-SEED!の32bit非0検査・乱数初期化 |
| `cpu.fs` / `tools/generate-cpu.py` | IRQのflag clear直後にsourceを受付hookへ通知する処理 |
| `preflight.fs` / `tools/preflight.py` | peripheralファイルを含め全公開・予約定義を衝突検査 |
| `tools/generate-peripherals.py` | 周辺Forthのliteral templateと生成処理。実行時Python依存なし |
| `tools/generate-peripheral-tests.py` / `tests/test-timer-oracle.fs` | 独立した1tickモデルから全WGMの期待count/flagを生成 |
| `tests/test-peripherals.fs` / `tests/run.fs` | 自作命令列、境界・IRQ・buffer・全状態一致検査と既存検査への追加 |
| `tests/roms/peripherals.md` | 手組みwordの符号化、時刻・flag・乱数の独立計算 |
| `docs/SPECIFICATION.md` | GTCCR分周resetの対象が未指定だった箇所を1件補足 |

新規・変更ソースはUTF-8/LF。作業用生成・検査ログは `.work/arduboy/1485/` 内。
1484検査データは既存 `.work/arduboy/1484/` のものを使用した。

## 実装

Timer0は8bit、Timer1/3は16bit、Timer4はTC4Hとlowを組み合わせた10bit。
仕様6.1に列挙された全WGMを受け入れる。OCR読出し値と反映済み比較値を分け、
phaseのTOP、phase/frequencyのBOTTOM、fastの指定境界でbufferを反映する。
Timer4のOCR4CもPWM時にbufferを使い、ICR1/3は即更新する。
TCNT書込みの次の1tickだけcompareを抑制する。COM出力latch、0%/100%端点、FOCを扱う。
capture、外部時計、PWM COM=1、PWM6、fault/dead-time/enhanced/complementary設定等は診断停止する。

分周はdelta×時計比＋残余からtick数を求め、次の比較・TOP・BOTTOM・wrapまで整数で進める。
イベントのないtickごとのForth呼出しはない。schedulerも全タイマとSPI/EE/許可窓の最短期限で
deltaを分割し、同時刻の周辺反映をすべて済ませ、出力確定hook、次I/O、CPUのIRQ選択へ進む。
I/Oは命令開始時、IRQは命令完了時という1484の境界を維持する。
CPU4cycleの受付とidle追加4cycleにも周辺を進める。SEI/RETIの1命令遅延は既存実装を維持。
Timer4 COMPA/B/D/OVFのvectorは004C/004E/0050/0052である。

PLLとADCは仕様どおり同じI/O操作で完了する近似。ADCに実機の変換待ち時間は加えない。
AB-SEED!は1..FFFFFFFFを受け、現在の乱数状態とreset用seedを設定する。
AB-RESETは同じseedへ戻る。AB-AUTO-SEEDは既定偽で、UTIMEによる設定は後続UIの責務。

SPIはbusy中の再要求でWCOLを立て元転送を保ち、SPSR読出し後のSPDRアクセスでflagをclearする。
MISO=FF。全SPR/SPI2Xの組合せを検査した。EEPROMは開始時のaddress/data/modeを保持し、
期限にだけ内容を更新する。busy中のEEREは追加待ちなしで無視する。
同値書込みではdirtyを増やさず、resetは未完了要求だけを取り消す。

## 後続タスクへの接続口

- `AB@SPI-SINK-XT`：`( byte cs dc -- )`。転送完了時、CS=0の場合だけ呼ぶ。再入不可。
  CS=1もflag・記録は残す。`AB@SPI-RECORD` は4096件の環状cell列で、1件は
  completion-cycle / byte / CS / DC。`AB@SPI-COUNT`は累積件数で、格納slotは件数AND4095。
- `AB@SPI-PINS-CHECK ( effective-portd -- )`：GPIO側が変更前に呼び、busy中の
  CS/DC/RESET変化を拒否する。1485ではGPIO未接続なので開始時のCS/DCはPORTD latchから採る。
  1486でGPIOの実効端子経路とRESET処理を接続する。テストではraw PORTDを明示設定する。
- `AB@TIMER-PIN ( PORT-address bit -- level owned )`：COM接続と出力latchの純粋照会。
  GPIO側はDDR入力ならoverrideせず、owned偽ならPORTへ戻す。
- `AB@IRQ-OUTPUT-XT ( -- )`：同時刻の全周辺完了後の出力確定hook。イベント時刻は
  `AB@IRQ-LAST @`。大きなdelta同期中のAB-CYCLES@は要求期限でありイベント時刻とは限らない。
  1486/1487のGPIO・音声・外部入力の段階をここから接続する。既定は無操作。

GPIO実効端子・SSD1306・音声・外部ボタン投入は後続タスクであり、今回それらの実動作を検査済みとはしない。

## 独立期待値と検査

期待値は実装の出力を採取して作っていない。全WGMは検査専用の1tick整数モデル、
分周・IRQ・PLL・ADC・SPI・EEPROM・buffer境界はコメントとROM文書の手計算で導出した。
モデルはイベント距離・実装ソース・実行結果を参照しない。
fast PWMのOVFはTOP到達時であり、次tickのwrapで再要求しないことを別途検査する。

全data/flash/EEPROM、IRQ、timerのbuffer/残余/方向/出力、SPI列、ADC状態、EEPROM期限、
CPU制御、seedを同じcycle数でbyte比較した。60000cycle一括指定と1cycle反復、
実NOPのAB-STEP反復とcycle runnerで一致。host pointer、decode cache、診断traceは比較対象外。
これは比較用テストコピーであり、公開save stateや全周辺版AB-SNAPSHOTの実装ではない。

リポジトリ直下のPowerShellで実行した最終結果：

| コマンド | 最終行 | 終了状態 |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 4879946 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 4879946 failed 0 skipped 0` | 0 |

ログ：`.work/arduboy/1485/fast-final.log`、`standard-final.log`。
生成ツール4本の再実行で生成済み8ファイルのSHA256がすべて一致した。
変更した20ソース・文書のUTF-8/LF/BOMなしも確認した。
1484の4541045検査をそのまま含む。負例のARDUBOY error行は期待した診断でありFAILではない。
既存実行体のビルド条件の再検証・再ビルド・速度測定は行っていない。

## 仕様変更・差異・残件

仕様変更は6.1のGTCCR説明への1件のみ：分周reset対象をPSRSYNC=Timer0/1/3、
PSRASY=Timer4、TCCR4B.PSR4=Timer4と明記した。従来の「対象分周残余」には具体的な対象がなかった。
これは本エミュレータの近似の補足であり、実機の非同期時計機能を再現する宣言ではない。
PLL/ADCの即時近似、SPI/EEPROMの期限、vector、WGM集合、同時刻規則は変更していない。

1485の周辺モデルについて既知の仕様逸脱はない。外部ROMは後に1487で確認済み。実機・avr-gcc・Rust版との比較は省略（2027-01-01、利用者の判断）。
GPIO接続・SSD1306・PCM・UI・EEPROM disk永続化・公開snapshotは後続範囲。
利用者の判断が必要な未決事項はない。推奨は1486で上記のSPI/端子hookを接続して進めること。
