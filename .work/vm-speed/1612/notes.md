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
