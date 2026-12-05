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
