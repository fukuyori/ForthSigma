2026-11-30 利用者が D1〜D11 を承認。

# Forth の語を機械語にコンパイルする設計案 — tque 1560

主文書は [NATIVE_CODE_DESIGN.md](NATIVE_CODE_DESIGN.md)。本書は日本語版。D1〜D11 は利用者の決定。実装の詳細案と未確認事項は決定と区別する。

## 1. 目的と調査の範囲

利用者の決定は「Forth の語を機械語にコンパイルする」である。Forth スクリプトで書く MSX2+（Z80 3.58 MHz）までのエミュレーターを実用の速さにすることが目標の一つ。Arduboy（AVR 16 MHz）が Windows で約40,000サイクル/秒という値は依頼で与えられた背景であり、本作業では再測定していない。エミュレーターの CPU コアを Zig に移す案は含めない。

調査対象は作業ツリーのソース、既存資料、`zig env` が示す Zig 0.17.1 の標準ライブラリ。git・tque・ネットワークを使用せず、gforth ソースも読んでいない。行番号は調査時点のもので、並行するソース変更後は再照合が必要である。既存記録の測定結果は今回の検証と区別する。

## 2. 現状と根拠

### 命令と実行状態

`src/core/defs.zig:1506` の Op は `kind: OpKind` と `value: Cell = 0` から成る。OpKind は `1383–1473`、タグのサイズ1バイトを守る検査は `1491–1493`。Op全体が1バイトという意味ではない。

OpKind の種類は次のとおり。

* 呼出し・コンパイル：call、compile_call、builtin、call_builtin、call_colon。
* 値・分岐：literal、float_literal、execution_token、store_value、add_value、branch、branch_zero。
* ループ：do_loop、q_do_loop、loop、plus_loop、leave、positive_do、unsigned_positive_do、negative_do、unsigned_negative_do、inclusive_negative_do、unsigned_inclusive_negative_do、for_loop、memory_up_do、memory_down_do、negative_loop、next_loop。
* 文字列：print_string、string_literal、counted_string、abort_string。
* 定義・局所変数：does、exit、local_frame、local_store、local_fetch、local_address、local_execute。
* スタック：dup、drop、swap、over、rot、nip、tuck、two_dup、two_drop、to_r、from_r、r_fetch。
* 整数・比較・ビット：add、sub、mul、equal、not_equal、less、greater、zero_equal、zero_less、bit_and、bit_or、bit_xor、bit_complement、negate、one_plus、one_minus、cells、cell_plus、two_star、two_slash、lshift、rshift。
* メモリー・添字：fetch、store、cfetch、cstore、add_store、index、index_2。
* 浮動小数点・動的実行：f_add、f_sub、f_mul、f_div、f_dup、f_drop、f_swap、f_over、execute。

`defs.zig:1484–1488` はよく使う builtin を専用タグにし、それ以外を call_builtin にする。コメント `1378–1382` は局所変数のエンコードと保存時の正規化を説明している。

| 対象 | 実装と根拠 |
| --- | --- |
| colon呼出し | `src/forth.zig:1681–1685,1716–1733,2141–2264`。call_depthを検査し、継続PC・終了PC・定義語・locals_frameを持つCallFrame/Runningを明示的に管理する。利用者のForthリターンスタックとVM呼出しフレームは別物。 |
| 戻り | `forth.zig:1897–1912,2409–2418`。returnToCallerは局所フレームを解放し、呼出し元を復元する。CATCH成功時は継続を消費して0を積む。このpush自体が復元後に失敗する場合もある。コード範囲の終端も同じ復帰処理（`2118–2130`）。 |
| DO/LOOP | `forth.zig:2324–2367`。DOはstart、limitの順にpopし、ループ容量を検査する。?DOは等しい境界とkeepフラグを扱う。LOOPはラップする加算、+LOOPはloopCrossedで境界通過を判定する。拡張modeは`src/core/words_loops.zig`へ委譲。LEAVEはexit_pcとフレーム保持規則を使う。 |
| 局所変数 | `forth.zig:2421–2453`、`defs.zig:1378–1379,1495–1503`。論理メモリー内の領域を容量検査後にゼロ初期化し、下位32ビットのoffsetとLocalKindで型別アクセスする。アドレス取得とxt実行があるため、常にレジスターだけに置くことはできない。 |
| EXECUTE | `forth.zig:1711–1713,1789–1884,2448`。xtは範囲検査される辞書IDであり、ホストのコードポインターではない。動的な語種別、colon以外の処理も語の振り分けを通る。 |
| DEFER | `forth.zig:1644–1657,1789–1884`、`src/core/words_defining.zig:44–66,181–185`。actionは論理メモリー内のcell。呼出し時に読み、間接呼出しの深さも数える。DEFER!はcellを書き換え、DEFERSはその時点のactionをコンパイルする。 |
| DOES> | `forth.zig:1633–1641,2390–2406`。created/variable語はデータアドレスを積み、DOES範囲を実行する。`.does`実行時にlast_created_wordのdoes_code_start/endとhas_doesを置き換え、その場で定義語から戻る。この実行時処理はWordメタデータの変更であり、Op全体を任意に書き換える処理とは区別する。コンパイル時には`.does`命令が生成される。 |
| CATCH/THROW | `forth.zig:1735–1842,1887–1894,1990–2072`、`src/core/words_system.zig:89–139`。継続にframe_depth、call_depth、locals_top、CatchContextを保存する。THROWはネイティブのreturnだけでは表現できない。 |

CatchFrame（`defs.zig:1330–1347`）の保存対象はdata/float/return/loop/control/interpret-loopの深さ、pending、compiling、defining、local_count、noname_next、postponing、quote_depth、quote_word、next_name_len、next_name。CatchContextはtrace_depth、profile_depth、backtrace_suppressionも保持する。handleErrorは状態を戻してthrow codeを積むが、Quit・StepLimit・TaskCancelledはそのまま外へ伝える。呼出し継続・局所領域の復元はresumeCatch側にもあるため、CatchFrameだけを複製しても互換にはならない。

THROW本体は`src/core/words_system.zig:275–285`。codeをpopし、0なら正常復帰、-1ならAborted、対応表にあるcodeなら該当エラー、それ以外ならthrow_codeを保存してThrownを返す。EXECUTEの専用分岐は`src/forth.zig:2239–2255`にある。

### 安全性・エラー情報・停止・計測

`forth.zig:2706–2750` はdata/floatスタックの不足・容量、ループの深さ、論理メモリーの範囲を検査する。memoryAddressは負のアドレスと、残り領域を超える長さを拒否する。呼出し容量は `1682,1802,1822,2145–2150`、局所領域は `2423` などで検査する。成功時の結果だけでなく、失敗前にpopした部分状態も意味を持つ。二つのpopを一つの事前検査にまとめて両方を未消費にすると、既存動作と異なる場合がある。

`forth.zig:1915–1946,1987–2001,2087–2089,2136–2140` はdebug有効時のfailed_pcとバックトレースに関わる。命令取得後のPCは次の位置を指し、バックトレースは飽和減算で1を引いて命令位置にする。ヘルパーがRunningを復元・変更した後に失敗した場合は、その更新をfailed_pc記録より先に反映する必要がある。CATCH-NOBT/FAST-THROWの抑制、バックトレースの保持数と総数も互換対象にする。

`forth.zig:2093–2112` ではworkerの取消しを所定間隔で検査し、ループ先頭でhaltedを観測する。CATCH中なら継続へ戻して成功の0を積む処理も含む。`src/core/fast_loop.zig:18–20,151–171,534,574` は直接カーネルが停止・再入しないことを前提とし、外部境界でhaltedを検査する。任意の生成コードで停止検査を省いてよい根拠にはならない。

`forth.zig:1950–1959,1974–2041,2114–2140` はtrace/profile、ステップ、WATCH、実行数制限のcounted経路を扱う。traceRunningは語の出入りとprofile/stepの深さを管理する。charge、countOperation、WATCHの順序も観測可能である。debug=trueでも常にcounted実行になるわけではない。

### Opを正本として使う処理

* SEE：`src/core/decompiler.zig:147–212,250–254`。Op列から定義を復元表示する。
* 保存イメージ：`src/core/image_encoder.zig:24–52`。WordsとOpを保存し、inline span、call_colon、primitive特殊化を正規化する。SAVESYSは準備後にホストcallbackを呼ぶ（`src/core/words_system.zig:9–40,218–224`）。現在の処理を機械語生成器とみなさない。
* FORGET：`forth.zig:1190–1255`。辞書・コード等を巻き戻し、関連参照を無効化する。MARKERはsnapshotを先に読み、その後forgetと復元を行う（`1661–1667`）。再利用されるIDやPCだけでは古い機械語を識別できない。
* DOES：上記の実行範囲の付替えを機械語キャッシュにも反映する必要がある。DEFERのactionは通常のメモリー書込みでも変わり得るため、DEFER!だけの監視では足りない。

### リリース対象とfreestanding

`scripts/build-release.ps1:1–16,60–80` はTarget指定、指定がなければbaseline CPUでビルドする。`scripts/build-release.sh:13–18,87–130` はtarget指定を受け、Linuxの既定をx86_64-linux-musl/aarch64-linux-musl、その他をホストのbaselineにする。両スクリプトは全部入りとForth2012を扱う。引数で指定できることと、配布検証済みであることは区別する。

`.github/workflows/release.yml:56–59` に記載された組合せはWindows x86_64、Linux x86_64、Linux aarch64、macOS aarch64。Windows aarch64とmacOS x86_64はこの表にはない。スクリプトだけから全OS×全CPU対応とは断定しない。

`build.zig:214–229` はthumb/freestanding/eabi、Cortex-M0+のオブジェクトをコンパイルし、testにも含める。これはコンパイル検査であり、そのMCUの実行可能メモリー管理や機械語生成の実装を示すものではない。

## 3. 利用者の決定 D1〜D11

| 項目 | 決定（2026-11-30） |
| --- | --- |
| D1 生成の時期 | 定義の確定時（`;` の時点）に生成する。Forth のコンパイルの形に合わせ、呼び出しごとの入口確認を作り込まず、1561 の語は作成直後に実行されるため。最初の試作で生成時間を測り、読み込みが遅すぎれば初回実行時へ切り替えるかを改めて判断する。SAVESYS での事前生成は後で検討する。 |
| D2 生成の水準 | L1（よく使う命令を直接展開し、残りは既存処理を呼ぶ）を目標とする。試作で L0（すべて呼び出し）と L1 を両方作って比較し、L2（スタック上部のレジスター保持）は L1 の結果を見て決める。 |
| D3 CPU と OS | Windows x86_64 → Linux x86_64 → aarch64（Linux → macOS）。Linux arm32、Cortex-M0+ などの未対応環境と、OS が実行可能メモリーを許さない場合は今の VM（高速ループ）を使う。 |
| D4 安全性の検査 | すべての検査を残し、エラーの種類、failed_pc、バックトレース、途中まで pop した状態を VM と同じにする。語の中で冗長と証明できる検査をまとめるのは、エラー時の状態も一致する場合だけとし、差分試験で確かめる。検査省略設定は今は作らず、L1 測定後に必要かを判断する。 |
| D5 デバッグ・停止・ワーカー | 高速ループと同じ分け方とする。計数つき実行（トレース、プロファイル、ステップ、WATCH、実行数上限）とワーカーは VM。それ以外は debug=true でも機械語とし、機械語位置から Op 位置を求めて failed_pc とバックトレースを VM と同じに残す。halted は高速ループと同じ境界で確認する。ワーカー対応は取消し確認とキャッシュ共有を決めてから再判断する。 |
| D6 正本と保存 | Op を正本に保ち、機械語と位置対応表は使い捨ての派生物とする。SAVESYS は今と同じく Op だけを保存し、読み込み後に機械語を作る。イメージは CPU・OS に依存しない。機械語の保存は SAVESYS での事前生成と一緒に後で判断する。読み込み後の生成時間も D1 の測定に含める。 |
| D7 無効化・寿命・上限 | 機械語を辞書と同じ順に積み、FORGET・MARKER・イメージの復元で辞書を戻すときに同じ位置まで捨てる。colon 語どうしは直接呼び出す（Forth の静的な結び付け）。DEFER・EXECUTE・VALUE・DOES> の行き先は毎回実行時に読み、埋め込まない。実行中の語の機械語は戻るまで残す。機械語メモリーに上限を設け、超過後の定義は VM。上限値は試作で使用量を測ってからレモンが決める。 |
| D8 生成器 | 使う命令に絞った小さなエンコーダーを Zig で自作し、外部生成器は使わない。依存・ライセンス・大きさを増やさず Zig だけの1つの実行ファイルを保つ。試作では llvm-objdump などで命令のバイト列を逆アセンブルして確かめる。 |
| D9 合否 | 同じ実行ファイルの高速ループ（機械語なしの切り替えは仮称 `--no-native-code`）と比較する。全段階で説明のつかない差分0件、対象命令の機械語実行を確認し、FORGET・MARKER 後に古い機械語へ入る経路0件。試作の L1 は arithmetic と loops の CPU 時間を各30%以上減らし、対象外命令を使うカーネルの悪化は5%以内。L0 は記録だけ。生成時間と使用メモリーを記録し、上限は結果を見てレモンが決める。30%・5%は利用者が承認した値であり、30%に実測の根拠はない。未達なら L2 か別の方法かをレモンが判断する。本採用の主な基準は Arduboy が高速ループより速いこと。必要割合は試作後にレモンが決め、マイクロベンチマークは E2 の方針を引き継ぐ。 |
| D10 既存タスク | 1492・1493・1495・1503・1513 は保留し、削除しない。D9 未達なら代替計画、達成なら試作後にタスクごとに削除を判断する。1494 は続け、1493 への依存を外した。1505 は1560待ちへ変更。1496・1501・1502 の1495依存を外した。各タスクの備考に記録済み（利用者提供の記録）。 |
| D11 大量に生成・破棄される語 | 今は専用の仕組みを作らず、D1 と D7 を適用する。試作でエミュレーターのブロック程度の小さな語1つあたりの生成時間とメモリー使用量を測る。個別破棄・生成遅延などの専用機構は1561で要件が分かってから反映する。 |

検討したが採らなかった案：D1 の下書きの推奨は初回実行時の生成だった。生成時間が許せない場合の代替として残す。D7 の下書きの推奨は全体の無効化と間接の入口だったが、呼び出しごとの固定費を避けるため採らない。

## 4. 実行契約（D1・D4〜D7）

D1・D7 の決定：`;` で生成し、colon 語どうしは静的な結び付けによる直接呼び出しとする。辞書と同じ順に機械語を積み、FORGET・MARKER・イメージの復元で同じ位置まで捨てるが、実行中の語は戻るまで保持する。DEFER・EXECUTE・VALUE・DOES> の行き先は実行時に毎回読む。上限超過後の定義は VM で動かす。全体 epoch の確認と間接入口を通常呼び出しの契約にはしない。

D4〜D6 の決定：全検査と VM と同じエラー時状態を保ち、計数つき実行とワーカーは VM にする。その他は debug=true でも機械語を使い、位置対応表で failed_pc とバックトレースを残す。halted の観測境界を変えない。Op と保存形式を正本に保つ。

以下は実装詳細の案であり、追加の利用者決定ではない。State、明示的な継続、正常復帰・VM再開・エラー・停止を区別する内部 ABI を検討する。Windows と SysV の規約は個別に確認する。直接呼び出しでも VM の呼び出し深さ・フレーム・locals・CATCH/THROW の意味を保持する必要があり、具体的な ABI とホストスタックの扱いは未確定。機械語位置を Op/継続 PC と対応づけ、ヘルパー・再入・VM 移行で状態を書き戻す。途中で失敗した Op を VM で再実行しない。Forth のアドレスは論理メモリーの offset のままとし、生成コードを書込み先に公開しない。未対応語の VM 移行、確保失敗、辞書巻戻しと実行中の領域保持を差分試験で確かめる。

## 5. OS制約と標準ライブラリで確認した範囲

調査したstdは`zig env`のlib_dir配下。ローカルパスは`C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/lib/std`。宣言があることと、OSの完全な契約・実機動作が確認できたことは区別する。

| OS | 確認できたこと | 未確認・対応案 |
| --- | --- | --- |
| macOS arm64 | `std/c.zig:8986–9000`のDarwin MAP flagsにJIT、`11102`にmprotect宣言がある。 | MAP_JITの正確な許可条件、hardened runtimeのentitlement/署名、pthread_jit_write_protect_npの宣言と契約、thread単位の書込み保護、sys_icache_invalidate等の命令cache同期は未確認。W^X/MAP_JIT/書込み保護の手順は今後確認する設計要件であり、実行できるレシピとはしない。確認まではVM。 |
| Windows | 検索したstdではVirtualAlloc/VirtualProtect/FlushInstructionCacheの契約は確認できなかった。`std/heap.zig:548`のVirtualAlloc整列コメントだけではAPI仕様は確定できない。 | flags、保護の旧値、解放、命令cache同期、CFG/unwind、生成コード入口の制約は未確認。書込み可能に確保→生成→実行可能へ保護変更→命令同期→公開という抽象化を案とし、具体APIと順序は追加確認する。 |
| Linux | `std/posix.zig:648–692`のmmap wrapperはAccessDenied/PermissionDenied等を返す。`std/os/linux.zig:1577`のmmap、`1613–1615`のmprotect syscall wrapper、`std/c.zig:2009–2018`の保護flagsと`11102`のmprotect宣言を確認した。 | ページ整列・保護方針の詳細、特にaarch64のcache maintenanceは未確認。書込み可能確保後に実行可能へ切替える案とし、恒常的なRWXは使わない。OSが実行メモリーを拒否した場合はVMへ。 |

allocate/write/finalize/publish/retire/freeと命令cache同期をOS層へ分離する案。mprotectやx86のデータcache整合性から命令同期まで済んだと判断しない。finalize前に入口を公開せず、他threadが実行中のpageを書き換えない。初期イメージへ機械語pageや再配置は入れない。あるOSの成功を他OSの受入れに流用しない。D3/D4/D6/D7 の決定は第3節のとおり。ここに挙げた OS API の詳細案は未検証であり、追加の決定ではない。

## 6. 段階と試作・合否

D1〜D11 は承認済み。以下の細かな作業順と試験方法は実装案であり、追加の決定ではない。

1. ABI・位置対応・混在実行・辞書巻戻しと実行中領域保持の詳細を整理する。
2. Windows x86_64 で小さな試作を作る。`;` で生成する L0 と L1 を両方作り、literal・スタック・演算・分岐・EXIT、colon 語間の直接呼び出し、DO/LOOP を段階的に扱う。未対応は VM へ渡す。
3. memory・locals・動的な行き先・CATCH/THROW/DOES>・再入などへ差分試験を広げる。全体無効化や間接入口に置き換えず D7 の寿命規則を確かめる。
4. D3 の順で各 OS の ABI・実行可能メモリー・命令キャッシュ同期を検証する。

D9 の決定：同じ実行ファイルの高速ループと比較する。機械語なしの切り替えは仮称 `--no-native-code` で、実装済みではない。全段階で説明のつかない差分0件、対象命令の機械語実行を確認（全件 VM への退避だけでは合格にしない）、FORGET・MARKER 後の古い機械語への経路0件を条件とする。

試作では arithmetic・calls・loops を比較し、L1 の arithmetic と loops はそれぞれ CPU 時間を30%以上減らす。対象外命令を使うカーネルの悪化は5%以内。30%・5%は利用者の承認値であり、30%は実測の根拠がない提案値を承認したもの。L0 は記録だけとし、未達なら L2 か別の方法かをレモンが判断する。生成時間（定義確定時とイメージ読み込み後）、使用メモリー、小さなエミュレーターブロック程度の語1つあたりの生成時間と使用量を記録する。メモリー上限は試作後にレモンが決める。

本採用は Arduboy が高速ループより速いことを主な基準とし、必要な割合は試作後にレモンが決める。マイクロベンチマークは E2 の方針を引き継ぐ。

差分試験の実装案：`src/tests/fast_loop_support.zig` の Pair のように独立した State を比較し、エラーの種類・部分的な pop・各スタック・メモリー・locals・辞書/Op・出力・failed_pc・バックトレース・CATCH の復元状態を確かめる。確保/保護失敗、容量境界、停止、再入、ID再利用、実行中の巻戻しも含める。

## 7. E2・既存タスクとの関係（D10 の決定）

1492・1493・1495・1503・1513 は保留し、削除しない。D9 未達なら代替計画、達成なら試作後にタスクごとに削除を判断する。1494 は続け、1493 への依存を外した。1505 は1560待ちへ変更。1496・1501・1502 の1495依存を外した。各タスクの備考に記録済み（利用者提供の記録）。

これは利用者が提供した決定の記録であり、本作業では tque を実行していない。E2 は比較対象の高速ループであり、測定値は今回再確認していない。

## 8. tque 1561との関係（D11 の決定）

1561 は、Forth のエミュレーターがゲスト CPU のブロックを実行時に Forth の語へ変換する共通の仕組みを扱う。

今は専用の仕組みを作らず、D1 と D7 を適用する。試作でエミュレーターのブロック程度の小さな語1つあたりの生成時間とメモリー使用量を測る。個別破棄・生成遅延などの専用機構は1561で要件が分かってから反映する。

生成は D1 の `;` 時点、格納と破棄は D7 の辞書順と巻戻し、上限超過後は VM とする。専用の仕組みが必要だと確定したわけではない。

## 9. 承認と未確認事項

2026-11-30 利用者が D1〜D11 を承認。残る判断は各決定に明記した事項（生成時間が許せない場合の D1 の再判断、L1 後の L2・検査省略設定、ワーカー、SAVESYS 事前生成と機械語保存、メモリー上限、本採用の必要割合、タスクごとの削除、1561 の専用機構）である。

ISA/ABI、OS の実行可能メモリー・署名・命令キャッシュ同期、生成器の正しさ、速度・生成時間・使用メモリー、実エミュレーターの性能と各 OS/CPU の実機動作は未確認。設計の承認は実装や性能の検証済みを意味しない。本作業で実装・試験・時間測定は行っていない。
