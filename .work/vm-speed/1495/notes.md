# tque 1495 — 1命令ごとの共通の費用（分析）

開始 2026-12-05 06:38。src は変えない。開始時の src の SHA-256 は `src-sha256-start.txt`（453 ファイル）。

## 機械語の所見（i7-8700K、`-Doptimize=fast -Dcpu=baseline -Dstrip=false`、`runHot.asm`）

runHot の入口は 0x1161500、ジャンプ表は `__jmptab_29063`（Op 種類→処理の対応は `jumptable.txt`）。

レジスタ：r13 = ip（Op の番地）、rbx = データの深さ、rdi = データスタックの先頭、r10 = スタックの大きさ、r9 = ループの深さ、r14 = State、r8 = ジャンプ表、r12 = boundary。range_start・range_len はスタック上（[rbp-0x50]・[rbp-0x40]）。

Op は 16 バイト（value 8 バイト、kind 1 バイト＋詰め物）。

### 振り分け
`movzx edx,[ip+8]; jmp [r8+rdx*8]` と ip の加算で3命令。これ以上は減らない。

### 主な処理の命令数（通常の経路）

| 処理 | 命令数 | うち振り分け | うち検査・深さの更新 | 実際の仕事 |
| --- | ---: | ---: | ---: | --- |
| literal | 9 | 3 | 2（あふれ）＋1 | 読む・書く |
| dup | 9 | 3 | 4（不足・あふれ）＋1 | 2 |
| drop | 5 | 3 | 2 | 0 |
| + | 12 | 3 | 7（不足2回、起こり得ないあふれ1回） | 2 |
| - | 13 | 3 | 7＋エラー番号の準備 | 2 |
| 1+ | 7 | 3 | 4（不足、起こり得ないあふれ） | 1 |
| @ | 15 | 3 | 不足2、番地6、起こり得ないあふれ2 | 3 |
| ! | 19 | 3 | 不足4、番地6、登録の確認2 | 3 |
| 局所 fetch（セル） | 17 | 3 | frame 3、番地6、あふれ2 | 3 |
| 局所 store（セル） | 約25 | 3 | frame 3、不足2、番地6、登録の確認＋重なり判定 | 3 |
| I | 12 | 3 | ループ深さ2、あふれ2 | 4 |
| LOOP（続く） | 約20 | 3 | 深さ2、mode 2、範囲 5（スタック上の値を読む） | 6 |
| 分岐 | 約13〜17 | 3 | 範囲 5 | 種類の判定が実行時（branch と 0branch が同じ処理） |
| EXIT | 約75 | | フレームの復元、CATCH の確認、再度の eligible 判定、Running の各欄の書き戻し | |

### 削れそうなもの（推定）
1. **取り出した後のあふれ検査**：pop の後の push は、深さ ≤ 大きさ を知らないため毎回 `cmp; je`。+、-、1+、@、比較など。1命令あたり2命令。
2. **2回の不足検査**：`test; je; dec; je` を `cmp 2; jb` に。2命令。
3. **番地の検査**：`test; js; mov len; sub; jb; cmp 8; jb` の7命令。負数を符号なしで大きな値として扱えば `test; js` が消える。
4. **分岐・LOOP の範囲検査**：range_start・range_len がスタックに置かれ、毎回メモリから読む。
5. **EXIT・呼び出し**：戻るたびに eligible を判定し直し、Running を欄ごとに書き戻す。calls・LOGO に効く可能性。

## 試作（2026-12-05 朝）

- A（a-tree）：`State.memoryAddress` の番地を u64 に変えて比べ、負の番地と範囲外を1回の比較で弾く。初版は usize への @bitCast で 32 ビットの freestanding（thumb）が失敗したため、u64 経由に直した。
- B（初版）：pop に `assert(depth <= stack.len)` を入れたが、生成コードは変わらなかった（LLVM が使わない）。捨てた。
- B2（b-tree）：pop の検査を `depth -% 1 >= stack.len` の符号なし比較1回にし、push を `depth >= stack.len` にした。深さが大きさを超えても未定義動作にはならず、不足のエラーになる。pop の後の push の検査が消える。`1+` は 7→6 命令、`+` は 12→10 命令、`0=` からはあふれ検査が消えた（runHot-b.asm）。
- A+B2（ab-tree）：`zig build test` 終了0（freestanding を含む全段階）。
- 8本の製品（base・a・b・ab × baseline・native）で8項目の計算結果が同じ。
- 命令数の計測は perf_event_paranoid=4 のため実施前（その後、実施は不要になった）。

## 命令の行き先（perf record、dbg-baseline、`--no-native-code`、`attr.txt`）

runHot 内のサンプルは、ジャンプ表の処理の入口で区切って数えた。

| 項目 | 主な行き先 |
| --- | --- |
| calls | 呼び出し 49.6%、EXIT 26.6%、1+ 18.4% |
| locals-read | 呼び出し 24.1%、局所 store 17.3%・fetch 17.2%、局所フレーム 10.9%、LOOP 10.2%、EXIT 9.4% |
| emulator-like | **address_registry.written 22.1%**、低速の命令への受け渡し 14.5%＋executeBuiltin 7.3%＋fastSlowOperation 4.0%＋**allowedBuiltin 3.4%**、変数 store 9.8%・fetch 9.4% |
| logo-big | 低速の命令への受け渡し 15.9%＋executeBuiltin 5.8%＋fastSlowOperation 5.6%、呼び出し 11.2%、EXIT 8.7%、fma 8.5% |
| arduboy-long | 呼び出し 13.3%、低速 10.7%、EXIT 10.7%、**written 9.8%＋copyTracked 4.1%**、変数 fetch 5.9% |

- `State.writeCell`（変数の store・`!`・`+!` など）は、登録が1件でもあると毎回 `written` を呼んで二分探索する。高速ループの局所変数と writeFloat は「最後の登録より上なら呼ばない」判定（mayOverlap）を使っているが、writeCell は使っていなかった。
- `MOVE` などの `copy` は、登録が1件でもあると毎回 `copyTracked`（全登録の走査）を通る。
- 低速の組込み語に渡すたびに `allowedBuiltin`（switch、関数呼び出し）を、すでに native が禁止されていても呼ぶ。

## ふるい（各3回、`screen.json`・`screen-report.md`）

A・B2・A+B2 はどれも「全項目で命令数が増えない」を満たさない。
- A：baseline の calls +1.9%、locals +2〜3%、constant-literal +3%。
- B2：多くは減る（extended 0.89、arithmetic 0.93）が、baseline の LOGO +1.8%、float-local +3%、native の f-* +2〜4%、empty-loop +4%。
- A+B2：baseline の plus-literal・plus-negative +2.4%、native の f-* +2〜3%、value-plus-to +2.3%。
時間の幾何平均は B2 0.937／0.932、A+B2 0.945／0.943 と良いが、命令数の条件で不採用の見込み。

## C（登録の通知を減らす）と D（allowedBuiltin を省く）

1回の命令数（baseline、全体）：

| 版 | logo-big | emulator-like | arduboy-long | variables | float-local |
| --- | ---: | ---: | ---: | ---: | ---: |
| C（mayOverlap に下限も、writeCell に展開） | 1.041 | 0.870 | 0.966 | | |
| D（native が禁止なら判定しない） | 0.979 | 1.018 | 0.987 | | |
| C+D | 1.024 | 0.910 | 0.959 | 0.750 | |
| C2（判定を noinline の cellWritten へ） | 1.004 | 0.881 | 0.939 | 0.762 | 1.021 |
| D2（allowedBuiltin を展開） | 0.988 | 0.991 | 0.993 | 1.031 | 1.030 |
| **C3**（C2 の mayOverlap を元の上限だけに戻す。copy だけ範囲で判定） | **0.994** | **0.860** | **0.928** | **0.720** | **1.000** |

- C で LOGO が増えたのは、writeCell に展開した判定が通常のループ（LOGO の大半が走る）のレジスタ割り当てを変えたためと見る（writeFloat を noinline にした理由と同じ）。noinline に出すと消えた。
- D・D2 は runHot の割り当てが動き、項目によって ±3%。採らない。
- C3 は意味が同じ：登録が汚れていれば従来どおり written を呼ぶ。きれいな索引で最後の登録より上の書き込みは、written でも二分探索の結果が空になるので省いてよい。copy は元・先の両方の範囲に登録がなければ copyTracked と同じ結果になる（移す登録なし、written は何も通知しない、3番目の走査も対象なし）。

## C3 の本計測（各版 予備1＋7回、`full-c3.json`・`full-c3-report.md`）と採用

- 40項目 × baseline・native の80組で、命令数の増えた組はなし（減ったか同じ）。計算結果はすべて一致。計測前後で4製品の SHA-256 は不変。
- 主な減少（命令比 baseline／native）：variable-traffic 0.659／0.691、value-plus-to 0.664／0.695、value-to 0.687／0.716、variables 0.720／0.747、emulator-like 0.860／0.877、arduboy-long 0.927／0.935、logo-big 0.994／0.994。
- 時間（cycles）の幾何平均：baseline 0.908、native 0.983。native では命令数が同じなのに遅い項目がある（leave、f-dup-drop、empty-loop など）。runHot の命令列は変わらないので配置の影響と見る。
- 確認：c3-tree で `zig build test` 終了0（freestanding を含む）。c3 の両製品で Arduboy VM／既定 passed 75992627 failed 0、LOGO 19830、turtle 3415 failed 0（`verify-c3-*.log`）。main へ適用後も `zig build test`・`zig build` 終了0（`test-main.log`）。
- 適用前の src は開始時の SHA-256 と一致（453 ファイル）。

## 次の候補

- 呼び出しと EXIT（calls 76%、LOGO 20%、Arduboy 24%、locals-read 33%）。呼び出しは約100命令：Running を欄ごとにフレームへ写す、呼ばれる語の eligible を毎回判定、`--no-native-code` でも native_published を読み lookup を呼ぶ。EXIT は約75命令で eligible を再判定。語ごとに結果を前もって持つ形が候補。runHot の割り当てが動きやすいので別タスクで。
- 低速の命令への受け渡し（LOGO 約27%、Arduboy 約21%）。
- A・B2 は命令数が増える項目があり採らない。D（allowedBuiltin）も同じ。
