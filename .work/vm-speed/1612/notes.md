# tque 1612 — 高速ループの呼び出しと EXIT の費用

開始 2026-12-05。元は main の `f75a879`（1495 の C3 を含む）。開始時の src の SHA-256 は `src-sha256-start.txt`。
計測は 1495 と同じ（`measure.py`、CPU 2、`--no-native-code`、perf instructions:u・cycles:u、BENCH-READY〜DONE）。`quick.py` は1回だけの全体の命令数（CPU 4）で、ふるいの前の見当に使う。

## 試作

- **P1**：呼び出し（enterColon）と EXIT（leaveColon）で、フレーム（CallFrame、16バイト）を欄ごとではなく u64 2つで写す（`copyFrame`）。EXIT はローカルへの写しと defer の書き戻しをやめ、boundary.running へ直接写す。
  - ふるい（`screen-p1-report.md`）：native は全40項目で増加なし（calls 0.890、execute 0.838、locals-read 0.911、LOGO 0.960、Arduboy 0.954）。baseline は plus-loop +0.95%、plus-literal・plus-negative +1.22%、plus-variable +1.06%、leave +1.18%、variable-traffic +0.56% が増えて条件を満たさない。全試験は終了0。
- 分けた結果（baseline、1回）：

| 版 | plus-literal | leave | variable-traffic | calls | execute | LOGO | Arduboy |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| P1 | 1.0122 | 1.0118 | 1.0056 | 0.8923 | 0.8342 | 0.9792 | 0.9634 |
| P1e（呼び出し側だけ） | 1.0000 | 1.0000 | 1.0000 | 0.9754 | 0.9641 | 0.9914 | 0.9890 |
| P1x（EXIT 側だけ） | 1.0122 | 1.0118 | 1.0056 | 0.9169 | 0.8700 | 0.9877 | 0.9744 |
| P2（P1e＋EXIT の defer の書き戻しだけ copyFrame） | 1.0000 | 1.0000 | 1.0000 | 0.9754 | 0.9641 | 0.9914 | 0.9890 |
| P3（P1e＋EXIT を元の制御の形のままポインタで） | 1.0122 | 1.0118 | 1.0056 | 0.8923 | 0.8342 | 0.9792 | 0.9634 |

- P3 の +LOOP の機械語（`plusloop-base.asm`・`plusloop-p3.asm`）：ループの深さのレジスタが r9→r11 に変わり、反復ごとにレジスタ間の mov が1〜2つ増える。EXIT の変更が、無関係の +LOOP の割り当てを動かしている。

## P1e（呼び出し側だけ）のふるい（`screen-p1e-report.md`）

- 命令数：80組すべてで増加なし。calls 0.975、execute 0.964、locals-read 0.980、float-local 0.986、char-local 0.980、LOGO 0.991／0.990、Arduboy 0.989。全試験は終了0（`test-p1e.log`）。計算結果はすべて一致。
- 時間：native の幾何平均 0.989。**baseline は 1.056**。命令数が同じ多くの項目で 7〜18% 遅い。静かな状態で測り直しても同じ（`recheck-p1e.json`：loops 1.128、constant-literal 1.160、value-plus-to 1.181、f-dup-drop 1.143、do-loop 1.126、calls 1.090）。

## 時間が配置で動く原因（i7-8700K）

perf の front-end の計数（baseline、1回、CPU 2）：

| 項目 | 版 | 命令 | cycles | DSB の μop | MITE の μop | DSB→MITE の切替の損失 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| loops | base | 754M | 222M | 300M | 349M | 0M |
| loops | p1e | 753M | 253M | 222M | 429M | 1M |
| constant-literal | base | 988M | 278M | 522M | 314M | 3M |
| constant-literal | p1e | 990M | 323M | 480M | 359M | 11M |

- 分岐の予測ミスや BACLEARS は 0。遅れはデコード済み μop キャッシュ（DSB）から外れて従来のデコーダ（MITE）で解読する量の差。元の版でも半分前後が MITE から来ている。
- Skylake 系の JCC erratum（32 バイト境界をまたぐ／境界で終わる分岐は DSB に載らない）と DSB の容量・連想度の当たり外れが疑われる。分岐の位置だけの単純な数え（`runHot-*-raw.asm`）では、ホットな処理の違いをはっきり説明できなかった（cmp と融合した分岐の扱いを数えていない）。
- Zig 0.17.1 には LLVM の `-mbranches-within-32B-boundaries` 相当を渡す手段が見当たらない（`-mllvm` なし）。clang 21 はある（`-femit-llvm-bc` 経由で試せる可能性）。
- これまでの「配置で ±7〜17%」はこの現象で説明できる可能性が高い。Ryzen（Zen 4）・M5 は JCC erratum がないので、i7 の baseline だけで出る差かもしれない。

## 他の機械での P1e の時間（`peer-p1e/`、baseline、5回の中央値、logo-big を除く39項目）

- Ryzen 7 7700（WSL、CPU 時間）：幾何平均 **0.988**。遅い項目は execute 1.044、int-same-shape 1.040 程度。float-local 0.727。
- Apple M5（ソースから構築、壁時計）：幾何平均 **0.996**。for-next 1.068、mem-down 1.050 は1回だけの外れの可能性。
- i7-8700K（同じ run.py、1回）：1.042（`peer-p1e/table-i7-8700k-runs1.txt`）。
- → P1e の遅れは i7 だけ。i7 の front-end（DSB）の当たり外れの説と合う。
- logo-big は `.work/vm-speed/1610/drawing-big.lg` が git にないので、他の機械では測れなかった。

## 分岐の位置をそろえた構築（i7、`layout/build.sh`、`layout-6-report.md`）

- 作り方：Zig の構築命令（`zig build --verbose` から取る）に `-femit-asm -fno-emit-bin` を付けて全体のアセンブリを出し、clang 21 で組み立てて（`-mbranches-within-32B-boundaries` あり・なし）、C の部分・libc とともに zig でリンクし直す。Zig 0.17.1 は LLVM 22 なので、LLVM 21 の llc はビットコードを読めない。
- 注意：機械語とアセンブリを同じ実行で出すと、2回目のコード生成が1回目に変えられた IR を使うので、アセンブリが少し違うコードになる（命令数が −40%〜+10% 違った。最初の計測 `layout-6-bad-asm*` は無効）。別々に出せば runHot の大きさも命令の並びも一致し、組み立て直しただけの版（lplain）の命令数は Zig 版と同じ。
- 結果（baseline、40項目、5回の中央値、cycles の比）：
  - lplain/lzig：1.002（emulator-like 1.129、f-dup-drop 1.093 だけ外れ）。組み立て直しただけでは変わらない。
  - **ljcc/lzig：0.907**（命令数 +3.6%、詰め物の nop）。for-next・mem 系 0.70、locals 0.80、execute 0.81、calls 0.86。遅いのは value-plus-to 1.098 だけ。
  - **p1e/base を ljcc どうしで比べると 1.000（0.967〜1.035）**。lzig どうしでは 1.057（0.916〜1.181）、lplain どうしでは 1.053（0.907〜1.208）。ぶれは分岐の位置でほぼ消える。
- 結論：i7 で命令数が同じなのに時間が ±10〜20% 動いていたのは、主に JCC erratum。i7 の時間の比較は ljcc 版で行えば安定する。P1e は ljcc 版の i7 で 1.000、Ryzen 0.988、M5 0.996。
- 製品の構築に詰め物を入れるかは別の判断（構築に clang 21 が要る、命令数 +3.6%、Ryzen での影響は未測定）。

## P1e の採用（2026-12-05）

- 利用者の決定：i7 の時間は分岐の位置をそろえた版（ljcc）どうしで比べる。P1e は ljcc の i7 で 1.000、Ryzen 0.988、M5 0.996（3台の幾何平均 0.995）。命令数は 80組すべてで増加なし。
- main に適用（`p1e.patch` と同じ。p1e-tree の fast_loop.zig と一致）。`zig build test` 終了0（`test-main.log`）。p1e の両製品で Arduboy VM／既定 passed 75992627 failed 0、LOGO 19830、turtle 3415 failed 0（`verify-p1e-*.log`）。

## P1e の後の試作（2026-12-05 午後）

- 呼び出しの経路は分岐を含め約70命令（perf annotate、calls）。そのうち呼ばれる語の eligible は約9命令（pc == start なので比較が減り、code[end-1] の読み1回）。前もって語ごとに持っても数命令しか減らない。`--no-native-code` では native_published の1バイトを読むだけで lookup は呼ばない（1495 の見立てより軽い）。calls 項目の BENCH-A は inline 呼び出しで、本当の呼び出しは BENCH-B・BENCH-C。
- EXIT は約75命令。フレームを欄ごとに読み（10命令）、欄ごとに書き（8命令）、スタックへの退避がある。
- **P5**（EXIT を noinline の関数に出し、結果を u64 1つで返す）：baseline で calls +12.6%、float +11%、LOGO +7.8%、Arduboy +7.9% など、ほぼ全項目が増える。runHot 全体で、呼び出しで壊れるレジスタの退避が増えるため。採らず（`quick-p5.txt`）。
- **P6**（呼び出し側の新しい Running を copyFrame で書く）：baseline の製品が P1e と同一（コンパイラが同じコードにする）。
- 結論：EXIT 側は、inline のまま変えると +LOOP の割り当てが動き（P1・P1x・P3）、外に出すと全体が悪くなる（P5）。runHot のレジスタ割り当ての作り（1513 と同じ問題）に手を入れない限り、ここからの改善は小さい。
