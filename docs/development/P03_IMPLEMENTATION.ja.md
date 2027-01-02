# P03 メモリーとデータ配置の実装記録

[English](P03_IMPLEMENTATION.md) · 日本語 · [目次](README.ja.md)

2026-11-13。P03a（560）の44語とP03b（561）の15語・型/寿命追跡・新形式保存/復元/追加は実装・検証完了。P03c（562）の6語も実装・検証完了。以下の段階別記録には当時の暫定制限も残すが、現在の状態は次節を優先する。

## 現在の統合状態（630、bcf625fでpush済み）

公開SAVE/SAVESYS、State.encodeImage/restoreImage/restoreFreshImage/appendImageとLOAD-DICTIONARYをSIGIMG45/46/47へ接続した。旧SIGIMG44以前を拒否する。明示登録と到達可能ヒープを保持し、2回追加では独立したヒープへ配置する。型付き参照を一律に拒否していた暫定制限は解除済み。

保存先のopenより前にバッファー確保とエンコードを完了する。Tclの保存前メッセージ破棄は互換性のため維持し、所有バッファーへの型付き参照は破棄前に拒否する。通常復元ではブロックバッファーを保持し、fresh復元では不要な全メモリーゼロ化を省く。

内部image_appendはバイト列からの直接追加、公開State.appendImageはホストが復元したStateから追加する経路。双方を回帰で確認する。通常／全機能群無効のzig build testと通常ビルドが成功。630/628/626/624/620/617とP03b親561を完了（auto）とした。CLIの新形式保存・2回追加・旧形式拒否と、破損参照SAVE/SAVESYSの既存ファイル保持も確認した。

検証ログは.zig-cache/p03b-public-test.log、p03b-public-minimal.log、p03b-public-build.log。CLI結果とGforth比較は.work/p03b-public-check/。指定Gforthとの比較はP03a 1,376・データ配置288・アドレス18ケースが成功。Windows/Linux実機確認は実施前（後に実施済み）（607で別管理）。


## P03aの幅とスタック表現

実装はsrc/core/words_width.zig。既存の組込enumをずらさず末尾に44語を追加した。`FLOAT`、`FLOAT/`、`DFLOAT/`、`SFLOAT/`等はバイト数の演算なので、float無効構成でも利用できる。

|語群|動作|
|---|---|
|/W /L /X FLOAT|バイト数2 / 4 / 8 / 8を返す|
|CELL/ FLOAT/ DFLOAT/ SFLOAT/|8 / 8 / 8 / 4で床除算。負数も算術右シフトと同じ結果|
|CHAR-|1バイト減算。セル幅で折り返す|
|C>S W>S L>S X>S|下位8 / 16 / 32 / 64ビットをセルへ符号拡張|
|W@ L@ X@ / W! L! X!|16 / 32 / 64ビット。読込はゼロ拡張、格納は下位ビットのみ|
|XD@ XD!|メモリー幅は**64ビット（8バイト）**。XD@は2セルへゼロ拡張し、XD!は2セル入力の下位64ビットだけを格納|
|XD>S|**1セル入力から2セル出力**。64ビットセルを符号拡張するS>D相当。利用者の「おすすめで」により指定64ビットGforthの実測を採用|
|WBE LBE XBE XDBE|下位16 / 32 / 64 / 64ビットをバイト反転。XDBEは二倍長入力を消費し、反転した64ビットをゼロ拡張して返す|
|WLE LLE XLE XDLE|Sigmaの論理メモリーは常にリトルエンディアンなので恒等演算。XDLEは二倍長のまま保持|
|TH TH@ TH!|base + index*8のアドレス／セル読込／セル格納。アドレス計算はセル幅で折り返し、メモリーアクセス時に範囲検査|
|!@ +!@|古いセルを返し、置換／折返し加算を行う。並行処理の原子操作ではない|

GforthのXD系のxd/udという型名を、メモリー幅128ビットの意味に読み替えない。指定GforthでXD!が8バイト先を変更しないこと、XD@が上位セル0を返すこと、XD>Sがトップの1セルを符号拡張することを確認した。

全幅のメモリー範囲を検査してから格納する。未整列のアクセスを許す。論理アドレス0は既存Sigmaの@と同様にアクセス可能であり、GforthのホストNULLアクセスによる-9を模倣しない。負数やメモリー終端をまたぐアクセスはInvalidAddress（-9）。

## 整列

W/L/Xの整列は2/4/8バイト、MAXALIGNEDは8バイト。*ALIGNEDは指定された非0の2の累乗に切り上げ、*ALIGNはHEREを整列する。0・非2累乗の指定はResultOutOfRange（-11）。

ALIGNED系の計算は64ビットの折返しで、アドレスの有効性は後続アクセスで検査する。ALIGN系はreserveDataで全増分を事前検査し、容量不足ではHEREを変更しない。未整列バイトの内容を初期化する保証はない。

## 検証

- src/tests/p03a_test.zig：未整列・生バイト順・切捨て格納・ゼロ／符号拡張・隣接バイト保持・負アドレス・終端ちょうど／1バイト超過・非部分書込み・整列／容量不足・交換／添字・スタック不足・コンパイル・辞書復元／追加。
- verify-p03a.py：保存済み44ケースと境界／コンパイル等1,332ケース、計1,376ケースでSigma・指定Gforthが一致。無効なホストポインターは比較元で実行しない。
- 通常と全機能群無効構成のzig build testが成功。ログは.zig-cache/p03a-test.log、p03a-minimal.log。

```sh
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build test \
  -Dfloat=false -Dgraphics=false -Daudio=false -Dfiles=false \
  -Dimage=false -Dhelp=false -Dtools=false -Ddebug=false --cache-dir .zig-cache
ZIG_GLOBAL_CACHE_DIR="$PWD/.zig-global-cache" zig build --cache-dir .zig-cache
python3 tests/scripts/verify-p03a.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03a-check/results.json
```

比較元はP00と同じ作業用Gforth 1.0.1 arm64。--gforth-buildなしではSigmaのみ検証する。GPLコードは転用していない。Windows/Linux確認はここでは行わず、別環境の607で確認する。版番号変更・パッケージ作成は行わない。

## P03b データ配置基盤（12語、子615）

実装はsrc/core/words_data.zig。親561は未完了。A,/ACONSTANT/AVARIABLEと追跡は後述の子616で追加した。

|語|仕様|
|---|---|
|W, / L, / X,|下位16/32/64ビットをHEREへLEで格納。自動整列なし。必要な全幅を先に確保|
|XD,|二倍長入力を消費し、下位64ビットだけを8バイト格納。2,の16バイト格納とは異なる|
|WFIELD: / LFIELD: / XFIELD:|オフセットを2/4/8バイトに整列して幅2/4/8を加える。作成した語は入力アドレスにフィールドオフセットを加える|
|2FIELD:|8バイト整列、サイズ16のフィールド|
|MAXALIGN|HEREを8バイト整列。容量不足はHEREを保持|
|MEM,|HEREに指定バイト数を確保し、重なりを考慮してコピー。自動整列なし|
|SAVE-MEM-DICT|MEM,相当の確保・コピー後、新領域のaddr/lengthを返す|
|->HERE|既存のデータ領域内でHEREを設定。領域外はMemoryExhausted。辞書項目は削除しない|

幅付きカンマ、MEM,/SAVE-MEM-DICT、->HEREは、入力不足・範囲外・容量不足を変更前に検査し、失敗時にHEREと入力を保持する。書込前に失敗する場合は格納内容も保持する。コピーした生セルをアドレスと推測しない。復元・追加後もフィールドオフセットを維持し、X,で格納した生の数値を自動再配置しないことを確認した。

->HEREで名前付き語が使っている領域を回収しないこと。これはFORGET/MARKERの代用ではない。型付き参照の寿命追跡は子616で接続した。

検証：通常／全機能群無効のzig build test成功。src/tests/p03b_data_test.zigで格納順・容量不足・入力保持・重複コピー・フィールド・辞書復元追加を確認。verify-p03b-data.pyは基本12＋境界/コンパイル等276＝288ケースでSigma・指定Gforthとも成功。

```sh
python3 tests/scripts/verify-p03b-data.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03b-data-check/results.json
```

ログは.zig-cache/p03b-data-test.log、p03b-data-minimal.log。JSONは.work/p03b-data-check/。P03aは737b660、データ配置12語はad34fefでpush済み。

## P03b 型付きアドレス登録・寿命追跡（3語、子616）

実装はsrc/core/address_registry.zig。生数値からの型推測はしない。

- `A, ( addr -- )`は8バイトをHEREへ格納し、そのセルをアドレスとして明示登録する。
- `ACONSTANT ( addr "name" -- )`は定数の辞書項目の値を登録する。
- `AVARIABLE ( "name" -- )`は0初期化の8バイト変数を作り、その値セルを登録する。名前入力は既存の定義処理を使い、複数行・コンパイルされた定義語でも使える。

登録表はVMごとに最大2,048件。格納位置（メモリー／辞書項目）、値、参照先の領域、状態（有効／部分破損／無効）を分けて保持する。これは実行中の内部表であり、P00の32バイトのディスクレコードとは別である。表が満杯ならMemoryExhausted。A,とMOVE等は容量をデータ変更前に検査し、型情報を捨てて処理を続行しない。

NULL、固定システム領域、辞書データ、使用中ヒープの参照を区別する。入力バッファー・ローカルフレーム・範囲外等は無効参照となる。HEREへの参照は後続確保の前にも登録できる。格納位置自身も永続化対象の領域内でなければ有効にならない。

全セル幅の!、X!、XD!、F!/DF!等で既存の型付きセルを更新すると型を保ち、値を再検証する。部分書込みは、同じバイトを書いただけでも破損状態にする。全セル更新で修復できる。新たな通常のカンマには型を付けない。COPYは明示登録のあるセルだけを引き継ぐ。

MOVE/CMOVE/CMOVE>はコピー前の登録を退避して処理し、全登録セルが含まれる場合に型も複製する。部分セル・破損元のコピーは有効な参照へ昇格させない。CMOVEの重なりで実際の値が元の登録値と変わった場合も破損扱い。重なる格納セルは検証で拒否する。登録がない通常のコピーは大きな退避バッファーを使わない経路を通る。

FREEとRESIZEの縮小は消えた格納位置を除去し、残った参照先が消えた場合は無効にする。番地が再利用されても無効参照は復活しない。RESIZEで移動した場合、呼出元は返却アドレスを型付きセルへ書き戻す必要がある。FORGET/MARKER、負のALLOT、->HERE、コンパイル失敗時の巻戻しも追跡する。

メモリー・幅付きアクセスのほか、文字列、文字／浮動小数点の部分格納、ACCEPT、ファイル読込、書式変換等の書込みも登録へ通知する。キャッシュした値と実際のセルも検証し、不一致を黙認しない。

### 永続化の暫定制限

**新形式の保存・復元への統合前なので、型付き登録が1件でもある辞書のSAVE/SAVESYS/LOAD-DICTIONARY、直接のencode/restore/appendは暫定的に拒否する。** 有効な型付き登録でもInvalidImage（-264）。部分破損・解放済み等の無効参照はInvalidAddress（-9）。型情報なしの既存の辞書は従来どおり保存・復元できる。

Forthの保存・読込入口でホスト処理前に検査し、Tcl資源解放やファイル変更の前に失敗する。SAVE/SAVESYSが既存ファイルを変更しないことをCLIでも確認した。617で新形式の検証・保存に置き換えるまで、旧形式へ型情報を落として保存しない。

### 検証

- src/tests/p03b_address_test.zigの11回帰：明示型と生セルの区別、部分破損と修復、重複／方向付きコピー、解放後の同番地再利用、縮小、MARKER/HERE巻戻し、失敗した定義の掃除、容量不足時の変更前失敗、未確保領域にコピーした型の非復活、旧形式の保存拒否、複数行／コンパイルされた定義語。
- verify-p03b-address.pyは基本3＋実行／定義／コピー15＝18ケースで指定Gforthと一致。型・寿命・保存のSigma固有検証は上記のZig回帰とCLIで行う。
- 通常／全機能群無効のzig build test成功。P03a 1,376とデータ配置288ケースも現在の実行体で再確認。
- CLIでSAVE/SAVESYSの-264、部分破損SAVEの-9と既存ファイル保持を確認。

```sh
python3 tests/scripts/verify-p03b-address.py zig-out/bin/sigma --gforth-build .work/gforth-audit/gforth-build --report .work/p03b-address-check/results.json
```

ログは.zig-cache/p03b-address-test.log、p03b-address-minimal.log。JSONは.work/p03b-address-check/（legacy-guard.jsonも含む）。子616は16862f1でpush済み。

## P03b 新形式コーデック・構造検証（子618）

src/core/image_format.zigにSIGIMG45/46/47の読み書き部品と、Stateを書き換えない構造パーサーを追加。[形式の記録](../spec/IMAGE_FORMAT45.ja.md)。112バイトヘッダー、32バイト再配置、24バイトのヒープオブジェクトヘッダー、CRCを扱う。Word/Opのパディングはゼロ化し、ネイティブABIのサイズ・配置・エンディアンを検査する。

長さ・個数・予約領域・enum・範囲・重複セル・参照値の一致と、明示登録をたどったヒープ到達可能性を検査する。ルートのある循環参照は許し、孤立オブジェクトを拒否する。生の数値から型を推測しない。

src/tests/image_format_test.zigの10テストで3種類のマジック、破損ヘッダー／レコード／コード、境界参照、循環、重複、標準バイト列と128件のビット変異を確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-format-test.logとp03b-format-minimal.log。freestanding_checkはコンパイル確認であり、Windows/Linux実機確認ではない。

この部品は入力とWorkspaceを借用し、辞書をインストールしない。組込語一覧との照合、Stateからの収集、容量確保と保存・復元・追加は後続619/620で行う。公開SAVE/LOADはSIGIMG42/43/44のままで、型付き登録の暫定拒否を維持する。子618はb01ec43でpush済み。

## P03b 到達可能ヒープ収集（619配下621）

src/core/image_graph.zigに明示登録からの収集部を追加。Stateを書き換えず、システム／データ／利用者定数の登録を根に、ヒープ内の登録をたどる。共有・循環を重複させず、元のペイロード番地順に並べる。結果のオブジェクト内容はState.memoryを借用するため、消費中はStateを変更しない。再配置レコードは618の形式へ変換する。

到達しないブロック・生の数値・孤立領域内の登録は含めない。孤立した破損登録も収集対象外とする一方、収集する登録の実値・寿命・範囲・重複は検査する。address_registry.validateRecordを切り出し、既存の全件検査は従来どおり維持する。

src/tests/image_graph_test.zigの3テストでルート付き循環・共有・内部参照、孤立した破損登録と生セルの除外、NULL／固定／データ／定数ルート、解放済み・部分破損・入力領域参照の拒否とState保持を確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-graph-test.logとp03b-graph-minimal.log。収集部は753f259でpush済み。

619は収集621と内部ポインター生成更新の接続622に分割。622で動的文字列等の自動登録と除外の確認を追加（後述）。SAVE/LOADへの接続もまだ行わない。

## P03b 内部ポインター登録（619配下622）

動的文字列の$!/$INITとsetStringLength（伸長・挿入・連結・ファイル読込等の共通経路）で所有セルを明示登録する。文字列配列は外側の所有セルと、初期化した各要素の所有セルが対象。RESIZEの移動時は既存の型コピーを使い、所有セルを書き戻して参照を修復する。FREEや縮小は既存の寿命追跡で登録を除去する。

words_tools.zigのREPLACES連結リストは固定ルートと各nodeのnextを登録し、$SUBSTITUTE/$UNESCAPE等の一時文字列スロットも登録する。新しい所有セルとREPLACESの必要件数はヒープ確保前に容量を検査する。

heapAllocate/heapResize呼出箇所を確認。text_input.zigの解釈時S"、words_defining.zig/words_memory.zigの割当は生アドレスを返すので自動で根にしない。Tcl受信バッファーはState内のホスト実行状態が所有し、登録せず到達しないものを収集しない。入力・ローカル領域の一時所有セルも保存用登録から除外する。ホストの数値をポインターとして推測しない。利用者が除外領域へのアドレスを明示登録した場合は保存前検査で拒否する。

src/tests/internal_pointer_test.zigの4回帰で文字列の移動・置換・解放、配列の移動・縮小・解放、入力所有セルの除外、ローカル/範囲外アドレスの分類、表満杯時の確保前失敗、置換リスト更新と一時スロットの到達性を確認する。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-internal-test.logとp03b-internal-minimal.log。622と親619は完了（auto）。622は5bf62a3でpush済み。

型付き登録が増えるため、動的文字列・置換リストも旧形式では保存拒否となる。既存2件の往復回帰は暫定拒否と実行時の内容保持を検証する形へ変更した。620で新形式の往復検証へ戻す。通常の旧形式メモリー節検証は生のヒープ文字列を使って維持した。公開SAVE/LOADへの統合は引き続き620で行う。

## P03b Stateから新形式へのエンコード（620配下623）

src/core/image_encoder.zigにmeasure/encodeと呼出元Workspaceを追加。到達可能グラフを収集して正確な必要長を求め、出力不足はバイト列の変更前に拒否する。型付き参照の破損等も収集時に検査する。Word/Opを618の正規化ライターで書き、インライン化・call_colon・プリミティブ特殊化を保存用のcall/branch/call_builtinへ戻す。実行中のコードは変更しない。

名前・システム・使用中データ・ソース表に再配置表と到達可能ヒープを加え、CRCを付け、生成物を構造パーサーで検査する。Stateと出力は別領域を使うこと。measureのWorkspace内グラフはState.memoryを借用する。encodeは毎回収集し直す。

src/tests/image_encoder_test.zigの3回帰で実Stateの定義・動的文字列・アドレス定数、同一出力の決定性、実行コードの保持、短い出力の保持、破損参照拒否、共有循環・内部参照・孤立ブロック除外と3種類のマジックを確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-encoder-test.logとp03b-encoder-minimal.log。623は完了（auto）、033e335でpush済み。

公開SAVE/LOADやState.encodeImageはまだ旧実装のまま。この段階では新形式を復元できるとは扱わない。624で組込語照合・容量確保・復元/追加・ホスト保存経路を統合するまで暫定拒否を維持する。620と親617/561/546は未完了。

## P03b 完全復元の非変更事前検証（624配下625）

src/core/image_restore_plan.zigにprepareと呼出元Planを追加。構造パーサーの後、対象Stateとメモリー構成m/l・組込語数・組込語のkind/builtin番号を照合し、名前・語・コードの容量を検査する。組込語の名前は対象ビルドのものを維持する従来方針に合わせ、利用者の名前を置く位置を計算する。

到達可能ヒープオブジェクトを対象ヒープ先頭から詰めて配置する計画を作り、各オブジェクトの新番地、heap_top、型付きセルの新格納位置・新参照値を算出する。オブジェクト内部への参照や循環を保持し、NULL・固定・データ参照はそれぞれの規則で解決する。対象の既存登録や資源は変更しない。

Planは入力と自身のWorkspaceを借用するためコピーせず、prepare成功後だけ参照する。適用前に対象Stateを変更しない。失敗時のPlanの内容は使用しない。

src/tests/image_restore_plan_test.zigの2回帰で孤立プレフィックスを除いたヒープ配置、内部参照と循環の新番地、組込語不一致・CRC破損・名前容量不足の拒否と対象の辞書・HERE・スタック保持を確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-restore-plan-test.logとp03b-restore-plan-minimal.log。625は完了（auto）、8bbdb29でpush済み。

これは検証と配置計画のみ。626で反映・追加読込・公開経路への接続を行う。SAVE/LOADの切替や復元完了とは扱わず、型付き登録の暫定拒否を維持する。

## P03b 新形式の完全復元反映（626配下627）

src/core/image_restore.zigに新形式のrestoreを追加。prepare成功後に辞書・コード・名前・保存メモリーを反映し、詰め直したヒープに管理ヘッダーとペイロードを構築する。計画内の新格納位置へ参照値を書き戻し、型付き登録を復元する。反映部は非公開で、検証後に失敗する処理を残さない。

対象の既存登録を外して反映し、語の索引・コード特殊化・インライン化・デバッグ位置・スタック等の実行状態を従来の完全復元と同様に再構築する。ブロックバッファーとそのホスト側管理は保持し、グラフィックス画像資源とTclの旧ヒープ参照は解除する。入力イメージはStateの格納領域と別に確保すること。

src/tests/image_restore_typed_test.zigの3回帰で動的文字列・文字列配列・アドレス定数と実行コードの往復、復元後の更新・再保存・再復元、詰め直した循環・内部参照、破損時の型付き辞書とスタック保持、システムルートの置換リスト、一時文字列、ブロックバッファー保持を確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-typed-restore-test.logとp03b-typed-restore-minimal.log。627は完了（auto）、649ec19でpush済み。

このrestoreは直接呼び出す内部実装であり、State.restoreImageや公開SAVE/LOADはまだ旧実装のまま。628で追加読込と公開経路を統合する。暫定拒否の2回帰も公開経路の切替時に新形式往復へ戻す。

## P03b 追加読込の非変更配置計画（628配下629）

src/core/image_append_plan.zigにprepareを追加。完全復元の構造・組込語検査を使い、追加先の語・コード・名前・データ・登録件数・ワードリストとヒープ末尾の容量を検査する。語のvalue登録は追加語IDへ、データ格納位置と参照は追加データへ、ヒープ格納位置と参照は追加先ヒープ末尾の新ブロックへ写す計画を作る。既存の空きヒープブロックを再利用しない。

利用者確認により、追加元の固定システム格納セルが追加先の既存型付き登録と重複・部分重複する場合はInvalidImage。既存の参照を上書きしない。未登録位置への追加は計画できる。この方針はP00にも追記した。

src/tests/image_append_plan_test.zigの2回帰で語/データ/ヒープの新番地、既存辞書・HERE・ヒープ・スタックの保持、システム登録競合とヒープ末尾容量不足の変更前拒否を確認する。Planは入力と自身のWorkspaceを借用し、コピーしない。成功後に対象Stateを変更すると計画は無効になる。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-append-plan-test.logとp03b-append-plan-minimal.log。629は完了（auto）、bcf4459でpush済み。

630で実際の追加反映と公開保存・読込へ接続する。語/コード/ソースファイル/ワードリスト等の反映、同一イメージ2回追加と再保存、ファイルopen前の検証を完了するまで親628/626/624/620/617/561を完了にしない。公開入口は引き続き旧実装。

## P03b 追加する語・コードの変換（630着手中）

image_append_plan.zigにrelocatedWord/relocatedOperation/relocatedWordlistを追加。新しい名前位置、定義開始HERE、語ID、colon/DOESコード範囲、分岐先、文字列の辞書番地、ユーザーワードリストを計画に沿って変換する。アドレス定数は明示登録の再配置値を使い、生の定数や数値リテラルを推測で変換しない。組込語IDは固定のままとする。範囲外の語/Opインデックスは拒否する。

image_append_plan_test.zigに1回帰を追加し、既存の2回帰と合わせて追加配置・競合/容量不足・語/コード変換を確認する。変換結果のsource_fileは、後続のソース表マージで別途対応付ける。MARKERの保存情報、DEFERのアクション、ライブラリー読込状態の反映も未接続。

通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-append-transform-test.logとp03b-append-transform-minimal.log。630は未完了（auto）。反映処理と公開SAVE/LOADの切替を実装したとは扱わない。語・コード変換部は8a24e1cでpush済み。

## P03b 新形式の追加反映（630作業中）

src/core/image_append.zigにappendを追加。非変更計画が成功した後、新しいデータ・ヒープ・語・コード・名前と型付き登録を反映する。既存ヒープは保持し、追加オブジェクトは末尾へ新規確保する。追加分の語とコードは変換済みの値を使い、語索引と実行時特殊化を再構築する。

ソースファイル表は反映前に対応を計算する。既存名を再利用し、新しい名前は空き項目へ配置する。表が満杯のときは従来どおりソース位置IDを0にし、辞書を追加できる方針を維持。読込済みフラグを統合し、DEFERのアクションとMARKERの読込履歴・ワードリストを対応付ける。グラフィックス・音声・GUI・ゲームのライブラリー状態は従来の認識条件で引き継ぐ。

image_append_typed_test.zigの3回帰で、2回追加時のヒープ独立性、文字列/定数/コードの実行、再保存と復元、ソース位置・DEFER・MARKER、破損時の辞書/スタック保持、グラフィックス語群の重複登録防止を確認。通常／全機能群無効のzig build testが成功。ログは.zig-cache/p03b-typed-append-test.logとp03b-typed-append-minimal.log。今回の追加反映部は未コミット。

630は引き続き未完了。内部の新形式appendは追加したが、公開State.appendImage/SAVE/LOADは旧実装。次は公開入口の切替、必要長/容量の確保、ホストのファイルopen前検証、旧形式拒否、既存回帰の新形式への更新を行う。親タスクを完了にしない。

## 後続のP03b / P03c

子617は616に依存する新イメージ・追加読込・事前検証。現時点の形式はSIGIMG42/43/44のまま。構造コーデックは618で実装済み。619で到達可能ヒープ収集・内部ポインター登録を行い、620で保存・復元・追加へ統合する。

617では動的文字列等の既存内部ポインターを明示登録し、ホスト資源・入力・ローカル等の除外を保存時にも検証する。現在の暫定拒否はwords_system.zigとdictionary_image.zigのrequireLegacyImageにある。型付き新形式を保存・復元できるように置き換える際、ファイルopenより前の検証・容量確保、Tcl資源解放との順序も確認する。

空／既存データありの追加、同一イメージ2回追加、再保存、NULL/固定/データ/ヒープ相互参照、破損表、容量不足、部分書込み・MOVE・FREE・FORGET/MARKERをまとめて検証するまで親561を完了にしない。P03c（562）は引き続き未着手。

## P03c ヒープと伸長バッファー（562、6語）

src/core/words_buffers.zigを追加し、既存の組込語IDを動かさず6語を末尾登録した。Gforthは動作確認の参照のみとし、実装コードを転用しない。

|語|スタック効果と動作|
|---|---|
|SAVE-MEM|( addr1 u -- addr2 u ) 新しいヒープへコピー。返却領域は呼出側がFREEする|
|EXTEND-MEM|( addr1 u1 u -- addr addr2 u2 ) uだけ拡大。addr=addr2+u1、u2=u1+u。移動し得るので返却番地を使用する|
|FREE-MEM-VAR|( descriptor -- ) 最初の2セル（長さ・番地）の領域を解放して0にする。番地がNULLなら長さも含め変更しない|
|BUFFER%|( -- alignment size ) 8と24|
|INIT-BUFFER|( descriptor -- ) 新しい3セル記述子を0初期化し、番地セルを明示登録する。既存領域を解放する語ではない|
|ADJUST-BUFFER|( u descriptor -- ) 長さを設定。容量超過時だけ再確保し、縮小時は番地・容量を保持する|

BUFFER%の配置は長さ・番地・容量の順。入力/ローカルの一時記述子は永続化の根にしない。INIT-BUFFER/ADJUST-BUFFERの番地セルは明示登録し、バッファーの移動・保存・復元に追従する。SAVE-MEMは完全な登録セルの型もコピーする。EXTEND-MEMの返却番地は自動的に外部の所有セルへ書き戻さない。FREE-MEM-VARは容量セルを変更しないので、3セルバッファーの再使用前にはINIT-BUFFERを行う。

長さ加算のオーバーフロー・ヒープ不足・範囲外・登録表不足を検査する。入力は成功するまで保持し、再確保失敗時は元の領域と記述子を保持する。割当・解放失敗は既存のALLOCATE系と同じIORをTHROWする。

p03c_test.zigの6回帰でコピー・拡大結果、強制移動・縮小・保存復元、上限値/実ヒープ不足の入力保持、NULL/不正番地の解放、型付きコピーの解放、表満杯時の非変更を確認した。通常／全機能群無効のzig build testと通常ビルドが成功。verify-p03c.pyの60ケースが指定Gforthと一致。

ログは.zig-cache/p03c-test.log、p03c-minimal.log、p03c-build.log。比較結果は.work/p03c-check/results.json。P03cは98be4f8でpush済み。Windows/Linuxはここでは実施しない。

## P03 Claude Code review

P03c was pushed as 98be4f8, then Claude Code reviewed all P03 changes. Findings were corrected and the final read-only review found no new concrete defect. See [P03 review](../reviews/P03_REVIEW.md). Ten review regressions, normal/minimal tests, the normal build, 1,742 designated-Gforth comparison cases and targeted CLI checks passed. Review fixes were committed/pushed as a6ab243; task 631 is complete with auto progress.
