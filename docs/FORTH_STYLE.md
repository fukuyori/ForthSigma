# Forth の書き方（Sigma）

2026-12-03 作成、2026-12-08 に測り直した。一般に言われている Forth の書き方（ネットの情報）と、Sigma で測った速さにもとづく書き方の決まりをまとめる。測定値は Sigma の改良で変わるので、改良のたびに測り直してこの文書を直す。

## 1. 一般に言われている書き方

### 合意が多いこと
- **語を短く分ける（factoring）**：短い語に分けることが Forth の書き方の中心とされる。gforth のチュートリアルは目安を約3行とし、良い分け方は書き直してから見つかることが多いとする（gforth Factoring Tutorial）。Chuck Moore の助言は「factor, factor, factor」と要約される（ultratechnology）。Thinking Forth は「複雑さが意識の限界をくすぐったら分ける」などの目安を挙げる。
- **スタック効果のコメント**：すべての語に `( 前 -- 後 )` を書く。戻りスタックは `r:` で区別する（Oracle OpenBoot のスタイルガイド、gforth）。
- **スタックにごみを残さない**、`>R` `R>` は同じ語の中で必ず対にする（Oracle は「注意して使う」と明記）。
- **PICK・ROLL はまれに**：多く必要になるのはデータの流れがもつれている印とされる（comp.lang.forth）。
- **名前**：働きが分かる自然な言葉にする。
- **下から積み上げ、1語ずつ対話的に試す**（Starting FORTH、Thinking Forth）。
- **語を問題の言葉にする（lexicon）**：下の層の語が上の層の専用言語になるように作る。

### 意見が分かれること（変数）
- **スタック派**：値はデータスタックで渡すのが基本。局所変数は分け方の練習を妨げ、語を大きくしがち（primer、comp.lang.postscript、Kragen Sitaker）。
- **局所変数派**：gforth の手引き（Ertl）は、局所変数でスタック操作が大きく減り、読みやすくなるとする。書くなら `LOCALS|` ではなく `{ }`。Ficl の作者は常に使うと書く。
- **グローバル変数**：「状態を語の間でグローバル変数で受け渡すのは悪い書き方」とする意見がある一方、Sitaker は Forth ではグローバル変数がしばしば妥当とする。primer は、スタックが複雑になりすぎたら、変わりにくい値や順不同に使う値を変数に置けとする。複数のタスクが同じ語を使う場合は、グローバル変数は上書きの危険がある（ForthFreak）。
- まとめ：**「変数を使わない」は普遍の正解ではない**。続く状態・設定・順不同に使う値は変数が自然。語の中の一時的な値の受け渡しはスタックが基本。局所変数は読みやすさとの取引。

### 速さについて（処理系に依存）
- gforth は動的スーパー命令とスタックキャッシュで速くする。短い語はインライン展開できる処理系で特に速くなる（Ertl の論文、VFX の例）。
- EXECUTE・DEFER は呼び出しごとの費用が残り、上の最適化が効きにくい。
- つまり、速い書き方は処理系ごとに違う。測って決める。

## 2. Sigma での測定値（Linux x86_64、VM）

### gforth との比較

2026-12-08、`scripts/benchmark-runtime.py`、1000万回、5回の中央値、i7-8700K の CPU 2 に固定。Sigma は 0.14.0 の準備中の版を、リリースと同じ `-Doptimize=fast -Dcpu=baseline -Dstrip=true` で作った。比べる相手は通常の gforth 1.0.2（gforth-fast ではない）。「前」は 2026-12-03 の値（`-Doptimize=fast`、この CPU 向け）。配置だけで 1〜2割動くので、小さな差は意味がない。生データは `.work/1752/bench.json` と `.work/gap/bench.json`（git の対象外）。

| カーネル | Sigma ms | gforth ms | Sigma / gforth | Sigma の前の値 ms |
|---|---:|---:|---:|---:|
| empty-loop（空のループ） | 17.6 | 15.4 | 1.1 | 15.2 |
| extended | 82.7 | 60.3 | 1.4 | 84.8 |
| float | 57.3 | 39.5 | 1.5 | 55.4 |
| calls（呼び出し3段） | 247.1 | 166.6 | 1.5 | 221.5 |
| plus-loop | 36.4 | 19.2 | 1.9 | 36.1 |
| loops | 54.2 | 27.0 | 2.0 | 50.3 |
| value-fetch（VALUE を読む） | 46.1 | 22.8 | 2.0 | 61.7 |
| arithmetic | 68.1 | 32.7 | 2.1 | 65.1 |
| emulator-like（エミュレーターに近い形） | 872.0 | 388.2 | 2.2 | 2144.2 |
| variable-traffic（変数の @ と ! の繰り返し） | 115.4 | 42.3 | 2.7 | 251.4 |
| value-plus-to（+TO） | 61.7 | 22.2 | 2.8 | 88.0 |
| stacks（スタック操作） | 136.6 | 48.8 | 2.8 | 142.2 |
| value-to（TO） | 68.6 | 23.2 | 3.0 | 87.7 |
| variables（変数に +!） | 74.5 | 22.1 | 3.4 | 135.5 |
| execute（EXECUTE） | 124.3 | 33.5 | 3.7 | 145.8 |
| locals-uninitialized（初期値なしの局所変数） | 324.3 | 86.5 | 3.7 | 466.1 |
| constant-literal（CONSTANT） | 69.8 | 17.4 | 4.0 | 73.7 |
| locals-read（局所変数2つ） | 284.8 | 63.1 | 4.5 | 378.4 |

変数・VALUE・局所変数の読み書きは、2026-12-03 より速くなった（1492・1493・1495）。それでも gforth の2〜4.5倍かかる。Sigma はメモリの範囲と書き込みを検査する（[DECISIONS.md](DECISIONS.md) D4）。

### 書き方どうしの比較

上と同じ実行ファイル、1000万回、5回の中央値、2026-12-08（`.work/1752/style.py`・`const.py`）：

| 処理 | 書き方 | ms |
|---|---|---:|
| 値の更新 | 通常スタック | 34.8 |
| | 変数 | 82.0 |
| | 局所変数 | 84.5 |
| 続いた4つの値を読む | `CREATE` の語を毎回書く | 186.5 |
| | アドレスを戻りスタックに置く | 225.5 |
| | アドレスを局所変数に置く | 251.8 |
| | 通常スタック（並べ替え） | 259.4 |
| | 通常スタック（PICK） | 806.9 |
| 決まった数を足す | 数をそのまま書く | 34.3 |
| | VALUE | 46.1 |
| | CONSTANT | 53.8 |
| 変数を2回変える | 1回読んで、最後に1回書く | 100.0 |
| | そのたびに読んで書く | 147.9 |
| 4命令の処理 | その場に書く | 56.7 |
| | 小さな語に分ける（展開される） | 75.9 |

Sigma の仕組みで分かっていること：
- **インライン展開**（`src/core/inline_calls.zig`）：本体が4命令以下で、分岐・局所変数・EXECUTE を含まない colon 語だけが展開される。展開されれば呼び出しはなくなり、呼び出しの深さなどの小さな検査だけが残る。
- 局所変数を使う語はインライン展開されない（`locals_size != 0`）。
- VARIABLE、`DOES>` のない CREATE、1セルの VALUE の参照は専用の命令になり、すぐ後の `@`・`!`・`+!` と合わせて1回で実行される（1492）。CONSTANT は呼び出しの命令のままなので、数値をそのまま書くより遅い。
- `--profile` はインライン展開を止めるので、命令数の削減率は時間の短縮率ではない。
- 1命令ごとの費用が大きいため、**命令の数を減らすことがそのまま速さになる**。

## 3. Sigma での書き方

速さが必要な部分（1命令ごと・1画素ごとなど何百万回も実行される語）と、それ以外を分ける。

### 速さが必要な部分
1. **語の中の一時的な値はスタックで渡す**。値の更新では、変数も局所変数も通常スタックの約2.4倍の時間がかかる。局所変数はインライン展開も止める。
2. **変数は、続く状態（設定、ハードウェアの状態など）に使ってよい。ただし1つの語で同じ変数を何度も読み書きしない**。1回読んでスタックに置き、最後に1回書く（上の測定で約1.5倍の差）。
3. **変わらない値は CONSTANT にする**（読みやすさのため）。ただし今は数値をそのまま書くより遅いので、最も内側のループでは、生成するコードなら数値を直接書いてよい。
4. **PICK・ROLL を避ける**（PICK 版は並べ替え版の約3倍）。アドレスが決まっている表は、スタックに持たずに `CREATE` の語をそのまま書くのが最も速い。`DUP OVER SWAP ROT NIP TUCK` で済む並びを選ぶ。
5. **一時的に1〜2個の値を退避するなら `>R` `R>` は速い**（アドレスの使い回しでは、局所変数や並べ替えより速い）。同じ語の中で対にする。
6. **小さな語（4命令以下、分岐なし）に分ける**。インライン展開されるので、分けても費用は小さい。アドレスの計算（`配列 + 添字 CELLS`）などはこの形にする。
7. **EXECUTE・DEFER を内側のループに置かない**。分岐が決まっているなら直接呼ぶ。命令の振り分けなど表引きが本当に必要な所だけに使う。
8. **同じ計算を2回しない**。DUP で使い回す（1505 の EE-READY の例）。
9. **計算を前もって済ませる**。毎回同じ結果になる計算は、設定が変わったときだけ行う（1496・1499 の方法。10.8倍速くなった）。

### それ以外の部分（読み込み、設定、画面、エラー処理など）
10. **読みやすさを優先する**。引数が4つ以上で並べ替えが複雑になるなら、局所変数を使ってよい。
11. すべての語にスタック効果のコメントを書く。戻りスタックは `r:`。
12. 名前は働きが分かる言葉にする。

### 進め方
13. **推測で書き換えず、測ってから直す**。`--profile --no-native-code` で上位の語を見つけ、`realbench.py` などで時間を測る。
14. 速さのための書き換えでは、前後の動きがバイト単位で同じことを確かめる。

## 出典
- gforth Factoring Tutorial: https://www.complang.tuwien.ac.at/forth/gforth/Docs-html/Factoring-Tutorial.html
- gforth Locals programming style: https://www.complang.tuwien.ac.at/forth/gforth/Docs-html/Locals-programming-style.html
- Forth Programming Style (TU Wien): https://www.complang.tuwien.ac.at/forth/style-notes/
- Paul Bennett, Forth Coding Rules: https://www.complang.tuwien.ac.at/forth/coding-rules
- Oracle OpenBoot Forth style: https://docs.oracle.com/cd/E19455-01/806-1379-10/appstyle.html
- Factoring in Forth: https://www.ultratechnology.com/forth-factors
- A Beginner's Guide to Forth: https://galileo.phys.virginia.edu/classes/551.jvn.fall01/primer.htm
- Thinking Forth: https://thinking-forth.sourceforge.net
- Rarely are function-local variables in Forth justified: https://dercuano.github.io/notes/forthlocals.html
- ForthFreak UsingVariables: https://github.com/ForthHub/ForthFreak/blob/master/UsingVariables
- comp.lang.forth (PICK/ROLL): https://groups.google.com/g/comp.lang.forth/c/hvXr30y2Tdk
- Ertl, interpreter speed: https://www.complang.tuwien.ac.at/papers/ertl24-interpreter-speed.pdf
- Ficl locals: https://ficl.sourceforge.net/ficl_loc.html
