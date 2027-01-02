# SIGIMG45/46/47 構造コーデック

[English](IMAGE_FORMAT45.md) · 日本語 · [目次](README.ja.md)

2026-11-13。P03bの公開SAVE/SAVESYS/復元/追加で使用する形式。[P00仕様](GFORTH_P00_SPEC.ja.md)、[P03記録](../development/P03_IMPLEMENTATION.ja.md)。コーデックはimage_format.zig、エンコードはimage_encoder.zig、完全復元はimage_restore.zig、追加配置計画はimage_append_plan.zig。旧SIGIMG44以前は拒否する。

ファイルはヘッダー、Word列、Op列、名前、論理メモリー、再配置表、ヒープオブジェクト列、CRC32の順。フレーミングの整数はLE。Word/OpのみネイティブABIを使用し、書込み時にパディングをゼロ化する。

|オフセット|バイト数|内容|
|---|---:|---|
|0|8|SIGIMG45（通常）/46（graphics）/47（audio）|
|8/12/16/20|各4|語数、Op数、HERE、名前長|
|24/28|各4|メモリー構成m/l|
|32|2|ヘッダー長112|
|34/35|各1|セル幅8、ABIエンディアン（1 LE / 2 BE）|
|36|4|予約、0|
|40/44|各4|再配置数、オブジェクト数|
|48/56/64/72/80/88|各8|Word/Op/名前/メモリー/再配置/ヒープの各節長|
|96|4|組込語数|
|100/102|各2|Word/Opのサイズ|
|104|8|ABI配置署名|

ABI配置署名はWord/Opのサイズ・アラインメント、Word全フィールドのオフセットとサイズ、Opのkind/valueオフセットに加え、WordKind/OpKind/Builtinのフィールド名とタグ値をFNV-1aで畳み込む。これはネイティブ配置の照合であり、組込語の意味やIDの互換性を保証しない。組込語一覧との照合はローダー側の責務。

メモリー節は固定システム領域、data_startからHEREまでのデータ、ソースファイル表と読込フラグ。ヒープ全体をこの節へコピーしない。

再配置レコードは32バイト。0:格納領域u8（system=1/data=2/heap=3/word=4）、1:参照領域u8（NULL=0/system=1/data=2/heap=3）、2:予約u16=0、4:語ID u32、8:格納位置u64、16:参照位置u64、24:セル幅u64=8。word以外は語ID=0、wordは格納位置=0で、利用者定数のvalueだけを対象にする。systemは論理番地、dataはdata_startから、heapは保存時mからの相対位置。NULLの参照位置は0で、systemの0は拒否する。

各ヒープ要素は24バイトのヘッダーとペイロード。ヘッダーは0:連続ID u32、4:予約u32=0、8:保存時mからのペイロード位置u64、16:サイズu64。サイズと位置は8バイト整列。元の16バイト管理ヘッダーを含む領域が重ならない昇順とし、保存時heap_top以内に収める。再配置数・オブジェクト数の上限は各2,048。

末尾4バイトは、それ以外の全バイトに対するCRC32。パーサーは節長の整合・オーバーフロー・ABI・列挙値・語/コード/データ範囲・予約領域・再配置の重複や実値との一致を検査する。明示登録だけをたどり、非ヒープのルートから到達するオブジェクトのみ許可する。ルート付き循環は有効、孤立循環は無効。生セルをアドレスと推測しない。

parseは入力と呼出元Workspaceを借用し、Stateを変更しない。戻りViewは両方の寿命に依存する。これは構造検査であり、実行可能な辞書の復元完了を意味しない。Stateからの到達可能ヒープ収集は619配下621のimage_graph.zigへ追加済み。内部ポインター生成更新の接続も622で追加済み。容量確保・組込語照合・保存/復元/追加は620〜630で公開経路へ統合済み。

The ABI signature includes the complete builtin enum. Adding builtin tags may invalidate older files using the same magic. Startup builtin count and tag matching are also strict; stable execution-token numbers alone do not guarantee acceptance across implementation revisions.

A string_value WordKind has an eight-byte data-space owner field. Its memory relocation is mandatory. A non-NULL pointer must name the start of a reachable heap payload whose first eight bytes contain a length no larger than the remaining payload. This validates known ownership without guessing pointer types from raw cells.

Macro words use the fixed case-sensitive namespace id 255, distinct from regular wordlists 1 through wordlist_count (at most 64). Word/vocabulary validation permits that fixed id; both append paths preserve it. REPLACES now uses string_value data owners as roots instead of a fixed system replacement-list head. Private in-progress capture buffers and capture targets are not persisted. Older builtin tables/ABI signatures remain incompatible even with the same image magic.

P07a adds the Word compile_only boolean to the serialized fields and ABI layout signature. The byte must be0 or1 before decoding a Word. Full restore and both append routes retain user restrictions. Earlier builtin/Word ABI signatures are rejected even though the framing magic remains SIGIMG45/46/47.

P07b adds Word.quotation for nested anonymous compiler entries. The byte must be0/1 and true only for unnamed colon words. The field and new helpers change the ABI signature. Completed bodies/macros persist; active quotation/postponing state is rejected by image graph collection and reset on full restore. Earlier ABIs remain unsupported under the same framing magic.

P07c adds eleven loop operation tags and eighteen builtin tags. DONE marks bit32 on an entry's exit target. Validation permits the known flag and an in-range code destination; append relocates the destination while retaining the flag. Inlining/lint/SEE understand the marker. Runtime Loop mode/stride/cleanup fields are not saved. OpKind/Builtin changes invalidate earlier ABIs under the same framing magic.

## P07dの前方参照

WordKind.forwardを追加。value=-1は未解決、それ以外は同じwordlistのユーザーcolonの語ID。復元時は範囲・種類・wordlistを検証し、未検証レコードを型付き値として先読みしない。辞書追加では正の対象IDを再配置する。FORGETした対象への参照は未解決に戻す。8個のBuiltin追加とWordKind追加でABI署名が変わる。SIGIMG45/46/47のフレーミングは維持するが、旧ABIイメージは再作成が必要。

## P08aの語彙ポリシー

システム領域0x0d70と0x0d78に、case-sensitiveとTABLEの警告抑制を64ビットマスクとして保持する（bit=wid-1）。固定Forth/Root/EKEYSのビットは0、Macrosは従来の別枠。未割当て語彙・固定語彙のビットや、case指定なしのsilent指定は復元前に拒否する。両辞書追加経路はユーザー語彙IDに合わせてビットを移し、追加先の設定を保持する。語彙定義のWord.valueも従来どおり再配置するが、通常のセル・定数の生widを推測して変換しない。NEXTNAMEの保留名は実行時状態であり、保存せず完全復元で解除する。追加23BuiltinとRoot項目によりABI・builtin数が変わる。フレーミングはSIGIMG45/46/47を維持し、旧ABIは拒否する。[検証](../development/P08_IMPLEMENTATION.md)。

## P08bの値・遅延語

AVALUEはVALUEの格納セルを既存の型付きメモリ登録に加える。登録がデータ・ヒープの参照とルートを保持し、完全なセル更新で追跡を更新、破損・無効化した参照は保存前に拒否する。ADDRは型付きxtと>BODY、ローカルはlocal_addressを使い、生アドレスの推測再配置を追加しない。PRESERVEの捕捉xtと完了した:ISのDEFER動作は既存の語ID再配置を使う。未初期化の-1は生リテラルで保持する。未完:ISは保存・取込みを拒否し、実行中WRAP-XTの保護ノードは保存しない。成功した完全復元の適用前に生存スコープを無効化し、事前検証失敗では維持する。Word/Opレイアウトとフレーミングは同じだがBuiltin7項目でABI・組み込み数が変わり、旧ABIのイメージは再作成が必要。[記録](../development/P08_IMPLEMENTATION.md)。

## P08レビュー補正

成功した完全復元の適用時だけ実行時の辞書世代を進め、一時CURRENTの復帰が旧widで上書きしないようにする。失敗した事前検証では世代を変えない。MAP-VOCSとWRAP-XTのガードは対象語と捕捉動作の寿命を監視し、これらも世代値も保存しない。ライブラリ失敗時は割当て数とケース/TABLEマスクを同じ時点へ戻す。Word/Op・辞書エントリ・wire ABIの追加変更はない。[レビュー](../reviews/P08_REVIEW.md)。

## P09a exception records

The P09a builtin additions and `exception_entry` WordKind change the ABI fingerprint; recreate prior images. System cells0x0d80/0x0d88/0x0d90 store WARNINGS, ASSERT-LEVEL and the next exception code. An anonymous exception dictionary entry points into data space: first-code, count, callback-xt (-1 for a copied message), byte-length (four64-bit cells), then message bytes. Validators check code/counter bounds, nonoverlap, message bounds and callback IDs. Full restore restores settings/counter. Both append paths relocate the body and group callback, preserve destination warning/assert settings, merge next-code by minimum and reject overlapping code ranges before mutation. No native function pointer is serialized.

## P09b/c source diagnostics and return extensions

The additional35 public builtins change the ABI fingerprint; recreate images from earlier/intermediate commits. Fixed64-bit cells0x0d98/0x0da0/0x0da8/0x0db0/0x0db8 hold MAXDEPTH-.S, F.S-PRECISION, BEFORE-LOCATE, AFTER-LOCATE and WHERE style (0 short,1 expanded,2 prepend). Fixed builtin VALUE addresses are checked by the shared mapping. WHERE style outside0..2 is rejected during save/parse. Full restore copies settings; append retains destination settings.

Cursor paths/windows, WHERE/BROWSE snapshots, saved exception locations, editor destination modes, editor callbacks and inspection captures are runtime state and are not image roots. Full restore invalidates views by generation; an editor callback restoring a heap cannot free a previous capture at a reused address. Compiled return extension words use builtin IDs; no host/native return pointers are serialized. Existing image paths continue to omit stacks and recorded-use history.

## 2026-11-19：語群の機能検査

EXTENSION追加では新しいmagicを増やさず、HOST-OSのBuiltin追加によりABI署名を更新する。構造コーデックは機能構成に依存せず、SAVEも構造検査を行う。実際の復元とバイト列追加はimage_restore_planで、State追加はdictionary_imageで、image_featuresの共通検査を行う。起動時の予約欄を除く追加builtin語と直接builtin Opが読込み先で除外されていれば、対象を変更する前にInvalidImageで拒否する。audio/graphicsも対象であり、従来より読込みを制限する。

予約された基本辞書欄への通常の呼出しは従来どおり読込み可能で、除外語の実行時にInvalidExecutionTokenとなる。例えばfloatの直接FLITERAL Opは事前拒否するが、F+への通常の呼出しは実行時に拒否する。生のxtをデータとして保存した場合の実行時防御も維持する。詳細は[語群基盤の設計](../design/EXTENSION_GROUP_DESIGN.ja.md)。
