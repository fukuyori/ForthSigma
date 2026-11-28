# 1485 自作命令列と期待値

外部ROM・avr-gcc・参考エミュレータの出力は使っていない。
`tests/test-peripherals.fs` の `AB@TEST-ROM-*` がflashへ手組みwordを配置する。
数値は十進、ここで示すopcodeだけ16進。PCはword単位。

## 命令の符号化

- `AB@TEST-ROM-STORE ( byte address -- )` は `LDI R16,K`（E000 | ((K & F0)<<4) | (K & 0F)）、`STS address,R16`（9300,address）。1+2=3cycle。
- `AB@TEST-ROM-READ` は `LDS R17,address`（9110,address）。2cycle。
- `SBRS R17,0` は FF10。不成立1cycle、成立して次の1wordをskipなら2cycle。
- `RJMP -4` は CFFC。LDSの先頭へ戻る。
- `STS address,R18` は 9320,address。R18は2を事前設定。
- NOP=0000、SLEEP=9588、RETI=9518。1484の公開検査用flash書込みでcacheを失効する。

## PLL / ADC / SPI / EEPROM のROM

mainをword0060に配置する。PLLCSRへ2を書きLDS/SBRS/RJMPでlock待ち。
仕様の即lockなら最初の読出しでPLOCK=1となり、RJMPをskipする。
ADCSRAへC0を書きADCLをR17へ読む。seed=1の最初の値は33。
SPIをSPCR=50で開始しA5を送信する。除数4×8bitなので開始から32cycleで完了。
EEPROMはaddress17/data5Aを設定し、LDI R16,4、STS EECR,R16、STS EECR,R18で開始する。
両STSの開始間隔は2cycleであり4cycle未満の許可窓に入る。
最後に40 NOPとSLEEPを置く。命令数runnerはsleep中の予約イベントも処理してから戻るので、
EEPROMは完了済み、address17=5A、SPI記録は1byte/A5、R17=33が期待値となる。

## Timer1 / Timer0 IRQ ROM

両OCRA=5、CS=1、COMPA maskを設定し、SREG.I=1としてword0060のSLEEPを実行。
SLEEP完了はt=1。両比較はt=5、優先順位はTimer1 COMPAのword0022が先。
wake4+entry4により受付完了t=13。保存PCは0061、Timer0のflagは保持される。
0022に置いたRETIでt=17/PC0061へ復帰する。0061のNOPを1命令実行してから
Timer0 COMPAのword002Aへ受付しt=22となる。

## 独立期待値

`tools/generate-peripheral-tests.py` はイベント距離の計算を使わず、整数counterを1tickずつ
増減させる独立モデルから全WGMのcount/flagを生成する。実装ソースや実行結果は読まない。
このモデルは検査ソースの生成だけに使い、エミュレーションはForthだけで実行する。

分周検査は任意の除数Dについて3D-1cycleならcount=2、さらに1cycleで3という手計算。
PLLの4倍時計と除数8では2 CPU cycleで1tick。SPIは8×D、SPI2XはD/2。
fast PWMのOVFは仕様6.1のTOP到達時、normalは最大値の次tickのwrap、phaseはBOTTOM。
可変TOP更新は旧TOPで予約したwrapを保持することも境界検査する。

xorshift32はseed1から270369（下位10bit=33）、次は67634689（下位10bit=513）。
EEPROMはEEMPEをt=4、EEPEをt=7に書けば受付され、CPU追加2cycleでt=9、
完了はt=54407。t=54406では旧FF、t=54407で5A。EEREはさらに4cycleを加える。
許可窓のちょうど4cycle後は不許可。erase/write-onlyは28800cycleで別々に照合する。

状態一致は、全data/flash/EEPROM、IRQ配列、全timer状態、SPI記録と完了期限、ADC乱数・latch、
EEPROM書込みlatch・許可期限、CPU PC/cycle/SREG/SP/sleep/delay/診断、設定seedなどをbyte比較する。
実行xt、cache、診断traceなどhost pointerや実行方法に依存する補助情報は含めない。
60000cycle一括指定対1cycle反復、および実NOPのcycle runner対AB-STEP反復を検査する。
