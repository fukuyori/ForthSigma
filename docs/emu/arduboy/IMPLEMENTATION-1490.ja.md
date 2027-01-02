# 1490：Rust 版との比較（2026-12-07）

[English](IMPLEMENTATION-1490.md) · 日本語 · [目次](../README.ja.md)

## 結論

- core set 20本を10秒ずつ（入力なし・あり）、Rust 版と Forth 版で動かし、0.0135秒（216,000 cycle）ごとの画面741枚を比べた。
- **入力なしでは、20本すべてで、Forth 版の安定した画面（2回以上続けて同じもの）が全部 Rust 版にも出た。**
- 入力ありでは10本が同じく全部一致。残りの10本の違いは、乱数と、ボタンを読むコマのずれによる。**Forth 版の不具合は見つからず、コードは変えていない。**
- 比較の中で、Rust 版の不具合を1つ、実機との違いを1つ見つけた（下）。

## 条件

- Rust 版：利用者の `arduboy-emu` v0.8.1（`32b69ac`）。利用者の許可を得て、この Linux の機械で実行した。ソースは変えていない。中心の部品（`crates/core`）だけを、`.work/arduboy/1490/` の小さな記録用プログラムから呼ぶ。
- Forth 版：`f71d906`。
- 入力：A を223〜260枚目、B を371〜408枚目、Right を519〜556枚目の間押す。
- 音・CPU の状態・I/O の順序は比べていない。画面の一致は、割り込みや音の正しさの証明にはならない。

## Rust 版の時間の進み方

- Rust 版の普通の実行（`run_frame`）では、Timer0 の値を読むたびに経過時間が二重に足される。`timer8.rs` の `do_update` が `tcnt_shadow` を進めて `tick` を進めず、次の `update` が同じ時間をもう一度足すため。`delay()`・`micros()` を使う待ちが短くなり、Pong・Helii・Ardu-man の起動のロゴ（Forth 版で約2秒）が約0.15秒で終わる。
- 比較には、1命令ごとに timer を進める `step_one` を使った。二重に足されず、ロゴの時刻も Forth 版と約1枚の差で合う。眠っている間は、使われていない flash の最後の語に NOP を置いて進め、起きた時の戻り先を直す。
- もう1つの違い：Rust 版は戻り先の上位 byte を高い番地に積む（`do_interrupt`）。AVR では上位 byte が低い番地に来る（Forth 版の `AB@CPU-PUSH-PC`）。戻り先を stack から直接読むプログラムだけに影響する。

## 入力ありで違った10本

| ゲーム | 理由の確認 |
| --- | --- |
| 1943、Ardu-man、Pong、Rogue、Galaxion、Night Raid | 乱数。Forth 版どうしでも、種を変える（`AB-SEED!` 2）と近い時期に分かれる |
| Helii、CastleBoy | ボタンを読むコマのずれ。Forth 版のボタンを 80,000 cycle（5 ms）遅らせると、全部の画面が Rust 版にも出る |
| Bangi | 同じ。Right を離す時刻を 520,000 cycle（約33 ms）早めると、72枚全部が出る |
| 1944 | 同じ場面が同じ順に進む。プロペラの絵の数ドットがずれ、その後の敵の出方が違う。Forth 版どうしでも、種を変えると敵の出方が変わる。全部が一致する条件までは探していない |

## 再実行（`.work/arduboy/1490/`、Git 管理外）

`record.py`（Forth 版と Rust 版の普通の実行、約8分）、`record1.py`（Rust 版の `step_one`、約2分）、`compare.py [rust1|rust|seed|late]`。記録は `rec-out/`。
