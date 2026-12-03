# Forth の書き方（Sigma）

2026-12-03 作成。一般に言われている Forth の書き方（ネットの情報）と、Sigma で測った速さにもとづく書き方の決まりをまとめる。測定値は Sigma の改良で変わるので、改良のたびに測り直してこの文書を直す。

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

2026-12-03、`scripts/benchmark-runtime.py`、1000万回、5回の中央値、CPU 2 に固定。Sigma は 1500 の後の実行ファイル（`-Doptimize=fast -Dfast-loop=on`）を `--no-native-code` で動かした。比べる相手は通常の gforth（gforth-fast ではない）。生データは `.work/gap/bench.json`（git の対象外）。

| カーネル | Sigma VM ms | gforth ms | Sigma / gforth |
|---|---:|---:|---:|
| empty-loop（空のループ） | 15.2 | 15.3 | 1.0 |
| calls（呼び出し3段） | 221.5 | 166.1 | 1.3 |
| extended | 84.8 | 60.1 | 1.4 |
| float | 55.4 | 39.1 | 1.4 |
| loops | 50.3 | 26.8 | 1.9 |
| arithmetic | 65.1 | 32.3 | 2.0 |
| value-fetch（VALUE を読む） | 61.7 | 22.8 | 2.7 |
| stacks（スタック操作） | 142.2 | 48.3 | 2.9 |
| value-to（TO） | 87.7 | 22.4 | 3.9 |
| constant-literal（CONSTANT） | 73.7 | 17.4 | 4.2 |
| execute（EXECUTE） | 145.8 | 33.3 | 4.4 |
| locals-read（局所変数2つ） | 378.4 | 62.9 | 6.0 |
| variables（変数に +!） | 135.5 | 22.1 | 6.1 |
| variable-traffic（変数の @ と ! の繰り返し） | 251.4 | 42.1 | 6.0 |
| emulator-like（エミュレーターに近い形） | 2144.2 | 387.1 | 5.5 |

Sigma で費用が大きいのは、変数・VALUE・局所変数・定数の読み書きである。Sigma はメモリの範囲と書き込みの記録を毎回検査する（[DECISIONS.md](DECISIONS.md) D4）。

### 書き方どうしの比較

1505 の試作の実行ファイル、1000万回、中央値（[VARIABLE_MECHANISMS_STUDY.ja.md](VARIABLE_MECHANISMS_STUDY.ja.md)）：

| 処理 | 書き方 | ms |
|---|---|---:|
| 値の更新 | 通常スタック | 30.5 |
| | 局所変数 | 114.9 |
| | 変数 | 174.0 |
| 4つの値を読む | 戻りスタック | 193.7 |
| | 局所変数 | 225.7 |
| | 通常スタック（並べ替え） | 234.5 |
| | 変数 | 276.2 |
| | 通常スタック（PICK） | 723.1 |

Sigma の仕組みで分かっていること：
- **インライン展開**（`src/core/inline_calls.zig`）：本体が4命令以下で、分岐・局所変数・EXECUTE を含まない colon 語だけが展開される。展開されれば呼び出しの費用はなくなる。
- 局所変数を使う語はインライン展開されない（`locals_size != 0`）。
- CONSTANT・VARIABLE・CREATE の語の参照は、リテラルではなく呼び出しの命令として実行され、高速ループの中で値やアドレスを積む（`src/core/fast_loop.zig`）。そのため CONSTANT は数値をそのまま書くより遅い（constant-literal は gforth の4.2倍）。変数の読み書きは「アドレスを積む」と「`@`・`!`」の2命令になる。どちらも tque 1492 で改善を検討している。
- `--profile` はインライン展開を止めるので、命令数の削減率は時間の短縮率ではない。
- 1命令ごとの費用が大きいため、**命令の数を減らすことがそのまま速さになる**。

## 3. Sigma での書き方

速さが必要な部分（1命令ごと・1画素ごとなど何百万回も実行される語）と、それ以外を分ける。

### 速さが必要な部分
1. **語の中の一時的な値はスタックで渡す**。値の更新では局所変数が通常スタックの約3.8倍、変数が約5.7倍の時間がかかる。局所変数はインライン展開も止める。
2. **変数は、続く状態（設定、ハードウェアの状態など）に使ってよい。ただし1つの語で同じ変数を何度も読み書きしない**。1回読んでスタックに置き、最後に1回書く（variable-traffic は variables の約1.9倍）。
3. **変わらない値は CONSTANT にする**（読みやすさのため）。ただし今は数値をそのまま書くより遅いので、最も内側のループでは、生成するコードなら数値を直接書いてよい。
4. **PICK・ROLL を避ける**（PICK 版は並べ替え版の約3倍）。`DUP OVER SWAP ROT NIP TUCK` で済む並びを選ぶ。
5. **一時的に1〜2個の値を退避するなら `>R` `R>` は速い**（4値の読み取りで最速）。同じ語の中で対にする。
6. **小さな語（4命令以下、分岐なし）に分ける**。インライン展開されるので、分けても遅くならない。アドレスの計算（`配列 + 添字 CELLS`）などはこの形にする。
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
