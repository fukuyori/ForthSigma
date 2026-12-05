# tque 1613 — 高速ループ runHot のレジスタ割り当ての崩れやすさ

開始 2026-12-05。元は main の `b0464ba`（src は 1612 P1e の `65f22ed` と同じ）。base-baseline・base-native は `../1612/p1e-*`（同じ src）へのリンク。

## 持ち回る値

ip（r13）、depth（rbx）、stack の先頭（rdi）と長さ（r10）、loop_depth（r9）、self（r14）、ジャンプ表の先頭（r8）、boundary（r12 か [rbp-0x30]）、range_start・range_len（すでに [rbp-0x50]・[rbp-0x40] に退避）。

## 元の版でもすでに入れ替えがある

+LOOP（`../1612/plusloop-base.asm`）の約40命令のうち、約10命令がレジスタ間の入れ替え（r11←r12、r12←rdi … rdi←r12、r12←r11、r15←r10 … r10←r15、rdx←r9 … r9←rcx）と、ジャンプ表の先頭の作り直し（lea r8,[rip+…]）。巨大な switch を1関数として LLVM がまとめて割り当てるので、処理ごとに入口と出口で入れ替えが起き、どこかを変えると全体の分け方が動く。

## 試したこと

- **E1**：`failed`・`hotHandoff`（inline 関数）の中に `@branchHint(.cold)`。製品は元と同一（inline 関数の中の指示は呼び出し側の分岐に効かない）。
- **E2**：runHot の 71 か所の `catch |err| return finish(...)` を `{ @branchHint(.cold); return ...; }` に。製品は元と同一。Zig はエラーの道をもともと起こりにくい側として扱っている。

## 根本の対策の候補：末尾呼び出しで次へ飛ぶ形

- 処理ごとに関数を分け、持ち回る値を引数（呼び出し規約で決まったレジスタ）で渡し、`@call(.always_tail, table[kind], ...)` で次の処理へ飛ぶ。各処理の割り当ては関数ごとに独立するので、1つを変えても他は動かない（CPython 3.14 の末尾呼び出しの解釈器などと同じ考え）。
- 試験（`tailcall-probe.zig`、6引数）：x86_64-linux・x86_64-windows・aarch64-linux・thumb-freestanding はコンパイルできる。wasm32 は Zig/LLVM が末尾呼び出しを扱えない（ForthSigma は wasm を構築していない）。
- x86_64 で `-fomit-frame-pointer` のとき、加算の処理は検査込みで9命令、入れ替えなし。フレームポインタありだと各処理に push/pop rbp の2命令が増える。PIE だとジャンプ表の lea が1命令増える。
- 引数のレジスタは SysV で6個（rdi rsi rdx rcx r8 r9）。self・ip・stack・depth・len・loop_depth で埋まる。boundary・range は State かメモリ経由。Windows ABI は4個なので、関数に SysV の呼び出し規約を明示する必要がある。thumb は4個（残りはスタック渡しで遅いが、thumb の速さは今は測っていない）。

## 試作（2026-12-05 午後）：末尾呼び出しの形

runHot の switch の本体を、種類ごとの関数にコンパイル時に作り分ける（`mk-t*.py` が main の fast_loop.zig から機械的に作る。`continue :dispatch` を次の処理への `@call(.always_tail, ...)` に置き換えるだけ）。計算結果はすべて一致（T5 以外）。

| 版 | 内容 | baseline 命令比（主な項目） |
| --- | --- | --- |
| T1 | SysV 6引数（self, boundary, ip, stack, depth, loop_depth）、range は boundary のメモリ | +15〜60% |
| T2 | T1＋表を 256 要素にして種類の切り詰め（and 0x7f）をなくす | T1 とほぼ同じ |
| T2fp | T2＋フレームポインタを省く | +10〜49%。PIE を切っても同じ（libc の動的リンクで PIC は外せない） |
| T3fp | preserve_none（引数12個までレジスタ）で range と表も引数に | +0.3〜24% |
| T4fp | T3 で表を大域に（lea） | T3 より悪い |
| T5fp | preserve_none 6引数、boundary は State 経由 | T3 並み。入れ子の実行で State の boundary が上書きされ logo-big の結果がずれる（不可） |
| T6fp | T3＋スタックの長さも引数（10引数） | +3〜21% |

- 残る差の内訳（T3、二項演算・リテラル）：①次への表引きが `mov r,[表+添字*8]; jmp r` の2命令（runHot は `jmp [r8+rdx*8]` の1命令。引数が多いと末尾の jmp にメモリを畳み込めない）、②ip の写し `mov r9,r13; add r13,16`、③（T3）スタックの長さをメモリから読む。LOOP は runHot 25 命令 → T3 28 命令。
- **崩れにくさの確認**：T3 に 1612 の EXIT の変更（`exit-change.patch`、runHot では +LOOP などを +1% 増やした）を当てると、変わったのは呼び出しの多い9項目だけ（calls 0.965、execute 0.936、LOGO 0.986、Arduboy 0.983。すべて減少）。ほかの31項目は 1.0000（`quick-t3x.txt`）。処理ごとの割り当ては独立している。
- 時間（i7、配置のぶれあり、3回の中央値、11項目）：T3fp 1.044、**T6fp 1.010**（命令は +10〜20% だが時間はほぼ同じ。入れ替えが減ったぶんと見られる）（`t3-time.json`）。

## 脇の発見：フレームポインタを省く（runHot のまま）

- baseline 幾何平均 0.975（locals-read・locals-uninitialized だけ +1.0〜1.5%）、native 1.033（float +13%、f-dup-drop +14%）（`quick-basefp.txt`）。割り当ての当たり外れで、単独では採れない。

## T6 の時間（3台、40項目、t6/base の幾何平均）

| 機械 | baseline | native |
| --- | ---: | ---: |
| i7-8700K（分岐の位置をそろえた版どうし、3回の中央値） | **1.098**（0.943〜1.421） | — |
| i7-8700K（Zig の版どうし） | 1.015（0.828〜1.167） | — |
| Ryzen 7 7700（WSL、CPU 時間、5回） | 1.023 | 1.040 |
| Apple M5（壁時計、5回、ソースから構築） | — | 1.062 |

- 命令数（i7 baseline）は幾何平均 +10〜12%。
- どの機械でも T6 は遅い。速くなるのは FOR/NEXT・MEM 系（Ryzen 0.81）、arithmetic（Ryzen 0.80）、float-address など一部。遅いのは variables・variable-traffic（+18〜24%）、float-local（Ryzen +35〜41%）、constant-literal（M5 +39%）など。
- aarch64（aarch64_preserve_none）でも構築・実行できる。Debug（Zig 独自の x86_64 バックエンド）は preserve_none を扱えないので、試作では LLVM のときだけ使う。
- 全試験：fast・debug とも、作業用の木の場所による 16 件の失敗（変更なしの b2-tree でも同じ）以外は通る。Arduboy・LOGO・turtle は baseline・native とも全件通過。
- 記録：`t6-layout.json`・`t6-layout-report.md`、他の機械の表は会話で受け取ったもの（上の表）。
