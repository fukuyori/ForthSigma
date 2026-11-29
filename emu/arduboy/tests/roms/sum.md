# 手組み検査 ROM

外部 ROM・AVR assembler は使わない。`tools/fixtures.py` が以下の word を
little endian byte にし、レコードの byte 和から独立して checksum を付ける。
このスクリプトの生成先は `.work/arduboy/1484/sum.hex`。
通常の試験は `loader-fixtures.fs` が同じ HEX バイト列を
`.work/arduboy/tests/` に生成するため、Python の事前実行は不要。

| word PC | word | 命令 | cycle |
| --- | --- | --- | --- |
| 0 | E00A | LDI R16,10 | 1 |
| 1 | E010 | LDI R17,0 | 1 |
| 2 | 0F10 | ADD R17,R16 | 1 |
| 3 | 950A | DEC R16 | 1 |
| 4 | F7E9 | BRNE -3（PC 2） | 成立2、不成立1 |
| 5 | 9310 0300 | STS 0300,R17 | 2 |
| 7 | CFFF | RJMP -1（PC 7） | 2 |

PC 7 に初めて到達するまでに 33 命令、43 cycle。
R16=0、R17=55、SRAM[0300]=55、SREG=02、SP=0AFF。
他の register は0、他の SRAM は0。STEP 33 回と RUN-CYCLES 43 を比較する。
