# 6502（Forthで書いたCPU）

ファミコンのCPUと同じ、10進演算のないNMOS 6502です。Forthだけで書いてあり、Sigma本体には手を加えていません。CPUとメモリーだけです。画面は[ファミコンの試作](../nes/README.ja.md)にあります。計画は[EMULATOR_CPU_PLAN.md](../../EMULATOR_CPU_PLAN.md)です。

## 使い方

リポジトリのルートから読み込みます。語は語彙`M6502`に入ります。

```forth
INCLUDE emu/6502/6502.fs
ALSO M6502
$A9 $8000 RAM + C!  $2A $8001 RAM + C!   \ LDA #$2A
$8000 $FFFC RAM + W!                     \ 開始番地
POWER-ON  CYCLES @ 1+ RUN                \ 1命令
R.A @ .                                  \ 42
```

| 語 | 働き |
|---|---|
| `POWER-ON` `RESET` | 電源を入れる、リセットする |
| `RUN ( cycle -- )` | `CYCLES`がこの値に届くまで、命令と割り込みを動かす。命令の途中では止まらない |
| `R.A` `R.X` `R.Y` `R.S` `PC@` `P@` `P!` | レジスターとフラグ |
| `MAP-RAM` `MAP-ROM ( host page count -- )` | 256バイトのページに、メモリーを割り当てる。ROMへの書き込みはI/Oの語へ行く |
| `MAP-IO ( page count -- )` | ページをI/Oにする |
| `IO-READ-XT` `IO-WRITE-XT` | I/Oの語`( address -- byte )`と`( byte address -- )`を入れる変数 |
| `IO-CYCLE` | I/Oの語の中で、その読み書きが起きたサイクル |
| `NMI-SET` `IRQ-SET ( cycle -- )` | このサイクルで割り込みを起こす。先の時刻を前もって渡す。NMIは一度に1つ |
| `NMI-CANCEL ( cycle -- )` | このサイクル以後に予定したNMIを、すぐに取り消す |
| `IRQ-CLEAR ( cycle -- )` | IRQの線を戻す。予約はできない。戻す時に、I/Oの語から`IO-CYCLE @`を渡して呼ぶ |
| `STALL ( cycles -- )` | 今の命令の後、CPUを止める（スプライトの転送など） |

ページ0と1（ゼロページとスタック）は、いつも`RAM`の先頭の512バイトです。

## 制限

- 正式な151命令だけです。ほかの命令では、例外`-4500`で止まります。`PC`はその命令を指します。
- CPUが読んで捨てる命令のバイトは、I/Oに伝えません。命令をI/Oのページに置いた時だけ、違いが出ます。

## 速さ

2026-12-08、0.14.0のリリースと同じ条件のビルド（Ryzenは公開した0.14.0、直前と直後のCPU使用率は約2割。M5は2026-12-09に測定）。ファミコンのCPU（1.789773 MHz）の20秒分を動かした時間が、20秒の何%かを示します。5回の中央値です。`mix`以外は、1秒に60回のNMIを含みます。**画面と音の処理は入っていません。**

| 動かしたもの | i7-8700K（Linux） | Ryzen 7 7700（Windows 11） | Apple M5（macOS） |
|---|---:|---:|---:|
| 計算、サブルーチン、分岐（`mix`） | 5.5% | 4.1% | 2.6% |
| メモリーの写し（`copy`） | 5.2% | 3.9% | 2.1% |
| でたらめな分岐（`branch`） | 6.1% | 4.8% | 2.9% |
| I/Oのレジスターを読み続けて待つ（`wait`） | 7.6% | 6.2% | 3.1% |

目標の3分の1以内です。i7の`mix`では毎秒約900万命令です。Sigmaのコード領域65,535のうち、約7,900を使います。

## 試験

```sh
sigma emu/6502/tests/run.fs
python3 emu/6502/tests/compare.py SIGMA 1000 1
python3 emu/6502/tests/public.py SIGMA FOLDER
sigma emu/6502/bench/loads.fs -e "20 ALL-LOADS BYE"
```

- `compare.py`は、別に書いたPythonのモデルと、全命令、I/Oのサイクル、でたらめな時刻の割り込みを比べます。
- `public.py`は、[SingleStepTests/65x02](https://github.com/SingleStepTests/65x02)（MIT License、リポジトリには入れていません）の`nes6502/v1`を使います。正式な命令の151万件がすべて一致しました。割り込みは、このデータに含まれません。
