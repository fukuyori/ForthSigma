# tque 1614 — 高速ループから低速の命令への受け渡し

開始 2026-12-05。元は main の `04ba686`（src は `65f22ed`）。base-* は `../1612/p1e-*`（同じ src）。

## 何が低速の道に渡っているか（計測用の版 s0、`probe-*.txt`）

- LOGO：浮動小数の組込み語（S>F 4400万、F= 1600万、F! 1400万、F> 1400万、F@ 1200万、FLOOR 1000万、F< 1000万、F>S・FROUND 800万…）と整数の MIN・MAX 800万、ABS・0>・>= 400万…。後から登録されるグラフィックの組込み語（gfx_width 600万、gfx_pset 400万…、計約1600万）は `.call` から wordInLoop へ。
- Arduboy：U< 420万、?DUP 316万、<= 264万、MOVE 223万、MIN 112万、WITHIN 78万、0>・0<>・>=・FALSE・MAX・/・MOD。
- emulator-like：CASE〜OF が OVER・=・DROP を `.builtin`（組込み語の番号）で埋め込むので、毎回低速の道へ。
- 高速ループを丸ごと抜ける受け渡し（handoff）は 0。
- 低速の組込み語1回は約230命令（専用の命令は約5）。うち runHot の低速の分岐で約150（CATCH の確認、allowedBuiltin、状態の書き戻し、呼び出し後の範囲・eligible・countedActive などの再確認）、executeBuiltin・fastSlowOperation・allowedBuiltin・本体で残り。

## 試作

| 版 | 内容 | 命令数（baseline / native） |
| --- | --- | --- |
| U1 | OF・ENDCASE・?DUP-0=-IF の組込み語の埋め込みを specializeCall に通し、専用の命令に | emulator-like 0.680 / 0.673、Arduboy 0.998。ほかは不変 |
| U2 | U1＋runHot の低速の分岐の入口で小さな整数の語をその場で計算 | Arduboy 0.81、LOGO 0.95、leave 0.51 だが、ほかが +2〜12%（割り当ての崩れ） |
| U3 | U1＋同じことを noinline 関数で | allowedBuiltin が偽の語を扱わず効果なし → 直して baseline LOGO +1.45%、native ほかが +1〜4% |
| U4 | U1＋allowedBuiltin の呼び出しをその関数に置き換え | native は U3 と同じ +1〜4% |
| U5 | U1＋fastSlowOperation の中で整数の語を近道（runHot は不変） | Arduboy 0.946、leave 0.846、LOGO +1.8%（浮動小数の語の前の判定が増える） |
| **U6** | U5＋浮動小数の語も近道に | **emulator-like 0.680 / 0.673、LOGO 0.946 / 0.937、Arduboy 0.950 / 0.949、leave 0.856 / 0.856。増加なし** |

- runHot に分岐や「次の命令へ」の道を足すと、関数の外に出しても割り当てが動く（U2〜U4）。runHot を変えない U6 だけが条件を満たす。
- U6 の近道は、executeBuiltin が近道の語に対してしている native_blocked の付け外しと checkOutputError を通らない。どちらも、コールバックや出力をしないこれらの語には関係しない（専用の命令もこれを通らない）。

## U6 の確認と時間

- main に適用して `zig build test` 終了0（`test-u6-main.log`）。U6 の両製品で Arduboy VM／既定 passed 75992627 failed 0、LOGO 19830、turtle 3415（`verify-u6-*.log`）。
- 時間（u6/base の幾何平均、40項目）：i7 分岐をそろえた版 **0.978**（最大 1.003、`u6-layout-report.md`）、i7 Zig の版 0.986、Ryzen baseline **0.986**・native **0.981**、M5 **0.985**。
  - emulator-like：i7 0.659、Ryzen 0.68、M5 0.724。LOGO：i7 0.898、Ryzen 0.90〜0.91、M5 0.909。Arduboy：i7 0.938、Ryzen 0.93〜0.94、M5 0.966。leave：i7 0.793、Ryzen 0.81〜0.85、M5 0.879。

## U8：GFX- の語（2026-12-05 夜）

- 計測用の版で一般の語の経路（runHot の非コロン語 → wordInLoop）を語ごとに数えると、LOGO では GFX-WIDTH 600万、GFX-HEIGHT 400万、GFX-PSET 400万、GFX-TARGET 200万、GFX-PIXEL 31万回。REQUIRE-GRAPHICS が builtin_count の後ろに足す組込み語なので、specializeCall が専用の呼び出しに変えない（call_builtin は builtin_count 未満が前提で、画像の形式もそう検査する）。
- U7（U6 の近道の表に4語を足し、wordInLoop からも呼ぶ）：U6 比で LOGO 0.994 だが、Arduboy +0.09%、leave +0.28%（fastSlowOperation 側の振り分けが変わる）。採らず（`quick-u7-vs-u6.txt`）。
- **U8**（4語だけの別の近道 quickDrawing を wordInLoop の組込み語の分岐に、worker でないときだけ）：U6 比で LOGO 0.989／0.987、ほかは全項目で同一（`quick-u8-vs-u6.txt`）。
- 試験：main に適用して `zig build test` 終了0、Arduboy・LOGO・turtle 全件（`test-u8-main.log`、`verify-u8-*.log`）。
- 時間（u8/u6）：i7 分岐をそろえた版 0.998（LOGO 0.950、`u8-layout-report.md`）、Zig の版 0.999、Ryzen baseline 1.003・native 1.009（f-mul の1回が 1.557 の外れ。両方の版で 24ms と 37ms に分かれ、測り直すと 0.99。除けば約 0.998）、LOGO 0.975／0.983、M5 0.998（LOGO 0.981）。

## 残り

- runHot の低速の分岐そのものの約150命令（runHot を変えると割り当てが崩れる）。
- LOGO のグラフィックの組込み語は U8 で近道に。runHot の非コロン語の経路そのもの（状態の書き戻しと再確認）は残る。
- Arduboy の MOVE（223万）は近道に入れていない（メモリの登録表を通る）。
