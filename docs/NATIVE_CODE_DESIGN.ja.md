下書き。利用者の承認前。

# Forth の語を機械語にコンパイルする設計案 — tque 1560

主文書は [NATIVE_CODE_DESIGN.md](NATIVE_CODE_DESIGN.md)。本書は日本語版。推奨は決定ではなく、D1〜D10はすべて**利用者の判断が必要**である。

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

## 3. 選択肢と推奨

以下はすべて**利用者の判断が必要**。速度効果と規模見積もりは推測であり、実測値ではない。

| ID | 選択肢・利点と欠点 | 推奨と理由 |
| --- | --- | --- |
| D1 生成時期 | 定義確定時JIT：規則が単純だが未使用語にも費用がかかる。初回実行時：未使用分を避けるが初回が遅い。実行回数によるJIT：対象を絞れるが計数と閾値が必要。SAVESYSでAOT：保存時に費用を移せるがtarget/ABI/features/再配置と後からの定義変更が必要。両方：柔軟だが保守範囲が大きい。 | 完成した語を明示指定または初回にJITする試作から始める。回数閾値、SAVESYSへの機械語格納は後段とし、最初から保存形式を約束しない。 |
| D2 生成水準 | L0 subroutine threading：命令を既存の意味処理へのcallと分岐・復帰にする。再利用しやすいがABIや状態同期の費用が残る。L1：literal/stack/整数演算/制御を直接展開。呼出しを減らせるが検査とエラー経路が増える。L2：スタック上部をレジスター保持。読書きを減らせるが合流・spill・再入・部分失敗が難しい。 | L0と小範囲のL1を別々に試す。L2はボトルネック確認後。※推測です：L0は改善にも悪化にもなり得る。L1は振り分けとhelper費用、L2は演算時のstack交通を減らす可能性があるが、ホスト処理中心の負荷では効果が小さい可能性がある。倍率は未確認。 |
| D3 CPU/OS | x86_64先行：Windowsの目的に近くLinuxでも比較可能。aarch64先行：macOS/Linux arm64に対応しやすいがWindowsの問題が後になる。同時対応：広いが初期実装が増える。 | Windows x86_64→Linux x86_64のABI→Linux/macOS aarch64を別々に進める案。未対応CPU/OSとCortex-M0+はVM。開発機固有の命令を必須にせずtargetのbaselineを使う。 |
| D4 安全性 | 全検査保持：互換性が高いがコード量が増える。検査省略モード：※推測です、速度・サイズ改善の可能性はあるが、エラー動作とメモリー安全性が変わる。冗長性を証明した検査削除：部分状態まで一致する証明が必要。 | 最初は全検査を保持し、省略設定を設けない案。後で設けるか、その範囲・既定値・名称も利用者の判断とする。 |
| D5 デバッグ/停止 | countedをVMへ：再現しやすいがその実行は速くならない。機械語に各Opの計測を付ける：対応範囲が広いが費用と実装量が増える。粗いpoll：費用は小さいが観測粒度が変わる。 | 初期はcounted実行とworkerをVMへ。通常のdebug=true機械語エラーはOpへ対応づける。現行の観測境界を保ち、停止粒度を緩めるなら別途承認を得る。 |
| D6 正本 | Op+使い捨て機械語：SEE/保存/移植/fallbackを保てるがメモリーが増える。Op置換：重複を減らせるが周辺機能を作り直す。両方保存：※推測です、復帰を速くできる可能性はあるが検証と版管理が必要。 | Opを正本にし、読込み時は機械語キャッシュを捨てる。対応表も派生物とする。 |
| D7 変更への対応 | 全体epoch：単純だが無関係の語も再生成。語ごとの世代/依存グラフ：無駄は減るが変更検出が複雑。機械語の直接patch：間接参照が減るが実行中コードと保護切替が難しい。 | 最初は全体無効化と安定した間接入口。依存最適化と実行中patchは後段にする。 |
| D8 生成器 | 自前：依存追加なし、小範囲にできるがISA/ABI/再配置を自分で保証する。外部：符号化や最適化を再利用できるがビルド・FFI・配布対象・ライセンスが増える。 | 捨てられる試作は小さい自前encoder。本採用は未決。外部生成器の版・ライセンス・推移依存・ソース/バイナリーの大きさは未確認で、特定製品の採用は勧めない。※推測です：自前の限定一環境試作は試験込み1〜3千行、二つのCPU backendを安全性・OS層・対応表・試験込みで仕上げるなら8千〜2万行程度の計画幅。納期や実測サイズではない。 |
| D9 合否 | 正しさだけ：実現性を調べられるが価値を示さない。固定速度閾値：判断しやすいが混合結果を落とす。実負荷中心：目的に近いが時間がかかる。 | 正しさの合否と速度による採用を分け、第6節の仮基準を測定前に承認する。 |

## 4. 実行契約の案（D4〜D7）

生成コードの入口はStateポインターと明示的継続を受け、正常復帰・VM再開・runtime error・停止を区別する内部ABI案とする。Zigのerror unionの機械ABIを未確認のまま直接呼ばない。既存の意味処理を呼ぶ型付きwrapperを作り、呼出し規約を明示する。WindowsとSysVのレジスター・stack規則は別々に確認する。

Forthのcolon呼出しごとにホストの再帰呼出しを増やす案は避け、明示的VMフレームとtrampoline/dispatcherでVMと機械語を行き来することを推奨する。L0で非再帰のprimitive wrapperをCALLすることとは両立する。呼出し容量があるのにホストstackだけが先に尽きる構造にしない。

各bodyに辞書epoch、語IDと世代、Op範囲、target/ABI/features、生成器版を結び付ける。機械語のアドレス区間からOp位置・継続PC・状態の書戻し手順へ対応づける。エラー・VM移行・ヘルパー・再入境界ではキャッシュしたstack/localをStateへ戻す。CATCHの成功0が失敗する場合も、復元済み呼出し元を記録する。Forthバックトレースをホストのunwind情報から推定せず、既存のCatchContext/resume/return規則を使う。catchできない制御エラーを区別する。

初期は未対応Opを含む語全体をVM対象にして、途中まで実行して先頭からやり直すことを避ける。後で基本ブロック単位に拡張するなら、最初の未実行OpとRunning、各stack深さ、loop/call/CATCHフレーム、localsを明示して再開する。一部実行後に失敗したOpはエラーとして返し、VMで再実行しない。

分岐先検査、ラップ・シフト等の演算規則、論理メモリーの範囲検査を保持する。Forthアドレスはoffsetのままとし、ホストの機械語アドレスとして扱わない。生成コードをForthのメモリー書込みへ公開しない。リターン/ループstackの検査とホストstackの整列は別に保つ。callbackの再入前にはStateを確定し、戻った後にcallbackの変更を古いレジスター値で上書きしない。

FORGET/MARKER、コード追加/巻戻し/復元、DOES差替え、定義の特殊化変更では、次の機械語入口までにepochまたは対象世代を無効化する。キャッシュキーをIDやPCだけにしない。初期のDEFERは毎回action cellを読む。DEFER!以外の`!`でも変わるため、actionを埋め込まない。VALUEの内容、変更可能なlocal内容も定数扱いしない。DEFERSは現在の「その時点のactionをコンパイルする」意味を保つ。

論理的無効化と物理的解放は分ける。実行中のフレームから参照される古いallocationは使用者がいなくなるまで保持する。辞書変更可能なヘルパーの後はepochを調べ、古い機械語の続きを実行する前にVMへ戻す。task snapshotや複数実行で共有するcacheの所有権は別途設計が必要。初期はStateごとの所有、workerからの機械語実行なしとする。確保・生成失敗なら正本を残してVMへ移る。機械語実行開始後の失敗を語全体の再実行で回復しない。

## 5. OS制約と標準ライブラリで確認した範囲

調査したstdは`zig env`のlib_dir配下。ローカルパスは`C:/Users/n_fuk/AppData/Local/Microsoft/WinGet/Packages/zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.1/lib/std`。宣言があることと、OSの完全な契約・実機動作が確認できたことは区別する。

| OS | 確認できたこと | 未確認・対応案 |
| --- | --- | --- |
| macOS arm64 | `std/c.zig:8986–9000`のDarwin MAP flagsにJIT、`11102`にmprotect宣言がある。 | MAP_JITの正確な許可条件、hardened runtimeのentitlement/署名、pthread_jit_write_protect_npの宣言と契約、thread単位の書込み保護、sys_icache_invalidate等の命令cache同期は未確認。W^X/MAP_JIT/書込み保護の手順は今後確認する設計要件であり、実行できるレシピとはしない。確認まではVM。 |
| Windows | 検索したstdではVirtualAlloc/VirtualProtect/FlushInstructionCacheの契約は確認できなかった。`std/heap.zig:548`のVirtualAlloc整列コメントだけではAPI仕様は確定できない。 | flags、保護の旧値、解放、命令cache同期、CFG/unwind、生成コード入口の制約は未確認。書込み可能に確保→生成→実行可能へ保護変更→命令同期→公開という抽象化を案とし、具体APIと順序は追加確認する。 |
| Linux | `std/posix.zig:648–692`のmmap wrapperはAccessDenied/PermissionDenied等を返す。`std/os/linux.zig:1577`のmmap、`1613–1615`のmprotect syscall wrapper、`std/c.zig:2009–2018`の保護flagsと`11102`のmprotect宣言を確認した。 | ページ整列・保護方針の詳細、特にaarch64のcache maintenanceは未確認。書込み可能確保後に実行可能へ切替える案とし、恒常的なRWXは使わない。OSが実行メモリーを拒否した場合はVMへ。 |

allocate/write/finalize/publish/retire/freeと命令cache同期をOS層へ分離する案。mprotectやx86のデータcache整合性から命令同期まで済んだと判断しない。finalize前に入口を公開せず、他threadが実行中のpageを書き換えない。初期イメージへ機械語pageや再配置は入れない。あるOSの成功を他OSの受入れに流用しない。これらの方針もD3/D4/D6/D7の判断対象である。

## 6. 段階と最初の小さな試作

1. **契約の整理**：D1〜D11の承認、変更箇所の列挙、並行作業を妨げない安定ソースの確保、ABI/対応表/差分fixtureの設計。本書の作成だけでは実装着手を決定しない。
2. **小さい試作**：Windows x86_64、確定済みcolon、literal/DUP/DROP/SWAP/+/-/*、静的branch/branch_zero/EXIT。まずwrapperを呼ぶL0、その後直接展開L1を独立比較する。静的colon呼出し/戻りと通常DO/LOOPを明示的VMフレームで段階追加する。動的実行/CATCH/DOES/locals/worker/counting等の未対応語はVMへ。混在境界も検査する。この段階の成功を全機能の合格にしない。
3. **意味の拡張**：memory、型付きlocal/アドレス取得、xt/DEFER/synonym、全loop、CATCH/THROW/DOES、変更/再入の順に差分試験を増やして対応範囲を広げる。cache予算・解放・失敗注入も追加する。
4. **移植**：Linux x86_64のABI、Linux aarch64、macOS aarch64を個別に確認する。JIT不可・未対応・freestandingではVM。全部入り/Forth2012とdebug設定を確認する。
5. **評価**：測定が別途許可されてからarithmetic/calls/loopsとemulator-like/実際のForthエミュレーターを比較する。生成時間、初回、定常時、cacheと対応表、実行体と総メモリーを分ける。MSX2+の実用性は最後まで実負荷の課題として残す。

### 差分試験

`src/tests/fast_loop_support.zig:6–78`のPairと同様に、独立初期化した二つのStateで機械語あり/なしを比較する。機械語なし・fast-loopなしを意味の基準、機械語なし・fast-loopありを現行高速版の比較対象にする。`--no-native-code`は制御の提案名であり、現存するオプションではない。

実際のnative entry/handoffも検査して、すべてVMへ逃げた成功を機械語の試験としない。エラー種別、失敗前の部分消費と未使用data stackへの書込み、return/float/loop stack、memory/local、辞書/Op、出力、failed_pc、全backtraceと総数/抑制、CATCHの全復元対象を比較する。時刻や現実のI/Oを二度実行して比較しないよう、host入力/出力をfixtureで制御する。cache確保/保護失敗、不正分岐、各stack/call/local容量、停止、再入、ID再利用、実行中変更を強制する。

### 合否の仮案（D9、利用者の判断が必要）

正しさは、説明のつかない差分が0、各対応Opのnative実行が確認済み、変更後の古いコードへの入口が0、未対応/拒否環境のVM動作、期待するエラー後に`40 2 +`が実行できることを条件にする。CATCH成功0のoverflow、入れ子の例外、BYE、正負/ラップloop、不正xtと位置対応も含む。差分や古い入口が一つでもあれば不合格。正しさの合格から高速化を結論しない。

速度による採用は、校正済みの交互比較でarithmeticとcalls/loopsの少なくとも一つの定常CPU時間を20%以上減らし、その他の選定kernelとエミュレーター負荷の各々で5%を超える悪化がないことを仮案とする。分布と校正の揺れを併記し、最良標本だけで判定しない。仮のcache上限はStateあたり16 MiB、超過時はVM。閾値を判別できない校正なら未判定とする。初回遅延は別に報告し、対話/イメージ利用に合わせた上限を利用者が判断する。これらは既存要件ではなく提案値。L0の悪化だけでL1まで否定しないが、本採用は実負荷の根拠を待つ。本作業では測定していない。

## 7. E2・既存計画との関係

`docs/VM_FAST_LOOP_DESIGN.md:24`ではE2は正本Opを使い、1492の並行実行配列を前提にしない。`docs/HANDOFF.md:20–26`には1492「変数とVALUEの直接アドレス化」の保留、1493とセルlocal候補の重なり、1495 D案4のスレッデッド振分けが記載されている。`docs/VM_DISPATCH_INVESTIGATION_1510.md:7,56–71`は命令別変更を重ねる前の振分け見直しを論じている。

利用者が提供した、Claude取得のtque一覧に基づく題名・状態・依存関係を以下に補う。題名は提供された表記をそのまま記載した。全件が未完了（`[ ]`）であり、進捗率とは別に扱う。依存欄は一覧の`blocked by`を示し、—は依存の記載がないことを示す。上記ローカル資料の保留・関連記述と区別し、本書の追記ではtqueを再照会していない。

| 番号 | 題名 | 状態 | 進捗 | 依存（blocked by） |
| --- | --- | --- | --- | --- |
| 1512 | E2: 高速ループを全命令に対応させる（実行用のコードの分離・書き戻し・差分テスト） | 未完了 `[ ]` | 66% | — |
| 1492 | A: 変数と VALUE をアドレスを直接積む命令にし、@ と ! を1命令にまとめる | 未完了 `[ ]` | 0% | #1512 |
| 1493 | B: セル1つの局所変数を位置ごとの専用の命令にする | 未完了 `[ ]` | 0% | #1492 |
| 1494 | C: 定数どうしの計算をコンパイル時に済ませる | 未完了 `[ ]` | 0% | #1493 |
| 1503 | よく使われる命令の並びを、実際の出現回数から選んでまとめる | 未完了 `[ ]` | 0% | #1492 |
| 1505 | 新しい仕組みの仕様の案を作り、試作して測り、承認を得る | 未完了 `[ ]` | 0% | #1492 |
| 1513 | E3: ループの命令を種類で分け、指標を近くに置く | 未完了 `[ ]` | 0% | #1494, #1503 |
| 1495 | D: 1命令ごとの共通の費用を測って減らす | 未完了 `[ ]` | 0% | #1513 |
| 1561 | CPU エミュレーターの動的再コンパイルの共通の仕組みを設計する（AVR・Z80・6502・6809 など） | 未完了 `[ ]` | 0% | — |

`docs/VM_PERFORMANCE_PLAN.md:104–140,172–181`のRunning局所化・状態境界・例外不変条件は、本案でも考慮する。gforthへリンクする参照資料は追っていない。`.work/vm-speed/e2/S7-notes.md`、`S8-notes.md`、`S9-notes.md`は生成コード調査・差分試験の記録であり、S9には空DO/短いEXECUTE/CATCHの引渡し、混合負荷への未確認、環境/試験制約も残る。今回再実行した結果ではない。E2の結果から機械語化の改善率や、すべてのVM調整が尽きたことは確定できない。

| D10 選択肢（利用者の判断が必要） | 利点 | 欠点・推奨 |
| --- | --- | --- |
| E2と1492〜1495/1503/1513を独立に続ける | fallbackや未対応CPUのVMも改善できる | 最適化が重複し、共有する意味が変動する。上表の依存関係を踏まえ、1505を含む関連taskとの作業範囲を調整する必要がある。 |
| 共通部分をまとめる | 意味処理helper、差分fixture、変更世代、位置対応の検討を共用できる | 日程が結合する。実行配列やoptimizerを根拠なく統合しない。**推奨**：E2をfallback/比較基準として残し、正しさの共通作業を整理し、重なる最適化は小試作の根拠を待つ。 |
| 重なる調整を中断/取りやめる | 機械語の実現性へ集中できる | MCU、fallback、機械語対象外の改善機会を失う。task単位で明示判断が必要であり、本書はtaskを変更しない。 |

## 8. tque 1561との関係

1561「CPU エミュレーターの動的再コンパイルの共通の仕組みを設計する（AVR・Z80・6502・6809 など）」は、Forthのスクリプトで書くエミュレーターが、ゲストCPUのコードのブロックを実行時にForthの語へ変換する仕組みを扱う。CPUごとの部分と共通部分を分け、利用者の決定によりSigma本体にはCPUコアを置かない。

本設計が`:NONAME`・`EVALUATE`などで実行時に作られた語も機械語コンパイルの対象にできれば、ゲストCPUのブロックをForthの語へ変換する効果と、その語をホストの機械語へ変換する効果が重なる可能性がある。※推測です。対応可否や速度効果を確認したものではない。

そのため、D1の生成時期、D7の無効化と寿命、D9の仮のキャッシュ上限を決める際には、実行時に大量に作られ、捨てられる語を考慮に入れる必要がある。以下の具体的な要件候補は推測であり、1561で確定した要件として扱わない。

| D11 判断項目（利用者の判断が必要） | 要件候補と既存判断への関係 |
| --- | --- |
| 実行時に生成される語の対象範囲と生成時期 | ※推測です：`:NONAME`・`EVALUATE`等で生成する語を対象に含め、短命な語の生成費用と再利用回数に応じて機械語化を選べることが必要になる可能性がある。D1と合わせて判断する。 |
| 無効化・寿命・回収 | ※推測です：ブロックの置換・破棄が大量に起きても、無関係な語の再生成を抑え、実行中の古い語を安全に保持・回収する必要がある可能性がある。D7の全体無効化案の適否と、1561側から通知する変更の境界を判断する。 |
| キャッシュ予算と上限到達時の扱い | ※推測です：短命な語の機械語・対応表・回収待ち領域を含む予算と、追い出し・VMへの移行の方針が必要になる可能性がある。D7/D9のStateあたり16 MiBという仮案の適否と、生成・破棄を繰り返す評価負荷を判断する。 |

## 9. 利用者の判断と未確認事項

判断が必要なのはD1生成時期/AOT、D2生成水準、D3CPU/OSの順序とfallback、D4検査と省略設定、D5debug/停止/worker、D6正本と保存、D7無効化/寿命/予算、D8生成器と依存、D9速度・メモリー・初回遅延の基準、D10既存taskとの調整、D11実行時に大量生成・破棄される語への対応である。

未確認なのはISA/ABIの完全な契約と生成器の正しさ、OSのJIT/署名/cache仕様、外部生成器のライセンスとサイズ、速度・生成費用・使用メモリー、実エミュレーターの性能とMSX2+の実用性、提供された一覧以後のtask状態、1561の具体的要件と実行時生成語の機械語化への適合性、複数task/同時実行のcache所有権、各配布OS/CPUでの実機動作。実装・試験・測定は未実施。
