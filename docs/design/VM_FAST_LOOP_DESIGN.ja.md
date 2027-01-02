# 高速ループの設計（E2-1 / tque 1514）

[English](VM_FAST_LOOP_DESIGN.md) · 日本語 · [目次](README.ja.md)

2026-11-29。設計案であり、実装・試験・速度測定の完了報告ではない。E1 合格と E2 への移行は利用者の決定による。本書末尾の数値・方式の選択は推奨案で、未承認の製品仕様ではない。

## 1. 目的と変えないもの

正本 `self.code` を正本の PC のまま直接実行し、pc、データスタック深さ、ループ深さを局所変数に保持する。ラベルつき switch の各命令末尾から次へ進む E1 変種 A を土台にする。全命令への「対応」は、頻出命令の直接実行と、それ以外の命令の既存実装への引渡しで実現する。全組み込み語の再実装はしない。

`runOperationsLoop` の中央ディスパッチを少し変えるだけで速度が動く観測は `docs/measurements/VM_DISPATCH_INVESTIGATION_1510.md:5–58` にある。分岐予測が原因という説明は **※推測** であり、性能カウンターでの確定結果ではない。E1 の入口制限と局所複写は `.work/vm-speed/e1/E1-notes.md:19–33,65–74`、複写実装は `.work/vm-speed/e1/tree/src/core/fast_loop.zig:20–50` を参照する。

依頼で提示された E1 の結果は loops 2.11～2.38倍、arithmetic 1.98～2.06倍、variables 1.36～1.43倍、constant-literal 2.05～2.11倍、対象外 float は0.90倍。変種 B は A より遅い。本書では再測定していない。これらを debug=true の製品ビルドや全アプリの改善率に読み替えない。

- `--max-steps`、`--profile`、WATCH、ステップ、トレースは既存 counted、worker は既存 worker で実行する。命令の課金と PC 計数は現在の `src/forth.zig:2060–2069` を維持する。
- SEE、WATCH、lint、タスク権限検査、保存イメージの対象は正本と既存 OpKind。高速用タグを OpKind に追加しない。worker の命令検査は `src/forth.zig:2061–2064` に残す。旧イメージとの互換は要件にしないが、新方式でも保存・読込みの意味は維持する。
- 機械語生成、エミュレーター固有の分岐、スタック・アドレス等の意味上必要な検査の削除、TOS キャッシュ、命令融合は今回の対象外。
- 製品既定の **debug=true でも高速経路を使う**。既定値は `build.zig:20`。Zig の最適化指定とデバッグ機能の有無は別である。

許可された背景文書 `D:\home\source\forth\gforth\docs\GFORTH-PERFORMANCE.ja.md:750–797`（8.4 の1～3）は、正本との分離、局所保持、末尾ディスパッチの方針だけを参照した。gforth のソースは参照していない。実装の根拠は本リポジトリと E1 に限定する。

## 2. 正本の直接実行（案 D）

### 2.1 採用する構造

**E2 では実行用の配列を作らない。1492 で正本と1対1の並行配列（同じ添字）を導入する。** E2 の命令取得は既存ループと同じ `self.code[pc]` とし、PC 変換表、分岐先の付替え、番兵、範囲キャッシュ、世代管理、容量予算を設けない。変数・定数・VALUE は現在の語情報とメモリーを実行時に参照し、E1 の literal 化は持ち込まない。1492 の並行配列の更新規則は別段階で設計・検証し、E2 の前提にしない。

確認結果：**案 D を妨げる回避不能な障害は見つからなかった。ただし、末尾が exit という確認だけで、すべての範囲の終端検査を省く案は成立しない。** 自然終端する範囲や end_pc への分岐を既存経路へ渡すことで回避する。以下はコードの静的確認であり、高速ループの実装・実行による証明ではない。

### 2.2 終端と分岐の確認結果

| 対象 | コードで確認したこと | 案 D の扱い |
| --- | --- | --- |
| 通常の `;` と :NONAME | `src/core/definers.zig:133–149` は exit を追加してから code_end を確定。匿名化は `src/forth.zig:1082–1085,1102–1105` で名前を変えるだけ | 完成済み範囲の末尾 exit を確認して候補にする |
| DOES> 部 | `src/forth.zig:2319–2335` は命令直後 PC と現在の end_pc を保存し、その場で戻る。終了位置は包含する定義から継承し、DOES> 専用 exit は足さない。再設定も同じ | 非空・末尾 exit の条件を同様に適用。does 自体の既存の戻り処理を維持 |
| `[: ;]` | `src/core/quotations.zig:64–75,85–104` は endDefinition を呼ぶ。外側の分岐は引用本体の exit の後ろへ進み、その後で xt を置く場合がある | 引用の end_pc と外側の end_pc を混同しない。外側で引用の exit を飛び越すこと自体は正常 |
| 明示 EXIT・?EXIT・execute_exit | `src/core/words_compiling.zig:102–113` と `src/core/words_compilation_tokens.zig:31–35` は途中にも exit を置く。?EXIT はその直後へ分岐する | 最初の exit を end_pc と見なさない。通常の `;` の exit より前にも戻れる |
| THEN・ループ終端 | `src/core/control_flow.zig:71–78,126–137` はその時点の code_count へ patch。その後の `;` が exit を置くので、通常の完成定義では末尾分岐先は end_pc−1 | コンパイル途中や復元コードまで同じ性質があるとは仮定しない |
| インライン本体 | `src/core/inline_calls.zig:26–44,47–60` は末尾 exit を除いて複写する。ガードは `src/forth.zig:2072–2080` でフレームを作らず次へ進む | 複写部分だけを独立した実行範囲にしない。呼出し元の残りと末尾 exit へ流れるので、展開部分専用の end_pc 検査には依存しない |
| イメージ | `src/core/image_format.zig:314–315,342–352` は空範囲を許し、末尾 exit を要求せず、分岐先に全体の code_count も許す。`src/core/image_restore.zig:57,95–96` は復元・特殊化・展開再構成を行う | 読込み成功だけでは高速適格としない。exit なし・空範囲は既存経路へ。末尾 exit があっても end_pc への分岐は別に扱う |
| 自然終端の実在 | `src/tests/catch_test.zig:250–287` の試験は末尾 exit を literal に置き換え、u16 上限での自然終端と呼出し元復帰を確認する。既存処理は `src/forth.zig:2047–2058` | この経路を廃止しない。高速入口で拒否し、既存の自然終端処理へ渡す |
| 評価中・未完成のコード | `executeOperationsMode` の実行範囲を渡す呼出し箇所は `src/forth.zig:1635,1680` の DOES> 部と colon。専用の一時実行配列はこの入口にはない。コンパイル中の emit/patch は `src/forth.zig:1484–1579` | 評価・再入中も完成を仮定せず、現在の範囲で適格性を確認。不完全・不明な範囲を実行エラーにせず既存経路へ渡す |

イメージの検査仕様から、末尾 exit があってもそこを飛び越して end_pc に分岐するコードは排除されていない。自然終端をすべて exit と読み替えることはできない。通常のコンパイラー生成物での末尾 exit の保証と、受理可能な全コードでの保証を区別する。

### 2.3 毎命令の end_pc 検査を省く条件

初期入口、実際の呼出し先、EXIT/DOES> による戻り先、resumeCatch 後、ホスト・遅い経路からの復帰で、現在 PC が範囲内、範囲が非空、終了位置が現時点の code_count 以下、`code[end_pc - 1].kind == .exit` を確認する。満たさなければ同じ Running を既存ループへ渡す。戻り先で pc が end_pc 以上の場合も同様。保存済み Running の end_pc を最新辞書の値で置き換えない。開始位置などの適格性確認用情報は入口・復帰時に設定し、PC 変換には使わない。

末尾 exit と分岐以外の通常逐次命令だけなら、次 PC が end_pc になる前に exit が処理される。**分岐命令では、既存と同じ検査・pop・ループ更新を済ませて実際の次 PC を決めた後、その PC が現在範囲外なら既存ループへ渡す。** branch/branch_zero、DO 系、LOOP 系、LEAVE の loop_stack.exit_pc を含む。DO の done_flag は既存の target 分離を用い、正本 operand を変えない。範囲外には end_pc そのものも含む。未対応の制御命令は境界へ渡す。全命令の前の終端検査を、分岐時とフレーム・外部境界の確認へ限定する方式であり、すべての境界検査をなくす方式ではない。入口で全命令を走査する必要はなく、適格性の結果もキャッシュしない。

フォールバックは分岐命令の実行後 PC を渡し、消費済みの条件や更新済みループを二重処理しない。end_pc 以上なら既存ループが命令を取得せず returnToCaller を行う。その失敗 PC も既存規則を使う。

### 2.4 実行中の正本変更

既存ループは `src/forth.zig:2060` で毎回正本から Op を値として取得する。FORGET は code_count を切り詰めるが、現在の Running/end_pc や配列の残存内容を一括消去しない（`1213–1227`）。MARKER は forgetFrom と復元を行う（`1656–1662`）。DOES> は語の範囲情報を書き換える（`2319–2325`）。高速側も次命令を正本から読み、辞書情報や命令ポインターを外部境界を越えて保持しない。

FORGET/MARKER、コンパイル・patch、イメージ復元、ホスト再入の後は適格性を再確認する。初版は、正本・辞書を変更し得る境界以後の残りをそのまま既存ループへ渡す保守的な方式でもよい。削除済みフレームの PC/end_pc を修正したり、code_count 超過を新しいエラーにしたりしない。残存命令が再利用・上書きされた場合も、既存ループがその時点で読む内容を使う。したがって「同じ配列を読む」だけでは終端検査省略の保証にならず、境界確認またはフォールバックと組み合わせる。

直接命令とそのヘルパーから正本の変更・ホスト呼出しがないことは、第7節と同様に監査する。確認できない命令は境界に残す。これで再入中の古い実行配列への参照問題自体はなくなるが、局所スタック深さの再読込みと Running の差替えへの対応は引き続き必要である。

## 3. 高速ループが直接持つ命令

以下は **E2 完成時の直接実行候補を限定した一覧**。名前は `src/core/defs.zig:1383–1472` の OpKind。後述する段階で追加し、それ以外はすべて遅い経路で意味を保つ。

| 区分 | OpKind の実名 | 選定根拠 |
| --- | --- | --- |
| E1 本体 | literal, add, mul, bit_and, index, do_loop, loop, fetch, store, add_store, exit | E1 対象と提示された測定結果。通常 LOOP 以外の mode は当初ヘルパーへ |
| 呼出し・制御 | call, call_colon, execute, branch, branch_zero, execution_token | E1 のデータ語＋コロン呼出し。EXECUTE は制御の一貫性。頻度の低い動的対象はヘルパーへ |
| セルスタック・算術 | dup, drop, swap, over, rot, nip, tuck, two_dup, two_drop, sub, equal, not_equal, less, greater, zero_equal, zero_less, bit_or, bit_xor, bit_complement, negate, one_plus, one_minus, cells, cell_plus, two_star, two_slash, lshift, rshift | 算術・スタックの既存カーネルと実例。全タグが一律高頻度という主張ではなく、セル演算として段階評価する候補 |
| ループ補完 | q_do_loop, plus_loop, leave, index_2 | 既存 LOOP・+LOOP 試験とカーネルの網羅。頻度だけでなく制御の整合性のため |
| 局所変数 | local_frame, local_fetch, local_store, local_address | 実例の local_fetch/store はセル型。初期はセルのみ直接実行し、他型は既存処理へ |

直接扱うタグでも、検査・特殊 mode・動的対象の処理を遅い経路に渡してよい。call_builtin、builtin、local_execute、does は当初から状態引渡しの境界として扱う。to_r/from_r/r_fetch、浮動小数点、特殊 DO 群なども直接化を必須にしない。

頻度の根拠は `docs/measurements/2026-11-16-workload-operation-profile.json:1–14,24–65` の保存済み Profile 記録。本書で pinball-logic の最初の記録の PC 別 count を kind ごとに合算すると、計21,332,706命令に対して次の回数だった。

| 命令 | 回数 | 命令 | 回数 |
| --- | ---: | --- | ---: |
| fetch | 2,984,372 | call | 2,602,070 |
| local_fetch | 2,281,221 | add | 2,008,661 |
| cells | 1,895,340 | literal | 1,869,179 |
| bit_and | 1,084,268 | local_store | 967,251 |
| greater | 743,814 | less | 688,900 |
| mul | 619,982 | branch_zero | 571,624 |
| call_colon | 518,051 | exit | 516,019 |
| local_frame | 480,054 | index | 424,433 |
| loop | 403,365 | call_builtin | 285,944 |

これは過去の限定入力の回数であり、現在の全アプリの時間配分ではない。`docs/measurements/VM_LOCAL_CALL_INVESTIGATION.md:36–43` は9ケースのセル local、klondike-logic の colon-frame 279,724回と inline-marker 24,508回、pinball-bake の VALUE 9,464,534回を区別している。counted の時間を高速経路の時間として扱わない。直接化候補の未計数タグは、追加前に同じ入力で頻度を確認する。

## 4. 遅い経路と状態の所有権

### 4.1 同期するもの、State に置いたままにするもの

pc は State の単独フィールドではなく Running の構成要素（`src/forth.zig:1712–1721`）。「State に書き戻す」を、存在しない self.pc の追加と解釈しない。現在フレームは境界用 Running に確定し、必要時に frames へ保存する。

| 状態 | 高速命令間の所有者 | 境界・エラー時の規則と既存箇所 |
| --- | --- | --- |
| pc/end_pc | 局所の正本 PC | 正本の命令取得後 PC と end_pc を Running に確定。`src/forth.zig:1996–2017,2066` |
| defining_word/locals_frame | 局所の現在フレーム | Running に含めて渡す。ヘルパーが変更したら両方読み直す。`1712–1717,2350–2377` |
| data_depth/loop_depth | 局所変数 | 呼出し前・正常終了・全エラーで State へ保存。復帰時は State から再読込み。既存フィールド `222,263`、操作 `2252–2296,2575–2585` |
| スタック本体・loop_stack・memory | State の領域 | 値は直接共有。State の複製を作らない。スライスと容量も再入後に再取得し、古い参照を残さない |
| frames/frame_depth/call_depth | 常に State | 局所キャッシュしない。フレーム保存・深さ変更は同じ順序。呼出し前の値を復帰後に書き戻してはいけない。`2156–2162,2185–2191` |
| locals_top | 常に State | 割当て・戻り・CATCH 復元を既存規則に従わせる。`1836–1858,2350–2356` |
| return_depth/float_depth/control_depth など | 常に State | 初期段階ではキャッシュしない。CatchContext が読む時点で最新であること。`src/core/words_system.zig:95–118` |
| catch_depth/catches/抑制状態 | 常に State | CATCH の作成・解除・エラー復元を既存ドライバーに委ねる。`src/forth.zig:1732–1858,1961–1988` |
| outer_pc | State | debug=true の外部・動的呼出し直前に正本の次 PC を設定。既存の設定位置 `2103,2127,2142,2172,2196,2222,2368` を維持 |
| failed_pc | State | エラー時に、ヘルパーの変更を反映した現在フレームの正本 PC を記録。毎命令の保存は不要。`2016–2018` |
| halted/output_error/辞書 | 常に State | 古い局所値で上書きしない。復帰後は停止・計数モード・第2節の適格性を確認。`2029–2041,2389–2393` |

### 4.2 引渡しの手順

1. 命令を取得して正本上の次 PC を決める。データ・ループ深さと境界用 Running を確定する。まだ行っていない pop を先取りしない。
2. 再入の可能性がある呼出しでは既存位置で outer_pc を設定する。必要な現在命令だけ値で保持し、復帰後の次命令は正本から取り直す。
3. builtin/call_builtin は `builtinInLoop`、一般の語は `wordInLoop` に渡す。CATCH を単純な executeBuiltin 呼出しに置き換えない（`src/forth.zig:1794–1832`）。通常 primitive は既存の所有モジュール、特殊 Op は既存 switch の1命令分の処理へ渡す。
4. **成功・エラーの両方で** Running と data_depth/loop_depth を読み直す。その後にエラーを返す。既存の boundary_running と defer の順序（`src/forth.zig:2105–2112` 等）を踏襲する。外側の defer が古い深さを再保存しないよう、所有権を再読込みで戻す。
5. 正常復帰なら halted、計数機能、第2節の適格性を確認する。CATCH が変更した Running をそのまま使い、適格でなければ現在位置から従来ループへ渡す。

既存の runOperationsLoop を「1命令だけ実行する関数」として呼ぶことはできない。同関数は定義と呼出し先を実行し続ける（`src/forth.zig:2003–2384`）。したがって E2 実装では特殊 Op の1命令ヘルパーを抽出するか、同じ制御を境界処理として実装する必要がある。推奨は前者で、正本から命令を取り、Running を入出力にする。ヘルパー抽出自体も既存ループとの差分試験を通す。未知の OpKind は無視せず、全タグを直接経路か境界へコンパイル時に分類する。

メモリー操作は readCell/writeCell とアドレス検査を残す。writeCell の address_registry.written を省略しない（`src/forth.zig:2614–2653`）。pop/push の順序、失敗までの部分消費、検査順序も維持する。NIP・2DUP の先頭一括検査による意味変更は `docs/measurements/VM_STACK_CHECK_INVESTIGATION.md:7–17` の指摘どおり避ける。

## 5. 呼出しと戻り

- **通常コロン呼出し・再帰**：高速ループ内で wordId 検査、call_depth の容量検査、深さ加算、呼出し元 Running の frames 保存、呼出し先設定の順序を保つ（`src/forth.zig:2082–2084,2156–2162`）。毎回ホスト関数を再帰呼出ししない。再帰の各呼出しに深さ検査を残す。呼出し先が第2節の条件を満たさなければ、同じ Running と frames で既存ループへ渡す。
- **インライン展開済み call_colon**：`inline_calls.isInline` を最初に判定する。元語番号検査が深さ検査に先行し、ガードは frames を増やさず、後続の複写済み本体へ進む（`src/forth.zig:2072–2079`）。値の梱包は `src/core/inline_calls.zig:6–24`、展開条件とコピーは `27–64`。再度本体を展開したり、ガードを消したりしない。
- **locals**：local_frame のゼロ初期化、容量検査、locals_top の更新を残す。local_fetch/store/address は基底と operand の型・offset を既存どおり解釈する（`src/forth.zig:2350–2377`）。セル型以外は同期して fetchLocal/storeLocal を呼ぶ。local_execute は再入し得る境界とする。
- **DEFER**：直接 colon を指す場合は既存のループ内呼出しを保つ。未初期化、非 colon、連鎖、CATCH 宛ては wordInLoop の既存処理と深さ計算を利用する（`src/forth.zig:2099–2117,1804–1832`）。action の値をキャッシュしない。
- **EXECUTE**：pop→wordId→synonymTarget の順序を維持。colon は同じ高速フレーム操作、他の種類は境界へ（`src/forth.zig:2168–2192`）。不正 xt の失敗時に消費済みセルを戻さない。
- **CATCH/THROW**：enterCatch が Running を差し替えたら高速側もその位置から再開する。エラーは深さを保存して共通ドライバーへ返す。entry_catches より外側は解除しない。Quit/StepLimit/TaskCancelled は捕捉しない。回復は resumeCatch と CatchContext.handleError を使用（`src/forth.zig:1732–1791,1836–1843,1973–1988`）。深い CATCH をホストの再帰へ戻さない。
- **DOES>**：created/variable の実行はデータアドレスを積んで DOES> 部へ入る既存の順序を維持（`src/forth.zig:1626–1635`）。初期は wordInLoop を使う。DOES> 命令そのものは正本範囲を語へ記録し、EXIT と同じ戻り処理へ進む（`2319–2335`）。
- **EXIT・自然終端**：共通の returnToCaller と同じ順序で locals を戻し、frames を取り出し、call_depth を減らす。CATCH 正常終了時の0の push と、その容量エラーまで一致させる（`src/forth.zig:1848–1859,2338–2347`）。最上位の locals 解放は executeOperationsMode の defer に任せる。
- **対象外命令を含む呼出し先**：定義全体を拒否する必要はない。該当命令だけ同期して既存実装へ渡す。初期段階では未対応の制御境界から既存ループへ残り全体を引き渡してよいが、途中までの命令を再実行しない。

## 6. エラー、debug=true、バックトレース

高速ループのエラー出口で局所深さを確定し、境界処理が更新した Running を反映した後に failed_pc を設定する。その後、共通ドライバーが CATCH を回復するか、executeOperationsMode の errdefer が recordBacktrace を呼ぶ。この順序を逆にしない。根拠は `src/forth.zig:1933–1950,1973–1988,2016–2018`。

failed_pc は原則「失敗命令の次」の正本 PC。recordBacktrace はそこから飽和減算1した位置を登録し、frames も同じ方法で読む（`src/forth.zig:1877–1894`）。PC 変換は不要。自然終端は既存ループへ渡し、取得していない EXIT の次を捏造しない。CATCH 成功用0の push 失敗では、returnToCaller が取り出した呼出し元 PC が基準になる。

debug=true でも高速命令ごとに outer_pc や failed_pc を更新する必要はない。外部呼出し直前の outer_pc と、エラー出口の failed_pc を保つ。~~BT 用の end_pc=0 の疑似フレーム、loop_frames、entry_call_depth は既存入口のまま（`src/forth.zig:1941–1950`）。frames を別の高速専用形式にしない。CATCH-NOBT、throw_nobt、backtrace_suppression、backtrace_level の処理も共有する（`1737–1740,1854–1858,1883–1894,1962–1965`）。

試験では debug=true/false を分ける。false で存在しない診断更新を要求せず、true では failed_pc、バックトレースの各 PC・順序・抑制と ~~BT 出力を一致させる。インライン展開ありと plain_calls の両方を試す。

## 7. halted の検査を境界に限定する条件

前提は「直接実行する命令と、その呼ぶ検査ヘルパーは halted を変更せず、ホストを呼ばず、同じ State への並行書込みもない」こと。命令を直接化するたびに呼出し先まで監査する。単なる命令名の分類で安全とみなさない。根拠を示せない命令は遅い経路に置く。worker は対象外であり、タスクキャンセルの poll を削らない。

現在の代入箇所は BYE（`src/core/words_system.zig:155–157`）と例外メッセージ処理の復元（`src/core/exception_registry.zig:103–132`）。外部 Writer からの再入もあるため、代入箇所の検索だけでは証明にならない。案 A0 の条件は `docs/plans/VM_PERFORMANCE_PLAN.md:144–148`。

| 境界 | 観測と処置 | 差分試験 |
| --- | --- | --- |
| 入口 | 適格性確認・最初の命令より前に検査 | halted=true で副作用命令へ入っても実行しない |
| BYE、builtin、call_builtin | 遅い経路直後、次の命令・戻り処理より前に検査 | BYE 後のメモリー更新・出力がない。直接、colon、DEFER、EXECUTE の各経由 |
| 出力・ホスト処理 | print_string、文字列処理、I/O、時刻等を含むすべての外部呼出しの復帰後 | コールバック内の executeWord が BYE。外側も次命令を実行しない。通常復帰・エラー復帰を両方検査 |
| 入れ子 VM、DOES>、local_execute | 同期・再読込み後に停止判定。戻り先の命令取得前に行う | locals・frames・呼出し深さを残した再入で内側 BYE、内側 CATCH 回復 |
| CATCH 内の停止 | entry_catches まで resumeCatch し、各段で0を push。停止したまま呼出し元の通常命令は実行しない | 入れ子 CATCH 内 BYE、外側 CATCH の有無、0用容量不足を比較 |
| 例外メッセージ・フォーマッター | メッセージ処理が復元した halted を採用し、古い高速側の値で上書きしない | フォーマッター内 BYE・再THROW・CATCH-NOBT と外側の停止状態の組合せ |
| タスク関連の組み込み語 | メイン State へ戻る呼出しは毎回判定。worker 自体は既存経路 | task 終了・キャンセル後のメイン継続、親子 State の halted 独立性と権限エラー |
| WATCH/TRACE/PROFILE/ステップ | 高速では実行しない。有効化された復帰境界から counted に移る | コールバックで有効化し、次命令から既存計数・停止位置と一致 |

既存の halted 分岐は単純な return ではなく `src/forth.zig:2029–2041` の CATCH 解除を含む。高速側もこの処理を共有する。ここで0の push が失敗したときは通常のエラー出口へ進む。入口、遅い境界からの復帰、CATCH 回復後以外での毎命令検査を省くのは、上表と呼出し先監査が揃った段階に限る。第1段階では毎命令検査を残してもよい。

## 8. 入口と既存ドライバーとの関係

executeOperationsMode の entry_frames/call_depth/locals_top 保存、~~BT フレーム、errdefer を維持する（`src/forth.zig:1933–1950`）。選択順序は現在の worker（1954行）、counted 条件（1955行）、その後の非 counted（1956行）の最後だけを拡張する。**!debug_enabled を高速選択条件にしない。** debug=true で計数機能が非活動なら高速候補にする。

runOperations の共通 CATCH ドライバー（`src/forth.zig:1959–1991`）から、高速ループまたは従来ループを呼ぶ。開始・回復・モード切替のいずれも同じ entry_frames/entry_catches を渡す。大きい executeOperationsMode 本体へ高速 switch を埋め込まず、現在の非インライン呼出しの分離を維持する（`1951–1956`）。

中途フォールバックは、エラーと区別した「現在 Running から従来ループへ継続」の内部結果を共通ドライバーへ返す方式を推奨する。新しい executeOperationsMode に入り直すと、entry_catches や疑似フレームが変わるため避ける。Running の PC は終始正本座標なので、そのまま引き渡せる。

実行中に DBG/WATCH 等を有効化した場合も、境界で最新の条件を確認して counted を選ぶ。単に counted=true の関数を呼ぶだけでなく in_counted、traceRunning の入退場と stepEnter/Leave の帳尻を既存仕様と比較する（`src/forth.zig:1899–1907,1966–1971`）。この移行を実装する前の段階では、有効化し得る境界以降を既存ドライバーへ渡す保守的な構成を使う。

## 9. 差分試験の作り方

独立した2つの State を同じ設定・同じ正本コード・同じ初期メモリーから作り、一方を既存の非 counted ループへ、他方を高速ループへ強制する。通常の入口選択に任せない。E1 の比較側が高速化される問題は `.work/vm-speed/e1/E1-notes.md` の「試験の準備で見つかった問題と修正」に記録されている。参照側を counted にすると課金・観測が変わるため、非 counted の明示選択を用意する。

State の生バイト比較は未初期化領域・ポインターのため使わない。終了時またはエラー時に次を論理比較する。

- data/return/float の深さと有効内容、loop_stack の全有効フィールド、locals の内容・位置、frame/call/catch の深さと復元結果。
- 初期化済み VM メモリー、辞書・正本コードの変更、出力バイト列と出力エラーの消費。PC と記号名は同じ正本座標で比較。
- 成功かエラーか、RuntimeError、throw_code、halted、debug=true の failed_pc とバックトレース。成功時の未更新 failed_pc は同じ初期値から比較する。
- 未使用スタック領域についても、既存命令が失敗前に書いたかどうかを対象ケースで明示的に比較する。CATCH 復元後の最終深さだけで部分消費の違いを隠さない。

入力・時計・乱数・出力 callback は同じイベント列を供給する。再入は同じタイミングで実行し、エラーを返す writer と再入後に計数機能を変える writer も用意する。正本を直接実行したこと、直接経路・遅い経路・入口拒否・中途引渡しの各経路を通ったことを試験用観測で確認する。

終端専用ケースとして、末尾 exit のない範囲・空範囲・途中 exit の後ろまで続く範囲、末尾 exit を飛び越す end_pc/end_pc 超への分岐、LEAVE が持つ範囲外 exit_pc、u16 上限、呼出し先の実行中に呼出し元の末尾が上書きされた後の復帰を加える。引用本体と外側、インライン本体と呼出し元をそれぞれ組み合わせる。入口拒否・分岐後引渡しとも、既存経路と副作用・失敗 PC が一致することを確認する。

ケースは各命令の正常値、深さ0/1/必要数未満、容量0/空き1/必要数未満、整数端値、アドレス不正、pending 出力エラー、異常優先順序を含む。加えて再帰上限、DEFER 連鎖・未初期化・IS変更、FORGET後の番号再利用、MARKER実行中の削除、DOES>再設定、インラインガード失敗、型付き locals、深い CATCH、成功用0の容量不足、BYE・再入を組み合わせる。

counted/worker は選択されないことを別試験にし、従来の --max-steps の終了位置、--profile の PC 別・語別回数、WATCHの変更検出、トレース、ステップ、タスク権限・キャンセル結果を比較する。SAVESYS は高速実行後に保存→新 State へ復元し、SEE/lint/正本と結果が一致することを確認する。

## 10. 実装段階と各段階の判定

本書作成では以下を実行していない。実装時は **変更のたびに PowerShell から zig build test、Arduboy・LOGO・CHIP-8 の既存試験、fast ビルドの測定** を行い、ログ・実行体条件・実施待ち項目を残す。fast 測定は debug=true を主、false を補助とし、機能オプションを揃えた off と比較する。試験と計時は同時に走らせない。

| 段階 | 変更範囲 | 固有の試験・測定 |
| --- | --- | --- |
| 1 | E1 の命令＋通常コロン呼出し・戻り。debug=true 対応、正本 PC の維持、共通ドライバーへの中途引渡し。未知の境界から残りを既存ループで実行 | E1 4カーネル、短いcall・再帰、failed_pc/~~BT、呼出し先に対象外命令。最初から正本を直接読み、入口拒否と中途引渡しを確認 |
| 2 | 第2節の終端・分岐・復帰境界の扱いを完成 | exit なし、空範囲、end_pc 分岐、引用・DOES>・展開済み本体、復元コード、FORGET/MARKER・再入中上書き。逐次命令に終端検査が残らないことと、分岐・境界の費用を確認 |
| 3 | 1命令の遅い経路、DEFER/EXECUTE/CATCH/THROW/DOES>/local_execute と計数モード移行。全 OpKind に意味上対応 | 深い CATCH、ホスト再入、0用容量不足、停止境界、混在定義。既存境界回帰も実行 |
| 4 | セル演算・スタック・分岐・通常ループ補完・セル locals を小群ずつ直接化 | 各群の差分試験と全カーネル。特殊modeや他型は既存処理。未直接化タグも混在させる |
| 5 | 監査完了後に halted の毎命令検査を除く | 第7節の全境界と生成コードを確認。前段階との単独差も測り、停止検査移動の効果を分離 |
| 6 | OS・構成別の採用評価 | Windows/Linux/macOS、debug true/false、float無効・最小構成、freestandingコンパイル。実行体サイズ、常駐量、標準カーネルと実アプリを比較 |

各段階で直接命令を一度に増やしすぎない。速度の基準は既存ループを含む同条件の製品構成。E1 の倍率維持を自動的な合格条件にせず、測定の揺らぎと全項目の悪化を出す。既存案 A の採否・境界回帰は `docs/measurements/VM_PERFORMANCE_A_EXPERIMENT.md`、境界候補は `docs/plans/VM_PERFORMANCE_PLAN.md:150–183` を再利用するが、過去に通ったことを E2 の試験結果としない。

## 11. 危険と未確定の点

最大の危険は、遅い経路が失敗した際の再読込み漏れ、CATCH による Running 差替えの見落とし、正本変更後の終端条件の確認漏れである。defer の実行順序を含めて監査し、深さの保存と failed_pc の記録を別々の責務として試験する。frames/call_depth/locals_top を局所化しないのはこの危険を抑えるためである。

FORGET/MARKER 後も外側の実行フレームが残るケースでは、入口で確認した終端条件をそのまま使い続けると従来と異なる動作になり得る。現在の正本位置から既存処理へ戻し、新たな寿命保証を勝手に導入しない。正本が書き換わるすべての箇所と、ホストから State を変更する境界の一覧は実装開始時に再監査する必要がある。

float の0.90倍の原因は未調査。**※推測：入口の検査費用、関数配置、コードサイズ、レジスター割当ての変化が候補。** まず off/A を同じ条件で校正し、float が高速ループを使った回数、入口拒否と境界引渡しの回数、逆アセンブルと標本を採る。入口の分離、分岐時の検査費用、非インライン境界の維持を個別比較する。float の直接化を先に解決策と決めない。説明できない再現性ある悪化を残したまま製品既定にしない。

直接命令の追加は実行体と命令キャッシュの負担を増やし得る（**※推測**）。strip 有無と CPU 設定を揃えてファイルサイズを測り、必要に応じてシンボル版で命令末尾の間接分岐が統合されていないか確認する。ラベルつき switch の記法だけで機械語の分岐複製を保証したと扱わない。実行体増加の上限案は第12節の1%以内とする。

Linux・macOS での E2 の速度・実行検証は実施前（後に実施済み）。クロスコンパイル成功を実機成功としない。x86_64 と arm64 で分岐配置の効果が同じとは断定しない。OSごとに A/A 校正と off/A 比較を行い、非対応機では未検証と明示する。今回選んだ A に対し、E1 で遅かった末尾呼出し B を自動的に再採用しない。

## 12. 利用者の判断が要る点

以下だけを追加判断の対象とする。debug=true 対応、counted/worker の維持、正本を変えないことは依頼済みの確定条件である。

| 判断 | 選択肢 | 推奨と理由 |
| --- | --- | --- |
| 直接実行の範囲 | 第3節の候補を段階追加／全 OpKind を再実装 | 第3節を上限候補とし、他は既存処理。追加は頻度と差分試験で判断 |
| 製品既定にする条件 | 一部改善で採用／対象外の悪化解消後／OS別の限定採用 | 下記の具体案で製品既定 debug=true を評価。数値は推奨案であり、承認・達成済みではない |
| OS の受入範囲 | Windowsのみ先行／3 OS実機まで待つ／OS別に有効化 | 検証済み OS ごとに有効化を判断。Linux・macOS 未検証を全OS合格に含めない |

### 製品既定にする数値条件の案

`docs/plans/VM_PERFORMANCE_PLAN.md:185–206` の採用基準と A/A 校正を引き継ぐ。通常8項目だった個別悪化判定を、今回の18カーネルにも適用する提案である。18項目は `scripts/benchmark-runtime.py:80–100` の CASES（arithmetic、stacks、calls、variables、loops、plus-loop、extended、float、empty-loop、execute、value-fetch、value-to、value-plus-to、locals-read、locals-uninitialized、variable-traffic、constant-literal、emulator-like）を使う。対象・対象外の分類、入力・反復数は候補比較前に固定し、結果を見て除外しない。CATCH 専用項目も別に測り、幾何平均で個別の悪化を隠さない。

| 項目 | 推奨する具体値・判定方法 |
| --- | --- |
| 製品条件 | 同じ最適化・CPU・機能・strip 条件の debug=true 製品ビルドで off/D を比較。debug=false は補助結果とし、true の不合格を相殺しない |
| A/A 校正 | 同一実行体を A1/A2 として交互に測る独立2系列。各系列はウォームアップ除外後7試行。δ_i = 100×絶対中央値差÷小さい中央値の2系列中の最大。各項目 δ_i ≤ 2% を候補比較の前提とし、超過時は環境・反復数を見直して校正し直す |
| 最低改善 | 整数演算（arithmetic）と LOOP（loops）がそれぞれ10%以上の時間短縮、かつ2δ_iを超える。独立2系列とも満たす。E1 の約2倍を製品の必須値にはしない |
| 18カーネルの個別悪化 | 対象外 float を含め、各項目の時間増加は max(3%, 2δ_i) 以内を目安とする。δ_i ≤ 2% の前提では許容値は3～4%。超過した項目は独立2系列で再確認し、両系列で超過なら不採用。対象内にも同じ悪化判定を適用。対象外の平均だけでは判定しない |
| CATCH | 成功・深い入れ子・動的 CATCH は時間増5%以内、THROW/FAST-THROW は10%以内。各専用項目で校正し独立2系列を確認。18項目と重なる場合は厳しい方の上限を適用 |
| 実行体・メモリー | 同条件の Windows/Linux 通常版で実行ファイル増加を各1%以内。採用対象の macOS にも同じ上限を提案。State/CallFrame サイズ、既存スタック容量、追加ヒープ割当ては増やさない。非 counted ループの命令数・バイト数を併記 |
| Arduboy の実ゲーム | `.work/vm-speed/measure-arduboy.py` と同じ ROM・入力・サイクル数で、エミュレーターの1秒あたりのサイクル数を10%以上増やし、かつ2δ_iを超えることを独立2系列で確認する。画面・音声の結果（スナップショット）も一致させる。今のエミュレーターは実機の約0.2%の速さ（`docs/development/HANDOFF.md` の 2026-11-29 の節）なので、フレーム時間（60 fps）の目標は置かない |
| 実例の悪化 | Arduboy の別ゲームと LOGO/CHIP-8 の固定実例は時間増 max(3%, 2δ_i) 以内を同じ2系列で判定。起動・資産生成と定常実行を分ける。フレーム待機込みの fps だけでは速さを判定しない |

実ゲームの10%の条件は今回の追加提案で、既存計画の確定基準や実測値ではない。ゲーム・計測区間・ホスト環境を固定するまでは合否を出さない。CPU 時間の A/A と、フレーム時間の分布は別に記録する。Windows/Linux/macOS は検証済み OS ごとに採否を判断し、未検証を合格に数えない。

**2026-11-29 レモンの決定：上の「製品既定にする数値条件の案」を、E2-3 の合否の基準として承認した。** 方式（第2節の案 D）と段階（第10節）は、Claude の判断でこの文書のとおり進める。

**2026-11-29 レモンの決定（案 A）：** 遅くなったかどうかの判定は、高速ループを入れた同じ実行ファイルの中で、実行のときに高速ループを止める指定（`--no-fast-loop`）を使って on と off を比べ、この比較に上の「18カーネルの個別悪化」と CATCH の上限を当てはめる。高速ループのないビルドとの比較は記録するが、合否には使わない。理由：高速ループを通らない float が、ビルドを変えただけで 1.19倍から 0.89倍まで動いた（`.work/vm-speed/e2/s1-150m.json`、`s1b-150m.json`）。ビルドごとのコードの配置の揺らぎ（※推測）で判定がぶれるのを避ける。速くなる条件（arithmetic・loops の10%）と Arduboy の条件も、同じ実行ファイルの on と off で判定する。`--no-fast-loop` を製品に残すか、利用者向けの文書に載せるかは、別に決める。

上の基準を承認したことは、製品採用の承認ではない。採否は E2-3 の測定結果で決める。今回行ったのはコードの静的確認と本書の改訂のみで、ビルド・差分試験・速度測定は実施前（後に実施済み）である。


## 13. Stage 7：軽量命令と呼出し境界

既存の `runOperationsLoop` の switch は変更しない。以下は `runHot` に限定した監査であり、実行後の `halted`・counted 状態・コード範囲・スタックスライスの再確認を省く根拠を示す。入口では従来どおり counted/worker を除外する。各操作の既存の検査と部分消費順序は維持し、失敗時は `finish` で深さと次 PC を同期して `failed_pc` とバックトレースを従来経路に引き渡す。

| Op | 読むもの | 書くもの | 同期と再確認を省ける根拠 |
| --- | --- | --- | --- |
| `to_r` | データ頂上、return容量 | data/return深さ、return要素 | data_depthだけ同期。pop後のreturn容量検査も既存通り。ホスト呼出しなし |
| `from_r` | return深さ・頂上、data容量 | return/data深さ、data要素 | data_depthだけ同期。returnを先に消費する順序も維持 |
| `r_fetch` | return頂上、data容量 | data深さ・要素 | data_depthだけ同期。フレーム・コード・sliceは不変 |
| `cfetch` | data頂上、論理メモリー範囲・1 byte | data深さ・要素 | data_depthだけ同期。既存memoryAddressを実行 |
| `cstore` | dataのaddress/value、メモリー範囲 | data深さ、1 byte、アドレス登録情報 | data_depthだけ同期。登録通知はメタデータ更新のみでホスト呼出しなし |
| `f_add` | float頂上2つ | float深さ・要素 | fastPrimitiveを直接呼ぶ。float以外の同期不要。pop順序と部分underflowを維持 |
| `f_sub` | float頂上2つ | float深さ・要素 | 同上 |
| `f_mul` | float頂上2つ | float深さ・要素 | 同上 |
| `f_div` | float頂上2つ | float深さ・要素 | 同上。既存の浮動小数点除算の挙動をそのまま使用 |
| `f_dup` | float頂上・容量 | float深さ・要素 | fpeek/fpushの検査を維持。他の状態は不変 |
| `f_drop` | float深さ | float深さ | fpopの検査を維持。他の状態は不変 |
| `f_swap` | float深さ・頂上2つ | float要素 | requireFloatDepthを維持。他の状態は不変 |
| `f_over` | float深さ・上から2番目・容量 | float深さ・要素 | fpeek/fpushの検査を維持。他の状態は不変 |
| `float_literal` | Opのビット列、float容量 | float深さ・要素 | bitsFloatとfpushを直接実行。data_depth同期不要 |
| `execution_token` | Op.value、data容量 | data深さ・要素 | data_depthだけ同期。単なるセルpushでxtの追加検証は元々ない |
| `counted_string` | Op.value、data容量 | data深さ・要素 | data_depthだけ同期。文字列アドレスの追加検証は元々ない |
| `string_literal` | 長さbyte・メモリー範囲・data容量 | data深さ・要素 | data_depthだけ同期。address検査、address push、length pushの順序を維持 |
| `store_value` | wordId/word、型別stack、address/容量 | 型別深さ、メモリー、アドレス登録情報、文字列heap管理情報 | data_depthだけ同期。除外builtin検査も既存実装を使用。string_valueのstoreはheap/登録情報を更新するが、words/code、Running、stack slice、counted設定、haltedを変更せず、ホスト呼出しなし |
| `add_value` | wordId/word、既存値、型別stack | 型別深さ、メモリー、登録情報、文字列heap管理情報 | data_depthだけ同期。addToValueを使用して型・範囲・除外検査を維持。string_valueも上と同じ。失敗時のthrow_code更新は許容し、直ちに失敗経路へ戻す |

監査元は `State.fastPrimitive`、`State.fastSlowOperation`、`words_stack`、`words_memory`、`words_float`、`string_values`、`dynamic_strings`、`heap_memory`、`address_registry`。これらの命令は `halted`、countedActiveの入力、code/words、Running、data_stack sliceを書かない。メモリーへの書込みとStateのコード配列は別の領域である。新しいホストコールを追加する際はこの監査をやり直す。

### 呼出し・VALUE・CATCH

`enterColon` はPCをRunningへ書く前の値から保存フレームを作り、calleeのRunning値をそのままeligibleへ渡す。`leaveColon` はローカル値に対して既存のreturnToCallerをインライン実行し、復帰した値を使って検査してからRunningへ戻す。returnToCallerはlocals_frameの読出し後にcallerのRunning全体で置き換えるため、変更前のRunning全体を読む必要はない。

`.call` の VALUE はwordId検査後、readCellで範囲を検査してからpushする。FVALUEもreadFloat→fpush、FCONSTANTはbitsFloat→fpushで、既存executeWordModeと同じ順序を保つ。組込み番号がCSV-QUOTE/CSV-SEPARATORに当たる場合の機能除外検査も保持する。軽量primitiveはすべて専用caseで処理するため、残る汎用経路はfastSlowOperationを直接呼び、旧slowOperationのprimitive再振分けを除去する。

CATCHは既存ループでもfast loopでも同じenterCatchを使う。CatchContextはnext_name配列を含むCatchFrameを値として保存するため、大きなコピーがある。これは双方で必要な共通費用であり、提示されたmemcpyの標本だけからfast loop固有の遅延原因とは断定できない。fast loop固有の追加処理は、入口でdata/loop深さとPCを同期し、汎用処理から戻るたびにRunning・data/loop深さ・sliceを読み直し、halted/counted/eligibleを検査して範囲を再計算すること、ならびにcallee EXITでleaveColonを呼ぶことである。

直接colon xtのCATCH/CATCH-NOBTで呼出し容量がある場合だけ、既存fastSlowOperation→enterCatchを呼び、Runningのローカル値でcalleeを受け取る。ここではホスト呼出しも辞書変更もなく、loop深さ・stack slice・halted/countedを再確認する必要はない。eligible検査は残す。deferred xt、非colon、xt不正、容量不足は従来の汎用経路へ送る。CatchContextと復帰時の0 push、THROW処理は共通実装を維持する。各費用が実測の悪化にどの程度寄与したかは未確定であり、速度改善を達成したとは扱わない。

### DO/LOOP と Linux

DOの通常fallthroughとLOOP終了時は、入口で末尾EXITを確認しており、現在の命令の次も同じ範囲内にある。これらのfallthroughで重複していた範囲検査を省き、実際にjumpする場合の検査は維持した。LOOPの後方jumpでは正本コードを試験で書換え可能なので範囲検査を削除しない。loop frameの特殊modeのhandoffも維持する。

Linuxのempty-loopでは通常LOOP反復の後方jump検査は残る。Windowsの逆アセンブルはLinuxの分岐配置・レジスター割当てを証明しない。callsは呼出し境界の修正対象だが、variablesの既存の直接push経路には削除できる汎用復帰処理がない。Linuxの+24%/+6.4%/+8.0%の原因を特定したとは扱わず、修正後のClaudeの測定で再評価する。


## 14. Stage 8：colon と CATCH の通常経路

`runOperationsLoop` の switch は変更しない。`enterColon` と `leaveColon` は fast loop にインライン展開する。コード配列そのものは呼出し前後で同じであり、callee ごとにスライスを作り直さない。分岐先の検証に使う word 単位の start/end は更新する。範囲外 PC、末尾 EXIT のない定義、容量不足は引き続き既存のエラー／handoff 経路へ渡す。

通常復帰は `returnToCaller` と同じ順序で locals を解放し、frame/call 深さと Running を復元する。ただし data/loop 深さは dispatch のローカル値を保持する。CATCH の復帰も continuation を外し、backtrace suppression と call 深さを戻して、ローカル data 深さに対して容量検査付きで 0 を push する。push が失敗した場合は復帰済み Running と未増加の data 深さを finish へ渡す。通常復帰では halted/counted に影響する処理はない。

直接 colon xt の CATCH/CATCH-NOBT は `fastSlowOperation` を経由せず、共通 `enterCatch` を呼ぶ。dynamic xt、容量不足などの経路は既存処理を維持し、その経路から入った colon の正常復帰も上記のインライン処理を使う。共通 `enterCatch` では、直接 colon で容量がある場合、CatchContext を continuation の保存先に直接構築する。next_name は長さの外側も含めて全配列を保存する。ローカル context から continuation へのコピーを不要にするための変更であり、既存ループにも適用する。その他の xt や容量エラーでは従来の context とエラー処理を使用する。

float 二項演算は演算中の float 深さをローカルに置く。２回の pop と push の各検査を残し、成功時の深さ書戻しを最後の１回にする。２回目の pop で underflow になった場合も、先に消費した１要素を復元しない。float_literal は従来の容量検査付き fpush をインライン実行する。cell VALUE の add_value は readCell→ローカル pop→writeCell とし、型別のその他の VALUE は既存 addToValue を使う。除外 builtin、wordId、メモリー範囲、書込み通知も維持する。

DO/LOOP のジャンプ先検証、loop mode の判定、および fetch/store の論理メモリー検証は削除しない。Linux のコード配置やレジスター割当てが実測悪化の原因かどうかは、逆アセンブルだけでは確定しない。Stage 8 の生成コード、差分試験、検証ログの詳細は `.work/vm-speed/e2/S8-notes.md` に記録する。速度の合否は別途測定する。

## 15. Stage 9：網羅的dispatchと境界の選択

runHotの末尾はelseで残りのOpKindを受けていた。Linux x86_64の生成コードでは、この形が各命令末尾にタグ上限の比較・条件ジャンプと7bitマスクを残していた。残りの正当なタグをすべて明示してswitchを網羅的にすると、これらの余分な処理が消えた。正本OpKind、タグ番号、画像形式は変えない。未知のタグを追加すると網羅性のコンパイル検査で更新漏れを検出できる。分岐先PCの検証、stack/memoryの検査は別物であり維持する。

セルstore_valueはwordId・除外builtin検査の後、ローカルpop→writeCellを行う。型付き・文字列VALUEは既存helperを使う。execution_tokenはliteralと同じ容量検査付きpushとし、xtの有効性検査をそのpushへ追加しない。

float二項演算は深さ0/1のエラーをまとめて検査する。どちらも既存の2 popは深さ0で終わり、要素には書き込まないため、その結果を明示してFloatStackUnderflowを返す。深さ2以上は同じ順序のa/bと演算式で結果を書き、最終深さを1回保存する。部分消費、除外builtinの検査順序は変えない。

空DO/?DO本体、長さ1〜2のcolon EXECUTE、CATCH/CATCH-NOBTの全入口を既存ループへ引き渡す方針は検討したが、採用しなかった。引き渡すと `src/forth.zig` の `use_fast = false;` により、その実行が終わるまで高速ループへ戻らず、後続の実プログラムでも高速ループの利点を失うためである。

これらは段階⑧と同じ経路で実行する。空DO/?DOに専用のadmission判定を置かず、短いcolon EXECUTEも通常の高速colon呼出し・復帰を使う。CATCH/CATCH-NOBTの直接入口（builtin/call_builtin）では、colon xtかつ呼出し容量がある場合、段階⑧と同じ判定でfastSlowOperationを経由せずenterCatch(false, ...)を直接呼ぶ。eligibleでなければhotHandoffへ渡し、継続時にはrangeを更新する。その他の入口とcall/EXECUTE/SYNONYM/DEFER経由は既存の共通処理を利用して高速ループ内で継続する。共通enterCatchとCatchContextは変更しない。エラー、停止、範囲外PCなどに対する従来の境界検査は維持する。

主な性能の合否基準は、Arduboyのゲームなど実際のプログラムで高速ループが速いこととする。EXECUTE・CATCHのマイクロベンチマークは従来の上限を超えてもよい。S9差分試験は既存ループとの状態・エラー比較を維持し、該当ケースでは引き渡し回数0も確認する。BYEによる停止境界は従来どおり扱う。

runHot/runOperationsLoopの先頭を64バイト境界に指定する。後者は共通の配置変更であり、既存ループの命令本体は変えない。機械語、各単独試作の採否、試験、短縮計時は `.work/vm-speed/e2/S9-notes.md` に記録する。CPU内部の機構の寄与分解と正式な合否は、この時点では確かめておらず（正式な合否は後に合格。寄与分解は、確認できない（当時の機械の状態を再現できない））、短縮比較を正式測定に読み替えない。

## 16. E2-3 の測定結果と採用

### 測定方法と記録の範囲

同じ実行ファイル（`-Doptimize=fast -Dcpu=baseline -Dfast-loop=on`）の通常実行（on）と `--no-fast-loop`（off）を比較した。独立2系列、各7回の中央値を使い、Windows は CPU 4、Linux は CPU 2 に固定した。道具は `.work/vm-speed/e2/bench/e2bench.py` と `arduboy-bench.py`（git 管理外）。Windows の CPU 時間は15.6 ms刻みである。

以下は Claude が確認した測定・試験結果と、2026-11-29〜30の利用者の決定を記録したもの。本節の追記では試験・時間の測定を行っていない。作業の経緯は `.work/vm-speed/e2/S7-notes.md`、`S8-notes.md`、`S9-notes.md` にある。段階⑨の最初の版と、その後に引渡し方針を戻した採用版（`605b735`）を区別する。

### 採用基準と決定

| 日付 | 利用者の決定 |
| --- | --- |
| 2026-11-29（案 A） | 第12節のとおり、同じ実行ファイルの on と off で合否を判定する。ビルドどうしの比較は記録するが、合否には使わない |
| 2026-11-30 | 主な基準は実際のプログラムの速さで、Arduboy の実際のゲームで on が off より速いこと。EXECUTE・CATCH の系統のマイクロベンチマークは上限超過を認め、数値を記録する。その他は通常 +3%、THROW の系統 +10%を上限とする |
| 2026-11-30 | empty-loop も上限超過を認め、数値を記録する |
| 2026-11-30 | 段階⑨（`605b735`）を採用する。Windows・Linux とも上の基準で合格 |

段階⑦〜⑨で EXECUTE・CATCH の固定費は直接は消せなかった。段階⑨の最初の版は空 DO・短い EXECUTE・CATCH を既存ループへ引き渡して上限を満たしたが、引渡し後は `src/forth.zig` の `use_fast = false` により、その実行の終わりまで高速ループへ戻らない。実際のプログラムで高速ループが使われなくなるため、この版は採用しなかった。空の DO LOOP は実際のプログラムで時間の大部分を占めることが少なく、主な基準の Arduboy は Windows・Linux とも +34〜37%だったため、empty-loop も超過を認めた。

### 段階⑨の全測定結果

マイクロベンチマークの on/off は CPU 時間の中央値（ms）。時間増減はログの `change` を転記し、負は短縮、正は悪化を表す。δ はログの `delta`、旧上限はログの `limit` であり、旧上限への適合を今回の合格と読み替えない。上限超過を認めた項目も省略しない。

#### Windows・段階⑨

元データ：`.work/vm-speed/e2/bench/win-s9-run.log`。

系列1。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 625.0 | 2093.8 | -70.15% | 0.75% | 3.00% |
| stacks | 1312.5 | 2578.1 | -49.09% | 0.00% | 3.00% |
| calls | 2437.5 | 3046.9 | -20.00% | 0.65% | 3.00% |
| variables | 1281.2 | 1375.0 | -6.82% | 0.00% | 3.00% |
| loops | 484.4 | 1375.0 | -64.77% | 3.23% | 6.45% |
| plus-loop | 328.1 | 812.5 | -59.62% | 1.92% | 3.85% |
| extended | 750.0 | 2609.4 | -71.26% | 0.00% | 3.00% |
| float | 750.0 | 1296.9 | -42.17% | 0.00% | 3.00% |
| empty-loop | 187.5 | 187.5 | +0.00% | 8.33% | 16.67% |
| execute | 1437.5 | 1328.1 | +8.24% | 0.00% | 3.00% |
| value-fetch | 546.9 | 1187.5 | -53.95% | 1.33% | 3.00% |
| value-to | 968.8 | 1156.2 | -16.22% | 1.37% | 3.00% |
| value-plus-to | 921.9 | 1281.2 | -28.05% | 0.00% | 3.00% |
| locals-read | 3515.6 | 5078.1 | -30.77% | 0.31% | 3.00% |
| locals-uninitialized | 4343.8 | 6453.1 | -32.69% | 0.36% | 3.00% |
| variable-traffic | 2328.1 | 3140.6 | -25.87% | 0.67% | 3.00% |
| constant-literal | 609.4 | 1343.8 | -54.65% | 0.00% | 3.00% |
| emulator-like | 19343.8 | 24171.9 | -19.97% | 0.40% | 3.00% |
| catch-success | 1328.1 | 1078.1 | +23.19% | 2.41% | 5.00% |
| catch-nested-64 | 968.8 | 781.2 | +24.00% | 0.00% | 5.00% |
| catch-nested-256 | 1375.0 | 1109.4 | +23.94% | 0.00% | 5.00% |
| catch-execute | 2546.9 | 2296.9 | +10.88% | 1.23% | 5.00% |
| catch-defer | 1687.5 | 1421.9 | +18.68% | 1.10% | 5.00% |
| catch-synonym | 968.8 | 843.8 | +14.81% | 1.64% | 5.00% |
| catch-throw | 1218.8 | 1218.8 | +0.00% | 1.28% | 10.00% |
| catch-fast-throw | 1156.2 | 1156.2 | +0.00% | 1.35% | 10.00% |
| catch-nobt-throw | 2890.6 | 2828.1 | +2.21% | 4.52% | 10.00% |

系列2。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 625.0 | 2015.6 | -68.99% | 2.56% | 5.13% |
| stacks | 1281.2 | 2500.0 | -48.75% | 1.22% | 3.00% |
| calls | 2453.1 | 3078.1 | -20.30% | 0.64% | 3.00% |
| variables | 1312.5 | 1390.6 | -5.62% | 0.00% | 3.00% |
| loops | 500.0 | 1406.2 | -64.44% | 1.12% | 3.00% |
| plus-loop | 328.1 | 812.5 | -59.62% | 1.92% | 3.85% |
| extended | 765.6 | 2640.6 | -71.01% | 0.00% | 3.00% |
| float | 750.0 | 1328.1 | -43.53% | 2.41% | 4.82% |
| empty-loop | 203.1 | 203.1 | +0.00% | 0.00% | 3.00% |
| execute | 1437.5 | 1328.1 | +8.24% | 1.09% | 3.00% |
| value-fetch | 546.9 | 1171.9 | -53.33% | 0.00% | 3.00% |
| value-to | 968.8 | 1156.2 | -16.22% | 1.61% | 3.23% |
| value-plus-to | 921.9 | 1281.2 | -28.05% | 1.22% | 3.00% |
| locals-read | 3500.0 | 5093.8 | -31.29% | 0.31% | 3.00% |
| locals-uninitialized | 4328.1 | 6468.8 | -33.09% | 0.24% | 3.00% |
| variable-traffic | 2343.8 | 3140.6 | -25.37% | 0.50% | 3.00% |
| constant-literal | 625.0 | 1359.4 | -54.02% | 0.00% | 3.00% |
| emulator-like | 19390.6 | 24125.0 | -19.62% | 0.24% | 3.00% |
| catch-success | 1312.5 | 1062.5 | +23.53% | 1.47% | 5.00% |
| catch-nested-64 | 953.1 | 765.6 | +24.49% | 2.04% | 5.00% |
| catch-nested-256 | 1359.4 | 1109.4 | +22.54% | 0.00% | 5.00% |
| catch-execute | 2562.5 | 2265.6 | +13.10% | 1.23% | 5.00% |
| catch-defer | 1671.9 | 1437.5 | +16.30% | 0.00% | 5.00% |
| catch-synonym | 953.1 | 843.8 | +12.96% | 0.00% | 5.00% |
| catch-throw | 1203.1 | 1203.1 | +0.00% | 0.00% | 10.00% |
| catch-fast-throw | 1250.0 | 1156.2 | +8.11% | 8.11% | 10.00% |
| catch-nobt-throw | 2859.4 | 2812.5 | +1.67% | 0.00% | 10.00% |

| Arduboy 系列 | on c/s | off c/s | 速度向上 | δ | 最終状態 |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 39881 | 29200 | +36.58% | 0.23% | 一致 |
| 2 | 37797 | 28266 | +33.72% | 0.13% | 一致 |

#### Linux・段階⑨

元データ：`.work/vm-speed/e2/bench/linux-s9-run.log`。

系列1。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1093.7 | 2181.5 | -49.86% | 0.10% | 3.00% |
| stacks | 2102.4 | 3263.7 | -35.58% | 0.04% | 3.00% |
| calls | 3900.7 | 4193.6 | -6.98% | 0.04% | 3.00% |
| variables | 1988.9 | 2200.5 | -9.62% | 0.38% | 3.00% |
| loops | 961.3 | 1527.5 | -37.07% | 0.10% | 3.00% |
| plus-loop | 581.6 | 959.9 | -39.41% | 0.04% | 3.00% |
| extended | 1417.2 | 2997.6 | -52.72% | 0.07% | 3.00% |
| float | 871.5 | 1515.2 | -42.48% | 0.05% | 3.00% |
| empty-loop | 289.0 | 236.5 | +22.20% | 0.11% | 3.00% |
| execute | 2182.6 | 1641.4 | +32.97% | 0.06% | 3.00% |
| value-fetch | 1090.1 | 1918.1 | -43.17% | 0.16% | 3.00% |
| value-to | 1518.4 | 1727.6 | -12.11% | 0.56% | 3.00% |
| value-plus-to | 1254.1 | 1979.1 | -36.63% | 0.08% | 3.00% |
| locals-read | 5638.8 | 7048.7 | -20.00% | 0.10% | 3.00% |
| locals-uninitialized | 7036.0 | 9057.1 | -22.31% | 0.05% | 3.00% |
| variable-traffic | 3507.7 | 4503.9 | -22.12% | 0.08% | 3.00% |
| constant-literal | 1155.6 | 1512.8 | -23.61% | 0.02% | 3.00% |
| emulator-like | 26803.6 | 34215.6 | -21.66% | 0.02% | 3.00% |
| catch-success | 1756.1 | 1570.2 | +11.84% | 0.68% | 5.00% |
| catch-nested-64 | 1456.1 | 1129.4 | +28.92% | 0.81% | 5.00% |
| catch-nested-256 | 2199.4 | 1643.3 | +33.84% | 0.74% | 5.00% |
| catch-execute | 3662.4 | 3372.9 | +8.58% | 0.13% | 5.00% |
| catch-defer | 2282.9 | 2031.3 | +12.39% | 0.15% | 5.00% |
| catch-synonym | 1354.0 | 1254.3 | +7.95% | 0.28% | 5.00% |
| catch-throw | 1698.4 | 1693.9 | +0.27% | 0.27% | 10.00% |
| catch-fast-throw | 1627.5 | 1631.3 | -0.23% | 0.07% | 10.00% |
| catch-nobt-throw | 4029.6 | 3994.3 | +0.89% | 1.61% | 10.00% |

系列2。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1094.2 | 2182.0 | -49.85% | 0.04% | 3.00% |
| stacks | 2102.6 | 3264.6 | -35.59% | 0.04% | 3.00% |
| calls | 3901.3 | 4189.9 | -6.89% | 0.03% | 3.00% |
| variables | 1989.6 | 2211.1 | -10.02% | 0.39% | 3.00% |
| loops | 963.2 | 1529.0 | -37.00% | 0.03% | 3.00% |
| plus-loop | 581.3 | 960.2 | -39.46% | 0.13% | 3.00% |
| extended | 1417.3 | 2999.7 | -52.75% | 0.01% | 3.00% |
| float | 871.5 | 1515.5 | -42.49% | 0.08% | 3.00% |
| empty-loop | 289.1 | 236.4 | +22.27% | 0.07% | 3.00% |
| execute | 2185.3 | 1641.4 | +33.14% | 0.21% | 3.00% |
| value-fetch | 1090.6 | 1917.0 | -43.11% | 0.16% | 3.00% |
| value-to | 1514.6 | 1719.9 | -11.94% | 0.23% | 3.00% |
| value-plus-to | 1254.6 | 1980.0 | -36.64% | 0.19% | 3.00% |
| locals-read | 5640.6 | 7042.7 | -19.91% | 0.22% | 3.00% |
| locals-uninitialized | 7045.4 | 9062.7 | -22.26% | 0.02% | 3.00% |
| variable-traffic | 3506.1 | 4507.2 | -22.21% | 0.08% | 3.00% |
| constant-literal | 1155.3 | 1513.1 | -23.65% | 0.03% | 3.00% |
| emulator-like | 26800.9 | 34231.4 | -21.71% | 0.05% | 3.00% |
| catch-success | 1755.1 | 1642.8 | +6.84% | 4.64% | 5.00% |
| catch-nested-64 | 1468.7 | 1126.0 | +30.44% | 0.35% | 5.00% |
| catch-nested-256 | 2204.1 | 1640.9 | +34.32% | 0.95% | 5.00% |
| catch-execute | 3664.2 | 3399.1 | +7.80% | 0.37% | 5.00% |
| catch-defer | 2268.8 | 2031.9 | +11.66% | 1.11% | 5.00% |
| catch-synonym | 1353.0 | 1253.2 | +7.97% | 0.11% | 5.00% |
| catch-throw | 1696.1 | 1696.8 | -0.04% | 2.92% | 10.00% |
| catch-fast-throw | 1629.3 | 1634.3 | -0.31% | 0.29% | 10.00% |
| catch-nobt-throw | 3994.6 | 3966.2 | +0.72% | 0.96% | 10.00% |

| Arduboy 系列 | on c/s | off c/s | 速度向上 | δ | 最終状態 |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 25385 | 18705 | +35.71% | 0.04% | 一致 |
| 2 | 25382 | 18710 | +35.66% | 0.03% | 一致 |

Arduboy は1943の ROM、160,001サイクルで測定し、最終状態は全系列で一致した。Windows は +36.58% / +33.72%、Linux は +35.71% / +35.66%。Windows の絶対の速さは約40,000サイクル/秒で、16 MHz の約0.25%である。

上限超過を認めた項目は、Windows の execute（+8.24%）と CATCH 成功系（+10.9〜24.5%）、Linux の execute（約+33%）、empty-loop（約+22.2%）、CATCH 成功系（+6.8〜34.3%）。THROW の系統は Windows が0〜+8.11%、Linux が−0.3〜+0.9%で、+10%以内だった。emulator-like は Windows が−19.97% / −19.62%、Linux が−21.66% / −21.71%だった。

### 段階⑦・⑧の比較記録（合否には使わない）

表の単位・符号・δ・旧上限は段階⑨の表と同じ。Linux の段階⑧は12カーネルで停止しており、残りのカーネル、CATCH と Arduboy は未測定である。

#### Windows・段階⑦

元データ：`.work/vm-speed/e2/bench/win-s7-run.log`。

系列1。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 937.5 | 1984.4 | -52.76% | 0.00% | 3.00% |
| stacks | 1468.8 | 2546.9 | -42.33% | 0.62% | 3.00% |
| calls | 2812.5 | 3000.0 | -6.25% | 0.52% | 3.00% |
| variables | 1296.9 | 1437.5 | -9.78% | 0.00% | 3.00% |
| loops | 578.1 | 1265.6 | -54.32% | 0.00% | 3.00% |
| plus-loop | 390.6 | 765.6 | -48.98% | 0.00% | 3.00% |
| extended | 984.4 | 2437.5 | -59.62% | 1.59% | 3.17% |
| float | 750.0 | 1328.1 | -43.53% | 2.13% | 4.26% |
| empty-loop | 203.1 | 218.8 | -7.14% | 7.14% | 14.29% |
| execute | 1828.1 | 1265.6 | +44.44% | 6.17% | 12.35% |
| value-fetch | 562.5 | 1218.8 | -53.85% | 0.00% | 3.00% |
| value-to | 1140.6 | 1218.8 | -6.41% | 1.30% | 3.00% |
| value-plus-to | 1281.2 | 1375.0 | -6.82% | 0.00% | 3.00% |
| locals-read | 3968.8 | 5328.1 | -25.51% | 0.29% | 3.00% |
| locals-uninitialized | 4859.4 | 6640.6 | -26.82% | 0.47% | 3.00% |
| variable-traffic | 2390.6 | 3046.9 | -21.54% | 0.51% | 3.00% |
| constant-literal | 703.1 | 1312.5 | -46.43% | 2.22% | 4.44% |
| emulator-like | 20062.5 | 23656.2 | -15.19% | 0.86% | 3.00% |
| catch-success | 2015.6 | 1609.4 | +25.24% | 4.04% | 5.00% |
| catch-nested-64 | 1296.9 | 1015.6 | +27.69% | 1.54% | 5.00% |
| catch-nested-256 | 1859.4 | 1468.8 | +26.60% | 6.72% | 5.00% |
| catch-execute | 3875.0 | 3312.5 | +16.98% | 6.00% | 5.00% |
| catch-defer | 2328.1 | 1937.5 | +20.16% | 1.36% | 5.00% |
| catch-synonym | 1406.2 | 1171.9 | +20.00% | 3.45% | 5.00% |
| catch-throw | 1406.2 | 1390.6 | +1.12% | 2.22% | 10.00% |
| catch-fast-throw | 1312.5 | 1296.9 | +1.20% | 1.20% | 10.00% |
| catch-nobt-throw | 3296.9 | 3171.9 | +3.94% | 3.43% | 10.00% |

系列2。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 906.2 | 1718.8 | -47.27% | 1.82% | 3.64% |
| stacks | 1406.2 | 2421.9 | -41.94% | 0.00% | 3.00% |
| calls | 2671.9 | 2875.0 | -7.07% | 0.59% | 3.00% |
| variables | 1218.8 | 1375.0 | -11.36% | 0.00% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 1.30% | 3.00% |
| plus-loop | 359.4 | 734.4 | -51.06% | 4.35% | 8.70% |
| extended | 937.5 | 2250.0 | -58.33% | 0.00% | 3.00% |
| float | 703.1 | 1281.2 | -45.12% | 1.23% | 3.00% |
| empty-loop | 203.1 | 203.1 | +0.00% | 8.33% | 16.67% |
| execute | 1828.1 | 1265.6 | +44.44% | 1.25% | 3.00% |
| value-fetch | 515.6 | 1125.0 | -54.17% | 3.03% | 6.06% |
| value-to | 1078.1 | 1125.0 | -4.17% | 0.00% | 3.00% |
| value-plus-to | 1203.1 | 1281.2 | -6.10% | 0.00% | 3.00% |
| locals-read | 3718.8 | 4968.8 | -25.16% | 0.42% | 3.00% |
| locals-uninitialized | 4562.5 | 6296.9 | -27.54% | 0.75% | 3.00% |
| variable-traffic | 2265.6 | 2890.6 | -21.62% | 0.00% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 18125.0 | 22484.4 | -19.39% | 0.35% | 3.00% |
| catch-success | 2062.5 | 1484.4 | +38.95% | 8.20% | 5.00% |
| catch-nested-64 | 1234.4 | 1000.0 | +23.44% | 2.53% | 5.00% |
| catch-nested-256 | 1734.4 | 1390.6 | +24.72% | 4.49% | 5.00% |
| catch-execute | 3593.8 | 3140.6 | +14.43% | 11.30% | 5.00% |
| catch-defer | 2234.4 | 1828.1 | +22.22% | 2.14% | 5.00% |
| catch-synonym | 1281.2 | 1109.4 | +15.49% | 3.66% | 5.00% |
| catch-throw | 1421.9 | 1343.8 | +5.81% | 4.60% | 10.00% |
| catch-fast-throw | 1296.9 | 1312.5 | -1.19% | 1.22% | 10.00% |
| catch-nobt-throw | 3203.1 | 3234.4 | -0.97% | 3.50% | 10.00% |

| Arduboy 系列 | on c/s | off c/s | 速度向上 | δ | 最終状態 |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 37148 | 30157 | +23.18% | 0.46% | 一致 |
| 2 | 38019 | 30453 | +24.84% | 0.68% | 一致 |

#### Windows・段階⑧

元データ：`.work/vm-speed/e2/bench/win-s8-run.log`。

系列1。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 875.0 | 1906.2 | -54.10% | 1.82% | 3.64% |
| stacks | 1390.6 | 2421.9 | -42.58% | 0.00% | 3.00% |
| calls | 2203.1 | 2859.4 | -22.95% | 1.64% | 3.28% |
| variables | 1234.4 | 1375.0 | -10.23% | 1.28% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 0.00% | 3.00% |
| plus-loop | 375.0 | 734.4 | -48.94% | 0.00% | 3.00% |
| extended | 937.5 | 2375.0 | -60.53% | 0.66% | 3.00% |
| float | 718.8 | 1281.2 | -43.90% | 0.00% | 3.00% |
| empty-loop | 203.1 | 218.8 | -7.14% | 0.00% | 3.00% |
| execute | 1312.5 | 1250.0 | +5.00% | 1.25% | 3.00% |
| value-fetch | 531.2 | 1140.6 | -53.42% | 0.00% | 3.00% |
| value-to | 1078.1 | 1125.0 | -4.17% | 0.00% | 3.00% |
| value-plus-to | 875.0 | 1281.2 | -31.71% | 0.00% | 3.00% |
| locals-read | 3296.9 | 5031.2 | -34.47% | 0.31% | 3.00% |
| locals-uninitialized | 4125.0 | 6234.4 | -33.83% | 0.25% | 3.00% |
| variable-traffic | 2281.2 | 2890.6 | -21.08% | 0.68% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 17984.4 | 22671.9 | -20.68% | 0.09% | 3.00% |
| catch-success | 1250.0 | 1031.2 | +21.21% | 1.25% | 5.00% |
| catch-nested-64 | 921.9 | 750.0 | +22.92% | 1.72% | 5.00% |
| catch-nested-256 | 1312.5 | 1078.1 | +21.74% | 1.47% | 5.00% |
| catch-execute | 2578.1 | 2218.8 | +16.20% | 0.00% | 5.00% |
| catch-defer | 1625.0 | 1390.6 | +16.85% | 0.00% | 5.00% |
| catch-synonym | 921.9 | 812.5 | +13.46% | 1.69% | 5.00% |
| catch-throw | 1187.5 | 1171.9 | +1.33% | 1.33% | 10.00% |
| catch-fast-throw | 1140.6 | 1125.0 | +1.39% | 1.39% | 10.00% |
| catch-nobt-throw | 2765.6 | 2781.2 | -0.56% | 0.56% | 10.00% |

系列2。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 859.4 | 1890.6 | -54.55% | 0.83% | 3.00% |
| stacks | 1390.6 | 2421.9 | -42.58% | 0.65% | 3.00% |
| calls | 2203.1 | 2828.1 | -22.10% | 1.10% | 3.00% |
| variables | 1234.4 | 1375.0 | -10.23% | 1.28% | 3.00% |
| loops | 546.9 | 1218.8 | -55.13% | 2.94% | 5.88% |
| plus-loop | 375.0 | 734.4 | -48.94% | 0.00% | 3.00% |
| extended | 937.5 | 2359.4 | -60.26% | 0.67% | 3.00% |
| float | 718.8 | 1281.2 | -43.90% | 1.23% | 3.00% |
| empty-loop | 203.1 | 218.8 | -7.14% | 0.00% | 3.00% |
| execute | 1296.9 | 1250.0 | +3.75% | 0.00% | 3.00% |
| value-fetch | 531.2 | 1140.6 | -53.42% | 0.00% | 3.00% |
| value-to | 1078.1 | 1125.0 | -4.17% | 1.47% | 3.00% |
| value-plus-to | 875.0 | 1281.2 | -31.71% | 0.00% | 3.00% |
| locals-read | 3296.9 | 5062.5 | -34.88% | 1.57% | 3.13% |
| locals-uninitialized | 4125.0 | 6218.8 | -33.67% | 0.25% | 3.00% |
| variable-traffic | 2281.2 | 2890.6 | -21.08% | 0.00% | 3.00% |
| constant-literal | 671.9 | 1250.0 | -46.25% | 0.00% | 3.00% |
| emulator-like | 17906.2 | 22593.8 | -20.75% | 0.09% | 3.00% |
| catch-success | 1265.6 | 1046.9 | +20.90% | 1.25% | 5.00% |
| catch-nested-64 | 937.5 | 750.0 | +25.00% | 1.69% | 5.00% |
| catch-nested-256 | 1312.5 | 1078.1 | +21.74% | 1.47% | 5.00% |
| catch-execute | 2578.1 | 2203.1 | +17.02% | 0.61% | 5.00% |
| catch-defer | 1609.4 | 1406.2 | +14.44% | 1.12% | 5.00% |
| catch-synonym | 937.5 | 828.1 | +13.21% | 1.69% | 5.00% |
| catch-throw | 1171.9 | 1187.5 | -1.32% | 1.33% | 10.00% |
| catch-fast-throw | 1125.0 | 1125.0 | +0.00% | 0.00% | 10.00% |
| catch-nobt-throw | 2781.2 | 2812.5 | -1.11% | 0.56% | 10.00% |

| Arduboy 系列 | on c/s | off c/s | 速度向上 | δ | 最終状態 |
| --- | ---: | ---: | ---: | ---: | --- |
| 1 | 40133 | 30305 | +32.43% | 0.16% | 一致 |
| 2 | 40154 | 30313 | +32.46% | 0.15% | 一致 |

#### Linux・段階⑧（途中まで）

元データ：`.work/vm-speed/e2/bench/linux-s8-run.log`。

系列1。

| 項目 | on ms | off ms | 時間増減 | δ | 旧上限 |
| --- | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 1415.8 | 2329.7 | -39.23% | 0.02% | 3.00% |
| stacks | 2510.8 | 3471.5 | -27.67% | 0.04% | 3.00% |
| calls | 3869.8 | 4264.7 | -9.26% | 0.05% | 3.00% |
| variables | 2135.0 | 2093.5 | +1.98% | 0.06% | 3.00% |
| loops | 1127.4 | 1571.4 | -28.26% | 0.02% | 3.00% |
| plus-loop | 706.7 | 1012.9 | -30.23% | 0.03% | 3.00% |
| extended | 1757.7 | 3008.2 | -41.57% | 0.02% | 3.00% |
| float | 1030.4 | 1578.5 | -34.72% | 0.04% | 3.00% |
| empty-loop | 289.2 | 236.7 | +22.22% | 0.06% | 3.00% |
| execute | 2152.9 | 1696.0 | +26.94% | 0.21% | 3.00% |
| value-fetch | 1007.9 | 1901.6 | -47.00% | 0.34% | 3.00% |
| value-to | 2005.8 | 1739.2 | +15.33% | 0.10% | 3.00% |

### 実行ファイルの大きさとビルド間の絶対値

測定に使った製品ビルドの大きさを記録する。

| OS | 段階⑧ | 段階⑨ |
| --- | ---: | ---: |
| Windows | 記録なし | 2,494,976 バイト |
| Linux | 2,635,448 バイト | 2,634,376 バイト |

Windows の段階⑧の Arduboy は約+32.4%だった。一方、ビルドどうしの絶対値では段階⑨の方が遅い記録がある。emulator-like は on が17.98→19.39秒、off が22.67→24.13秒、Arduboy の off は30,305→28,266〜29,200 c/sだった。この比較は合否には使わない。原因は、確認できない（測定時の機械の状態を再現できない）。※推測です：`align(64)` による配置の変化、または測定時の機械の状態が候補だが、どちらかは確定していない。

### 機能試験と実施待ち項目

Windows・Linux・macOS で、`zig build test` の4構成（`debug=true`・`false` × `fast-loop=on`・`off`）がすべて成功した。Arduboy・LOGO・タートル・CHIP-8 の試験は on と `--no-fast-loop` でいずれも failed 0。Linux・macOS では両モードの出力がバイト単位で一致した。

macOS（arm64）の速さは、利用者の判断（2026-11-30）により CPU を固定せずに測り、参考として記録する（合否に使わない）。`18a7497`（高速ループのコードは `605b735` と同じ）、`-Doptimize=fast -Dcpu=baseline -Dfast-loop=on`、実行ファイル 2,303,704 バイト、Python 3.15.2、2026-11-30 13:31〜14:19。記録は `.work/vm-speed/e2/bench/mac-s9-run.log`。

- Arduboy：+43.12%（59,551 / 41,610 c/s、δ 3.52%）、+40.17%（57,878 / 41,292 c/s、δ 1.22%）。最終状態は両系列で一致。
- 通常の上限 +3% を超えたのは execute（+7.42% / +11.63%）だけで、認める扱いの項目。empty-loop は +1.48% / +1.57%。
- CATCH 成功系は +6.35〜23.77%（認める扱い）、THROW の系統は −1.01〜+0.31%。
- CPU を固定していないため、δ が大きい項目がある（locals-read 10.33%、emulator-like 8.28% など）。

| カーネル | 系列1 on ms | 系列1 off ms | 系列1 差 | 系列2 on ms | 系列2 off ms | 系列2 差 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| arithmetic | 463.1 | 769.6 | -39.83% | 469.5 | 774.4 | -39.38% |
| stacks | 1143.1 | 1727.4 | -33.82% | 1149.2 | 1728.9 | -33.53% |
| calls | 1391.5 | 1798.1 | -22.61% | 1435.7 | 1890.5 | -24.06% |
| variables | 786.5 | 829.8 | -5.21% | 808.5 | 866.6 | -6.70% |
| loops | 329.4 | 557.4 | -40.90% | 344.4 | 581.9 | -40.82% |
| plus-loop | 207.9 | 339.7 | -38.78% | 220.3 | 353.1 | -37.63% |
| extended | 562.7 | 998.3 | -43.64% | 592.2 | 1022.8 | -42.09% |
| float | 421.1 | 583.4 | -27.82% | 440.4 | 628.5 | -29.92% |
| empty-loop | 247.4 | 243.8 | +1.48% | 247.6 | 243.7 | +1.57% |
| execute | 855.5 | 796.4 | +7.42% | 871.4 | 780.6 | +11.63% |
| value-fetch | 352.4 | 797.6 | -55.82% | 363.4 | 829.0 | -56.16% |
| value-to | 592.0 | 699.7 | -15.40% | 608.0 | 718.8 | -15.41% |
| value-plus-to | 575.5 | 765.8 | -24.85% | 601.7 | 799.8 | -24.77% |
| locals-read | 2232.3 | 2872.2 | -22.28% | 2342.0 | 3052.0 | -23.26% |
| locals-uninitialized | 2793.3 | 3758.2 | -25.67% | 2934.0 | 3946.4 | -25.65% |
| variable-traffic | 1565.2 | 1765.2 | -11.33% | 1605.5 | 1865.9 | -13.96% |
| constant-literal | 414.5 | 621.3 | -33.28% | 432.5 | 621.0 | -30.36% |
| emulator-like | 12645.6 | 14620.3 | -13.51% | 12939.5 | 14514.6 | -10.85% |
| catch-success | 835.4 | 747.1 | +11.82% | 848.5 | 750.4 | +13.07% |
| catch-nested-64 | 658.6 | 542.6 | +21.37% | 679.8 | 549.2 | +23.77% |
| catch-nested-256 | 930.8 | 770.5 | +20.80% | 960.9 | 776.8 | +23.70% |
| catch-execute | 1738.0 | 1612.9 | +7.75% | 1758.2 | 1653.3 | +6.35% |
| catch-defer | 1066.8 | 956.5 | +11.53% | 1090.5 | 971.9 | +12.21% |
| catch-synonym | 649.0 | 584.0 | +11.13% | 659.3 | 598.5 | +10.16% |
| catch-throw | 833.4 | 834.6 | -0.14% | 836.8 | 845.4 | -1.01% |
| catch-fast-throw | 804.0 | 805.5 | -0.18% | 810.0 | 812.0 | -0.25% |
| catch-nobt-throw | 1949.7 | 1952.8 | -0.16% | 1991.0 | 1984.8 | +0.31% |

2026-11-30の利用者の決定により、`-Dfast-loop` の既定を on にし、実行時の `--no-fast-loop` で既存のループに戻せる（`--help` には未掲載）。

### 次の高速化

微調整の限界が近いため、次の手段として「Forth の語を機械語にコンパイルする」（tque 1559）へ進むことを利用者が決定した（2026-11-30）。設計案は [NATIVE_CODE_DESIGN.md](NATIVE_CODE_DESIGN.ja.md)（下書き）。
