# 1486 自作ROM・独立期待値

外部ROM、avr-gcc、Rust実装の出力は使用していない。`devices.fs` は手書きの小さなアセンブラとOLED初期化byte列であり、`test-devices.fs` がflashへlittle endianで配置してCPUを実行する。以下の期待値は仕様書の配線・式とAVR命令形式から手計算した。

## 命令の符号化

- LDI r16,K: `E000 | (K AND 0F) | ((K AND F0) << 4)`、1 word/1 cycle。
- OUT A,r16: `B900 | (A AND 0F) | ((A AND 30) << 5)`、A=data-address−20、1 word/1 cycle。
- STS address,r16: `9300 address`、2 word/2 cycle。
- NOP: `0000`、1 word/1 cycle。
- RJMP 自分自身: `CFFF`、1 word/2 cycle。

数値はこの節では16進。SPI送信はLDI/OUTの後に32個のNOPを置く。分周4の完了はOUT開始から32cycle、次のCS/DC操作はそれより後になる。CPU decodeや実行結果から期待opcodeを採取しない。

## OLED ROM

最初にDDRD=D0、PORTD=00→80（RESET low→high、CS=0、DC=0）、SPCR=50を設定する。Arduboy2 begin()のOLED起動に相当する以下の列を送る。ライブラリ本文のコピーではなく、仕様6.4のcommandで構成した自作ROMである。

```text
AE D5 F0 A8 3F D3 00 40 8D 14 20 00 A1 C8 DA 12
81 CF D9 F1 DB 40 A4 A6 AF
```

DC=1へ切り替え、data `01 80 55` を送る。全962命令、962cycle。SPIは28件。
RAM[0]=01、RAM[1]=80、RAM[2]=55、残りは0。A1/C8なので panel 上の点灯画素は
(127,63)、(126,56)、(125,63/61/59/57)。AB-FRAMEBUFFER は panel を180度回した
Arduboy の画面（仕様6.4）なので、画面上では(0,0)、(1,7)、(2,0/2/4/6)、
index 0、897、2、258、514、770。8192画素すべてをこの6点と比較する。

以下の index はすべて画面のもの（panel の index を i とすると 8191−i）。
別の2byte試験は通常向きでRAM[0]=01、RAM[1]=80。panel の点灯indexは0と897、画面では8191と7294。
単一点(0,0)をA1/C8へ変換すると panel のindex8191、画面ではindex0。start=3/offset=5では
RAM row0に対してv=2なので panel の(127,61)、画面のindex256。通常向きへ戻すと panel の(0,2)、画面のindex7935。
all-on→invert→offの順序は全8192画素を比較し、RAMを変更しないことも確認する。

horizontalの範囲column2..3/page1..2へ `01 02 04 08 10` を送ると、
index130=10、131=02、258=04、259=08。verticalでは `20 40 80 FF` により
130=20、258=40、131=80、259=FF。page7/column127の `55 AA` は1023=55、896=AAとなる。

## ボタンROM

PORTF=F0、PORTE=40、PORTB=10でpull-upを設定し、mask=21（十進、Up/Left/A）を時刻0へ投入する。
`IN r17,PINF=B11F`、`IN r18,PINE=B12C`、`IN r19,PINB=B133`。
9命令/9cycle後のr17=50、r18=00、r19=10（register値は16進）。
別途64通りのmaskを全配線へ当て、PUD、DDR出力、PIN writeのPORT反転も検査する。

## Timer3 tone ROM

```text
EC00 B907        LDI r16,C0 / OUT DDRC,r16       2cycle
E800 B908        LDI r16,80 / OUT PORTC,r16      2cycle
E003 9300 0099   LDI r16,03 / STS OCR3AH,r16     3cycle
EEE7 9300 0098   LDI r16,E7 / STS OCR3AL,r16     3cycle
E400 9300 0090   LDI r16,40 / STS TCCR3A,r16     3cycle
E009 9300 0091   LDI r16,09 / STS TCCR3B,r16     3cycle
CFFF            RJMP 自分自身                  2cycle/反復
```

OCR3A=999、CTC /1、OC3A=PC6 toggle、PC7はGPIO high。
PORTC書込み開始cycle3からlevel=−1、timerはcycle14に起動。
compareはcycle1013、2013、3013…であり、half period1000cycle、周波数8000Hz。
初回compareはTOP=999なので起動から999cycleである。
cycle16まで設定を実行し、RJMPを7984cycle動かしてcycle8000とする。24標本。

標本0は最初の9/1000区間が無音なので−16236。標本1/2は−16384。
以降の3標本組の先頭は、奇数組が−638（負区間39/1000）、偶数組が−15745（負区間961/1000）。
残り2標本は奇数組0、偶数組−16384。全24標本を比較する。

## GPIO squareとPWM

GPIOでPC6/PC7を1000cycleごとに逆相切替すると8000Hz、各half periodは正確に3標本。
8half periodで24標本、±16384を3個ずつ交互に並べた列になる。
cycle100で+1→−1へ切替えた初標本の積分は(300−700)/1000×16384=−6553（0方向丸め）。
cycle334でDDR入力にすると、残った−2 thirdsだけが次標本へ入り−32、その次は0。
cycle333のAVR OUTでは旧levelの999 thirdsと新levelの−1 thirdsから16351となる。

Timer3 fast PWMはTOP999/OCR499、non-inverting OC3A。初期latch0、cycle1000にhigh、1499にlow。
2000cycleの6標本は `[0,0,0,16384,8142,0]`。8142=497/1000×16384の0方向丸め。
Timer4 OC4A=PC7で同じPWM、PC6=highなら `[16384,16384,16384,0,8241,16384]`。
8241=503/1000×16384の0方向丸め。同値出力は0、PC7を入力にすれば寄与0となる。

## sinkとsnapshot

16000000cycleの無音は48000標本。queue9600、回収38400、満杯回収4回、underrun0。
ゼロ76800byteのFNV-1a32は `2166136261 × 16777619^76800 mod 2^32 = 1792380357`。
これは実装hashの実行結果を採用した数値ではなく、ゼロbyte列の積の式で独立計算した。

snapshotは189034byte、version1、tag1開始offset37651。
独立decoderは各fieldを数値へ読み直し、別bufferへ算術の256除算で再符号化する。
version/tag/length異常も拒否する。これはsnapshotのbyte形式のround-tripでありsave state復元ではない。
全周辺を動かした6000cycleについて、1cycle反復と一括、実NOPのSTEPとcycle runnerで全byteが一致する。
