# ファミコンの画面とCPU（Forthで書いた試作）

ファミコン（NTSC）の画面を、[6502](../6502/README.ja.md)とつないで動かす試作です。Forthだけで書いてあり、Sigma本体には手を加えていません。**遊ぶためのものではありません。** 窓への表示も音もなく、動くのは切り替えのないカセット（マッパー0）だけです。計画は[EMULATOR_CPU_PLAN.md](../../EMULATOR_CPU_PLAN.md)です。

## 使い方

リポジトリのルートから読み込みます。

```forth
INCLUDE emu/nes/nes.fs
ALSO NES-PPU ALSO M6502 ALSO NES
S" game.nes" LOAD-NES
RUN-PICTURE                         \ 1画面
PICTURE 1000 + C@ COLORS + C@ .     \ 0から数えて1000番目のドットの色（0〜63）
```

| 語 | 働き |
|---|---|
| `LOAD-NES ( c-addr u -- )` | `.nes`ファイルを読み、電源を入れる。読めない時は例外：`-4601`形式が違う、`-4602`ほかのマッパーか大きさ、`-4603`短い |
| `NES-POWER` | 電源を入れ直す |
| `RUN-PICTURE` | 次の画面の終わりまで動かす |
| `PICTURE` `COLORS` | 256×240バイトの色番号と、色番号から色0〜63への表 |
| `BUTTONS` | 2セル。1つ目が1番のコントローラー。ビット0から順にA、B、Select、Start、上、下、左、右 |

## 仕組み

1ドットずつ計算した時と同じ結果を、まとめて計算します。画面は、CPUがレジスターに触るまで進めません。触った時に、そのドットまで追い付きます。8ドットのタイルは1回で描き、区切りの端だけ1ドットずつ描きます。NMIとスプライト0の当たりは、起きる時刻を先に求めます。

## 制限

- 音（APU）とそのIRQ、DMCの転送、マッパー0以外のカセット、PAL、非公式の命令はありません。非公式の命令では、例外`-4500`で止まります。
- 画面のうち入れていない細かい動作は、`emu/nes/tests/ppu_model.py`の先頭に書いてあります（`$2001`と`$2006`の数ドットの遅れ、バスの値の減衰、色の強調など）。
- 何もつながっていない番地は、番地の上位バイトを返します。CPUのバスに残る本当の値ではありません。

## 速さ

2026-12-09、0.14.0（i7はリリースと同じ条件のビルド）。600画面（ファミコンの約10秒）を動かした時の、CPUと画面を合わせた1画面の時間です。5回の中央値です。かっこは、1画面の持ち時間16.64 msに対する割合です。**音と、窓への表示は入っていません。**

| 動かしたもの | i7-8700K（Linux） | Ryzen 7 7700（Windows 11） | Apple M5（macOS） |
|---|---:|---:|---:|
| 普通の場面：計算、64個のスプライト、スクロール（`plain`） | 3.2 ms (19%) | 2.0 ms (12%) | 1.2 ms (8%) |
| スプライト0を待って画面を分ける（`split`） | 3.7 ms (22%) | 2.3 ms (14%) | 1.4 ms (8%) |
| 1行ごとにスクロールを変える（`lines`） | 6.3 ms (38%) | 3.1 ms (19%) | 2.0 ms (12%) |
| 1行に7回以上変える（`heavy`） | 11.6 ms (70%) | 5.5 ms (33%) | 3.8 ms (23%) |

1行に何度も設定を変える`heavy`は、区切りの端の1ドットずつの計算が増えるので重くなります。

## 試験

```sh
python3 emu/nes/tests/test_model.py
python3 emu/nes/tests/compare_ppu.py SIGMA 1000 1
python3 emu/nes/tests/compare_rom.py SIGMA random 100 1
python3 emu/nes/tests/compare_rom.py SIGMA FILE.nes 300 1
python3 emu/nes/tests/accuracy.py SIGMA FOLDER
sigma emu/nes/bench/games.fs -e "600 ALL-GAMES BYE"
```

- `compare_ppu.py`は、でたらめな絵とレジスター操作で、1ドットずつ計算するPythonのモデルと全画素、読み出した値、状態を比べます。
- `compare_rom.py`は、でたらめに作ったプログラムか`.nes`ファイルを両方で動かし、全画面とCPUの状態を比べます。
- `accuracy.py`は、公開の試験ROM [AccuracyCoin](https://github.com/100thCoin/AccuracyCoin)（MIT License、`a4807f1`、リポジトリには入れていません）を動かします。非公式の命令のページを除くと、合否のある項目は81です。34が合格、30が不合格、17は途中で非公式の命令に当たって止まるので、確かめられません。NMIとvblankの時刻の7項目は、全部合格です。不合格の項目には、音の回路、CPUのバスに残る値、値の減衰、1サイクルだけのコントローラーの操作のどれかが要ります。
