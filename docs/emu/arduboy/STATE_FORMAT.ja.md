# 検査snapshot version 2

[English](STATE_FORMAT.md) · 日本語 · [目次](../README.ja.md)

整数はlittle endian。比較用であり機械へ復元するAPIはない。host pointer、padding、decode cache、bus trace、xtは含めない。AB-SNAPSHOTの容量不足は同期や書込みの前に-4307。

固定サイズは **189038 byte**（USB記録0件の場合）。

| offset | 内容 | 幅byte |
| ---: | --- | ---: |
| 0 | version=2 | 4 |
| 4 | PC | 2 |
| 6 | SP | 2 |
| 8 | SREG | 1 |
| 9 | sleep | 1 |
| 10 | stop（停止中=1） | 1 |
| 11 | cycle | 8 |
| 19 | R0..31 | 32 |
| 51 | I/O data[0020..00FF] | 224 |
| 275 | SRAM data[0100..0AFF] | 2560 |
| 2835 | flash | 32768 |
| 35603 | EEPROM | 1024 |
| 36627 | GDDRAM | 1024 |

## tag 1（header offset 37651、payload 38 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@STATE-START`: 8 byte。
- `AB@STATE-OPCODE`: 8 byte。
- `AB@STATE-DELAY`: 8 byte。
- `AB@STATE-STOP`: 8 byte（s64停止理由）。
- `AB@STATE-DIRTY`: 1 byte。
- `AB@STATE-SEED`: 4 byte。
- `AB@STATE-BUTTONS`: 1 byte。

## tag 2（header offset 37695、payload 64 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@IRQ-LAST`: 8 byte。
- `AB@IRQ-CLK-WINDOW`: 8 byte。
- `AB@IRQ-WDT-WINDOW`: 8 byte。
- flags[20]、masks[20]: 各u8、真=1。source順は仕様4.3（18・19は Timer1・Timer3 の CAPT。version 2 で追加）。

## tag 3（header offset 37765、payload 544 byte）

tag u16、length u32に続き次の順で格納する。

- Timer0/1/3/4順、各17個のu64。count、分周残余、descending、compare抑制、反映済みOCR A/B/C(D)、buffer A/B/C(D)、dirty mask、ICR/TOP、high-write、high-read、output latch、TOP buffer、pending-wrap。

## tag 4（header offset 38315、payload 7 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@ADC-RANDOM`: 4 byte。
- `AB@ADC-LATCH`: 1 byte。
- `AB@ADC-LOCK`: 1 byte。
- `AB-AUTO-SEED`: 1 byte。

## tag 5（header offset 38328、payload 131128 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@SPI-COUNT`: 8 byte。
- `AB@SPI-DEADLINE`: 8 byte。
- `AB@SPI-BYTE`: 8 byte。
- `AB@SPI-CS`: 8 byte。
- `AB@SPI-DC`: 8 byte。
- `AB@SPI-PINS`: 8 byte。
- `AB@SPI-READ-FLAGS`: 8 byte。
- 4096 slot、slot番号順。各slotはcompletion-cycle、byte、CS、DCの各u64。未使用slotは0。slotは累積count AND 4095で選ぶ。

## tag 6（header offset 169462、payload 48 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@EE-ACTIVE`: 8 byte。
- `AB@EE-WINDOW`: 8 byte。
- `AB@EE-DEADLINE`: 8 byte。
- `AB@EE-ADDRESS`: 8 byte。
- `AB@EE-BYTE`: 8 byte。
- `AB@EE-MODE`: 8 byte。

## tag 7（header offset 169516、payload 200 byte）

tag u16、length u32に続き次の順で格納する。

- 25個のu64: mode、column、page、column-start、column-end、page-start、page-end、start-line、offset、on、invert、segment-remap、COM-reverse、all-on、contrast、pump、clock、precharge、COM-pins、VCOMH、command、remaining-arguments、argument-index、argument0、予約0。

## tag 8（header offset 169722、payload 6 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@GPIO-LEDS`: 1 byte。
- 実効PIN B/C/D/E/F: 各u8。LEDはbit0=R、1=G、2=B、3=TX、4=RX、点灯=1。

## tag 9（header offset 169734、payload 19288 byte）

tag u16、length u32に続き次の順で格納する。

- `AB@SOUND-LAST`: 8 byte。
- `AB@SOUND-PHASE`: 8 byte。
- `AB@SOUND-AREA`: 8 byte。
- `AB@SOUND-LEVEL`: 8 byte。
- `AB@SOUND-GENERATED`: 8 byte。
- `AB@SOUND-DRAINED`: 8 byte。
- `AB@SOUND-HASH`: 8 byte。
- `AB@SOUND-MAX`: 8 byte。
- `AB@SOUND-FULL`: 8 byte。
- `AB@SOUND-UNDERRUNS`: 8 byte。
- `AB@SOUND-COUNT`: 8 byte。
- 末尾19200 byte: queueを読出し順にs16LEで並べ、未使用slotを0埋め。物理headは含めない。AREA/LEVELはtwo's complement s64。他はu64。FULLは満杯chunkの自動回収回数、UNDERRUNSはheadlessでは常に0。DRAINED/HASHは自動回収分のみ（FNV-1a32、s16LEのbyte順）。AB-PCM-READで取り出した分は呼出側が所有する。

## tag 10（header offset 189028、payload 4 byte）

tag u16、length u32に続き次の順で格納する。

- USB送信記録数 u32、続けて各記録cycle u64 / endpoint u8 / byte u8。現段階ではUSB送信は後続タスクで、count=0、length=4。後続でもこの順序と幅を変えない。

同versionの幅・順序を変更しない。未知tag、重複tag、不正length、余剰byteは比較エラー。先頭stopはu8の停止真偽値（0/1）、具体的な停止理由はtag1のs64とする。検査はwire imageを独立にdecode→encodeしてround-tripし、機械状態のsave/loadと区別する。

明記した0/1以外のForth真偽値は0/FF（u8）、0/FFFFFFFFFFFFFFFF（u64）。s64はtwo's complement、その他は幅内のunsigned値である。

## 1487 USB送信記録の接続

version1/tag10の既定形式を実装へ接続した。count=0時の大きさは189034byte（version 2 では189038byte）。
送信1件につきcycle u64LE、endpoint u8、byte u8の10byteを追加する。
必要容量は189038+10×count。容量不足は書込み前に-4307。
USBの状態保持registerは従来のdata領域へ含み、実endpoint bank/FIFOは生成しない。

## tag 11（1700、FX のメモリーがある時だけ、payload 332 byte）

tag 10 の後に続く。FX がない時は付かず、大きさも内容も従来と同じ。必要容量は 338 byte 増える。

- `AB@FX-COMMAND`、`AB@FX-N`、`AB@FX-ADDRESS`、`AB@FX-BUSY`、`AB@FX-WEL`、`AB@FX-SLEEP`、`AB@SPI-FX`、`AB@SPI-FX-BYTE`、`AB@SPI-MISO`: 各 8 byte。COMMAND は s64（-1 = 命令待ち、-2 = 無視中）。
- 変更された 4 KiB 区画の番号と内容の FNV-1a32: 4 byte。
- `AB@FX-PAGE`: 256 byte。
