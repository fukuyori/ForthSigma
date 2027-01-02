# 1486：SSD1306、ボタン入力、音のPCM変換と窓なし検査

[English](IMPLEMENTATION-1486.md) · 日本語 · [目次](../README.ja.md)

実装・検査日：2026-11-28。実行処理はARDUBOY語彙内のForthだけで実装した。
変更先は `emu/arduboy/` と `.work/arduboy/`。Git操作、Sigma再ビルド、速度測定、
窓・音声deviceの初期化、外部ROM取得、Web/GitHub参照、他リポジトリ参照は行っていない。
根拠は同梱SPECIFICATION.mdと1484/1485の接続口である。ライブラリ本文の取込みはない。

## ファイル

| ファイル | 内容 |
| --- | --- |
| `peripherals/gpio.fs` | PORT B/C/D/E/F、DDR/PORT/PIN、6ボタン、pull-up/PUD、timer override、active-low LED、OLED reset、出力確定 |
| `ssd1306.fs` | command/引数parser、addressing3mode、GDDRAM1024byte、向き等を適用した8192byte framebuffer |
| `sound.fs` | PC6−PC7の整数有理積分、48kHz s16LE、9600標本queue、READ、自動回収hash・統計 |
| `snapshot.fs` | 公開AB-SNAPSHOT、version1のlittle endian wire image |
| `bus.fs` | I/O書込みcommit後の出力hook。timer COM/FOC/PUDもGPIO・音声へ即反映 |
| `peripherals/spi.fs` | 転送開始時のCS/DC/RSTを実効GPIOから読む交換可能hook |
| `arduboy.fs` | 新規Forthのinclude、現在cycleへのAB-BUTTONS!投入と実効入力更新 |
| `tools/generate-peripherals.py` | SPIのliteral templateを更新。再生成で接続口を失わない |
| `tools/preflight.py` / `preflight.fs` | OLED/音声/snapshot/GPIOを含む全公開・予約名の衝突検査 |
| `tests/test-devices.fs` | OLED・入力・LED・PCM・ROM・snapshot容量/再現性・1cycle/batch比較 |
| `tests/test-snapshot.fs` | 独立wire decode/encode、異常version/tag/length、STEP/batch、timer出力・PWM波形 |
| `tests/roms/devices.fs` / `display-sound.md` | 手書きアセンブラ・OLED列、各命令の符号化/時刻/画素/波形の手計算 |
| `tests/run.fs` / `test-peripherals.fs` | 新規検査の登録、既存単体検査のhookを明示分離 |
| `docs/STATE_FORMAT.md` | payloadのtag・field順・幅・offsetを固定 |
| `docs/SPECIFICATION.md` | 下記3点の矛盾・不足を補足 |
| `CREDITS.md` | 独自Forth実装と参照範囲の通知 |

新規・変更ソースはUTF-8/LF/BOMなし。Pythonは準備・生成・検査補助だけであり、
AVR実行・端子・OLED・PCM・snapshot生成はForthから完結する。

## 接続と挙動

I/Oは現在cycleへ同期してから操作する。schedulerの同時刻周辺完了後とI/O書込み後に
同じGPIO出力経路を呼ぶ。音声は旧levelをイベント時刻まで積分してから端子差を更新する。
GPIO書込み、DDR、PUD、COM接続/解除、FOC、compare/PWMを共通経路へ通す。
SPI busy中のCS/DC/RST変更はGPIOの事前検査と出力hookで診断し、timer由来の変更も見逃さない。
GPIO/DDR/PUDの事前検査は値を一時照会して元へ戻し、不正writeのlatchをcommitしない。
timer出力イベントなど既に起きた副作用を伴う診断は巻戻さない。

6ボタンは仕様6.3のbit順・配線で押下low。出力端子は押下で強制しない。
入力のpull-upとPUDを扱い、floatingは0。LEDはDDR出力の実効lowだけを点灯とする。
PC7はOC4Aとspeakerで同じ正本を参照する。

SPI開始時の実効CS/DCを保持し、完了時にだけOLEDへ配送する。
CS highとRESET lowではOLEDへ取り込まない。RESETの下降はparser・表示状態・RAMを初期化する。
引数待ちはCS解除を越えて保持し、DC=dataで引数を代用するとbyte/command/argumentを診断する。
全指定commandを扱い、contrast/pump/clock/precharge/COM/VCOMHは状態だけ保持する。
framebufferは公開参照時に展開し、RAMと分ける。反転・向き・all-on/offでRAMを破壊しない。

標本幅を1000、1cycleを3とする整数単位で積分する。区間端の1/3cycleを正確に保持し、
負の商も0方向へ丸める。未完了標本はREADへ出さず位相/面積を保持する。
AB-PCM-READのcapacityはbyte数でなく標本数。取り出したs16LEは呼出側が所有する。
満杯chunkは再使用前に全byteをFNV-1a32と回収標本数へ集計するため、長時間runnerで無断破棄しない。
READが受け取るのは自動回収後に残っている標本である。最大queue/満杯回収回数も記録し、
再生deviceのないheadlessではunderrun=0、空READは0標本。UIの待機・partial device writeは1488の範囲。

snapshotはUSB記録0件時189034byte。容量不足は書込み・同期前に-4307。
stop真偽値に加え実際の停止理由をs64で保持する。timer全状態、SPI転送記録、
GPIO・LED・OLED parser、PCM位相/積分/queue/hashも含む。queueは論理読出し順で格納し未使用を0埋めする。
host pointer、padding、decode cache、trace、hook xtは含めない。比較用であり再開用save/loadではない。
USB送信の実動作は後続範囲で、現段階のtag10はcount=0。将来の記録もcycle u64/endpoint u8/byte u8と固定した。

## 独立期待値と検査結果

期待値は実装出力から採取していない。小さなRAM patternと全画素位置、address wrap、
3標本/half periodの8000Hz square、AVR設定prefixを含む絶対cycle、PWM積分を手計算した。
1秒48000標本とゼロbyte列hashは整数算術の別式で照合する。
詳細は `tests/roms/display-sound.md`。新規検査はForthのみで実行できる。

- OLEDは全1024byteの2byte patternと全8192画素、3addressing mode、CS保持/解除、reset、全command、異常引数・busy端子を検査。
- ボタンは全64maskとAVR IN、pull-up/PUD、DDR出力、PIN toggle。RGB/TX/RXはactive-lowとtimer override解除を検査。
- OLED ROMはbegin相当の25command byteと3data byteをAVRからSPI送信し、6画素を照合。
- tone ROMはTimer3 CTCをAVRで設定してRJMPを実行し、cycle8000までの24標本を照合。
- Timer4 OC4A/PC7、Timer3/4 fast PWM、GPIO同値/逆相/片側入力、負のpartial標本、0capacity/空READ、sink満杯・hash・underrun統計を検査。
- snapshotは容量不足の全領域不変、version/size/offset、独立decoder→encoderのround-tripと異常入力、reset再現性を検査。
- 全周辺snapshotで6000cycle一括対1cycle反復、実NOPのSTEP対cycle runnerを全byte比較。

既存1484/1485の数値期待値は変更していない。既存単体検査は時刻/IRQ/SPI hookを差し替えるため、
その間だけ出力adapterを無操作、SPI端子を従来のraw PORTD照会へ明示設定する。
新規検査の前に全GPIO・OLED・音声hookを復元し、実経路で検査する。

リポジトリ直下、PowerShellから既存実行体を使用した。

| コマンド | 最終行 | 終了状態 |
| --- | --- | ---: |
| `.\.work\arduboy\fast\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170350 failed 0 skipped 0` | 0 |
| `.\zig-out\bin\sigma.exe emu/arduboy/tests/run.fs` | `passed 5170350 failed 0 skipped 0` | 0 |

ログは `.work/arduboy/1486/fast-final.log`、`standard-final.log`。
負例のARDUBOY errorは期待する診断である。速度値は測定していない。
`generate-peripherals.py` と `preflight.py` の再実行で、生成対象とGPIOを含む7ファイルのSHA256一致を確認。
最終の全45ソース・文書でUTF-8/LF/BOMなしを確認した。

## 仕様変更3点

1. 6.4の上位column commandを10..17へ修正し、18..1Fは範囲外診断と明記。
   従来の10..1Fでは128..255columnを指定でき、128column/GDDRAM1024byteと矛盾したため。
2. 6.5のheadless回収について、9600標本chunk、再使用前のFNV-1a32/標本数集計、
   READは未回収分を返すこと、最大queue/満杯回収回数、deviceなしunderrun=0を明記。
   従来はhash/標本数への回収だけが指定され、具体的なheadlessの計数・取得範囲が未固定だったため。
3. 8.1のsnapshot stop u8を停止中1/通常0とし、具体的な停止理由はpayloadのs64と明記。
   既存の負の診断codeをそのままu8へ縮めると理由を失うため。

その他の配線、CPU、timer、SPI期限、画素式、48000Hz、同時刻規則は変更していない。

## 残件と判断事項

1486の実装範囲について利用者の追加判断が必要な事項はない。
推奨はこのForth実装と固定した比較形式を維持して後続作業へ進むこと。
窓・実音声device・UI操作は1488、USB送信とEEPROM disk永続化などは後続範囲であり、
このheadless検査から実機・外部ゲーム・実聴の成功を主張しない。
