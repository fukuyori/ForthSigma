# FORTH/Σ グラフィックスとサウンドのマニュアル

英語版（正）: [GRAPHICS_AND_SOUND.md](GRAPHICS_AND_SOUND.ja.md)。この日本語版は英語版の訳です。内容が異なる場合は英語版に従ってください。

Sigma のグラフィックスとサウンドは、この移植版の拡張です。誌面の FORTH/Σ には、どちらもありません。このマニュアルでは、描画、文字、Tcl/Tk、キー、マウス、アニメーション（`REQUIRE-GRAPHICS`）と、音楽、音源、録音した音、モジュール（`REQUIRE-AUDIO`）を説明します。Sigma の起動、言語、ほかの語は[ユーザーマニュアル](USER_MANUAL.ja.md)を、`SHOW` の表示先と色数は[グラフィックモードのマニュアル](GRAPHICS_MODES.ja.md)を参照してください。

まず短い例を試し、次に語の表とbackendごとの詳しい説明を読んでください。描画はメモリー上の画像に行います。SHOWの自動選択はWindows・Linux/X11・macOS AppKitのnative窓、Tk、端末の半ブロックまたはSixelの順です。LinuxではローカルX11/XWaylandを既定で有効にし、-Dx11=falseで除外できます。Wayland直接接続とnativeのTCP/SSH接続は未対応です。自動選択には共通で5秒の起動期限があります。音声は専用の処理スレッドで生成し、PCMストリームも音楽や効果音と同じミキサーへ送ります。

各節の語一覧は、WORD_REFERENCE.mdと同じ登録ソースから機械的に抽出しています。その節で扱うグラフィックス・音声・拡張機能の語を載せています。一般のForth構文と、任意に読み込むincludeファイルの定義は、それぞれの資料を参照してください。

## Boingデモ

赤白の市松模様の球が、色パレットの切替で回転し、格子の前で跳ねます。各ファイルは別々のプロセスで実行します。3つともグラフィックスと浮動小数点の語が必要で、`-Daudio=false`のビルドでは無音で動きます。

| ソース | 描画画像 | 初期ウィンドウ | フレーム制御 |
| --- | --- | --- | --- |
| [boing.fs](../../examples/boing.fs) | 320×200 | 960×600（画素を3倍表示） | 1フレーム16ms |
| [boing-hd.fs](../../examples/boing-hd.fs) | 960×600 | 960×600 | 1フレーム16ms |
| [boing-hfr.fs](../../examples/boing-hfr.fs) | 1920×1200 | 1280×800 | 120fps目標 |

Windowsではリポジトリのルートから実行します。Linux・macOSではsigma.exeをsigmaに読み替えてください。

```powershell
zig-out/bin/sigma.exe examples/boing-hd.fs
zig-out/bin/sigma.exe examples/boing-hfr.fs
```

Spaceで一時停止・再開、QまたはEscで終了します。キー入力はフォーカスのある窓または端末へ送ります。画面に合わせて窓をリサイズ・最大化できます。HD版とHFR版は床の格子を6段にし、床と壁で異なる、ゴムボールの打撃を模した合成音を使います。

HFR版は前の球・影の領域だけ背景を戻し、経過時間で動きを進めるため、フレームレートが下がってもシミュレーションの速度は落ちません。物理計算は最大8msの刻みで進め、停止後の経過時間は100msまでに制限します。負荷を下げるには、`DETAIL`を6から4に変えて1280×800描画にするか、`TARGET-FPS`を120から60に変えます。インデックス画像のパレットに収まるよう、`DETAIL`は1〜10とします。

HFR版にはネイティブの窓を推奨します。Tkや端末への出力は遅くなる場合があります。LinuxのReleaseFast版を専用Xvfbで240回動かした短い試験では、描画ループは約110〜116回／秒でした。モニターの実表示fpsの測定ではありません。非同期の`SHOW`ではフレームがまとめられる場合があり、実表示はバックエンド、画面のリフレッシュレート、負荷に依存します。16msと120fpsは制御上の目標値で、達成を保証する値ではありません。

語の一覧：[`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57)

## グラフィックス

Sigmaは、メモリ上の1枚の画像に描き、PPM、BMP、またはPNGのファイルに保存できます。グラフィックスの語は起動時の辞書にはありません。`REQUIRE-GRAPHICS` を初めて実行したときに、`GRAPHICS` 語彙と、`GFX-` の語、Forthで書いたグラフィックスのライブラリ（`src/graphics/graphics.fs` と、浮動小数点数の語がある版では `src/graphics/graphics_float.fs`。プログラムに組み込み済み）を加えます。2回目以降は何もしません。検索順序は変えないので、`ALSO GRAPHICS`（または `GRAPHICS`）で語を使えるようにします。`SHOW` の表示先と色数は、[グラフィックモードのマニュアル](GRAPHICS_MODES.ja.md)にまとめています。

```forth
REQUIRE-GRAPHICS
ALSO GRAPHICS
320 200 GFX-INIT                  \ 320×200画素の黒い画像
255 0 0 COLOR                     \ 現在の色を赤に
10 10 300 190 LINE
0 255 0 COLOR
160 100 50 CIRCLE
0 0 255 COLOR
20 120 80 50 FILL-RECT            \ 20 120 から 80×50画素
S" picture.bmp" SAVE-BMP
PREVIOUS
```

座標は左上が 0 0 です。画像の外に出た部分は切り取り、画像のずっと外を描いても、中を描くより時間はかかりません。描画の語は現在の色で描きます。現在の色は `COLOR` で決め、最初は白です。1つのセルで表す色は `$RRGGBB` です（下位24ビットより上は無視します）。画面の画素は不透明です。画面とは別に作る画像はアルファを保持できます。

native窓に短時間だけ表示するには、次の例を別のプログラムとして実行します。GFX-INITは描画画像の解像度、WINDOW-SIZEは窓の希望サイズを指定します。SHOWは画像のコピーを非同期に渡します。待機の成功は描画処理の完了を表し、画面への実提示を保証しません。窓は0.5秒後に閉じます。

```forth
REQUIRE-GRAPHICS ALSO GRAPHICS
200 120 GFX-INIT  DISPLAY-WINDOW
700 500 WINDOW-SIZE  FIT-INTEGER WINDOW-FIT
255 128 0 COLOR  10 10 180 100 FILL-RECT
SHOW  1000 WINDOW-PAINT-WAIT .
WINDOW-FRAMES . .
500 MS  WINDOW-CLOSE
```

| 語 | スタック | 説明 |
| --- | --- | --- |
| `REQUIRE-GRAPHICS` | ( -- ) | グラフィックスの語を読み込みます（初回だけ）。`TO` と同じく解析語で、定義の中では使えません。ライブラリは `BASE` によらず10進で読み、`BASE` は元のままです。 |
| `RGB` | ( r g b -- rgb ) | 赤・緑・青（各0〜255、下位8ビットだけを使う）の色 `$RRGGBB`。 |
| `COLOR` | ( r g b -- ) | 現在の色を決めます。 |
| `COLOR!`、`COLOR@` | ( rgb -- )、( -- rgb ) | 現在の色を `$RRGGBB` で決める・得る。 |
| `PSET` | ( x y -- ) | 1画素を塗ります。 |
| `CLS` | ( -- ) | 画像全体を黒にします。`CLIP!` があるときは、描ける部分だけです。 |
| `LINE` | ( x1 y1 x2 y2 -- ) | 2点を結ぶ線（両端を含む。Bresenhamの方法）。 |
| `RECT` | ( x y w h -- ) | 左上が x y で幅 w・高さ h の長方形の枠。w か h が0以下なら何も描きません。 |
| `FILL-RECT` | ( x y w h -- ) | 塗りつぶした長方形。 |
| `CIRCLE` | ( x y r -- ) | x y を中心とする半径 r の円。中点アルゴリズムと同じ画素を描きます。r が負なら何も描かず、0なら1画素です。 |
| `FILL-CIRCLE` | ( x y r -- ) | 塗りつぶした円。同じ引数の `CIRCLE` の画素をすべて含みます。 |
| `PAINT` | ( x y -- ) | x y と同じ色で上下左右につながる領域を、現在の色で塗ります。画像の外や、領域がすでに現在の色のときは何もしません。 |
| `SAVE-PPM`、`SAVE-BMP`、`SAVE-PNG` | ( c-addr u -- ) | 画像を新しいファイルに、2進のPPM（P6）、24ビットのBMP、またはPNGで書きます。ファイル操作のエラーは `THROW` します。PNGは赤・緑・青の各8ビットで圧縮しないので、大きさはBMPとほぼ同じです。PNGを読めるプログラムなら読めます。 |
| `SAVE-PNG-ALPHA` | ( c-addr u -- ) | 描画先全体をRGBA8 PNGへ保存し、アルファと透明画素のRGBも保持します。画面は不透明。CLIP!・表示色数に影響されず、エラーはTHROW。SAVE-PNGはRGBのままです。 |
| `SHOW` | ( -- ) | 画像を表示します。ホストにSigma自身のウィンドウがあれば（Windows、macOS、X11またはXWaylandのLinux）ウィンドウに、なければデスクトップで `wish` が起動できればTkのウィンドウに（[グラフィックモードのマニュアル](GRAPHICS_MODES.ja.md)を参照）、それもだめなら端末に、または `DISPLAY-TERMINAL`・`DISPLAY-WINDOW`・`DISPLAY-TK` で決めた先に表示します。 |
| `DISPLAY-AUTO` | ( -- ) | 明示した表示先と、このプロセスで記憶した自動選択の結果を解除します。次の `SHOW` はSigma自身のウィンドウ、デスクトップならTk、端末の順に試し、起動できた表示先を記憶します。保存した辞書には自動選択であることだけを残し、選ばれた表示先は引き継ぎません。明示した `DISPLAY-WINDOW` と `DISPLAY-TK` は別の表示先へ切り替わりません。 |
| `DISPLAY-TERMINAL`、`DISPLAY-WINDOW` | ( -- ) | `SHOW` の表示先を端末、またはウィンドウにします。ホストにウィンドウがなければ、`DISPLAY-WINDOW` は `HOST FUNCTION UNAVAILABLE !` になります。 |
| `WINDOW-SIZE` | ( w h -- ) | 次の `SHOW` から、ウィンドウ（と `DISPLAY-TK` のTkのウィンドウ）で、画像を w×h 画素の大きさの領域に表示します。各辺は1〜16384で、0 0（初めの値）なら画像と同じ大きさです。画像は縦横の比を保って入る最大の大きさで中央に描き、余りは黒にします。たとえば `160 120 GFX-INIT 640 480 WINDOW-SIZE` で、1画素を4×4で表示します。画像そのものと端末への表示は変えません。 |
| `FULLSCREEN` | ( flag -- ) | Sigma自身のウィンドウで画面全体を覆う（真）か、元の位置と大きさのウィンドウに戻す（偽）かを切り替えます。画面の解像度は変えません。画像はウィンドウと同じく、縦横の比を保って入る最大の大きさで描き、余りは黒にします。フルスクリーンにするとキー入力のフォーカスを、システムが許す範囲で取ります（Windowsでは、利用者がほかのプログラムを前面で使っている間は取れません。その場合はウィンドウをクリックするとキーが届きます）。利用者はAlt+Enter（macOSではControl+Command+F）で解除でき、このキーは `INKEY` に届きません。`SHOW` が表示先を決める前なら、ウィンドウはフルスクリーンで開きます。ウィンドウを閉じても、次の `SHOW` はフルスクリーンで開き直します。`DISPLAY-TERMINAL` では `HOST FUNCTION UNAVAILABLE` です。Windows、macOS（フルスクリーンのSpaceになります）、Linux（ウィンドウマネージャーがEWMHのフルスクリーンで画面を覆います）のウィンドウと、`DISPLAY-TK` のTkのウィンドウ（`wm attributes -fullscreen`。画像はTkのとおり整数倍で拡大します）が対応します。 |
| `FULLSCREEN?` | ( -- flag ) | 今フルスクリーンを求めているかを返します。利用者がキーで解除した後は偽です。 |
| `DISPLAYS` | ( -- n ) | この機械のディスプレイの今の状態を取り込み、台数を返します。下の `DISPLAY-` の語は、次に `DISPLAYS` を呼ぶまで、取り込んだときのディスプレイ i（0〜n−1）について答えます。ないディスプレイを指定すると `NUMBER ERROR !` になります。Windowsは `SHOW` の表示先によらず、ウィンドウを開く前でも取り込めます。LinuxはRandR 1.5のあるXサーバー（Waylandのデスクトップが持つXサーバーも）へ毎回別のX接続で問い合わせます。2秒の期限は接続から追加情報の取得まで全体にかかります。モニター一覧が届かなければ0台を返します。リフレッシュレートが取得できないか期限に間に合わなければ、分数は0 0です。位置、大きさ、主画面はモニター一覧から取得し、Xサーバーでは拡大率は分かりません。Linuxの`DISPLAY-WORK`は、今のデスクトップについてウィンドウマネージャーが返す作業領域を各ディスプレイと重なる部分に切り詰めます。`_NET_WORKAREA`がない・不正・取得できない場合はディスプレイ全体を使い、重なる部分がなければディスプレイの位置をxとyに使い、幅と高さを0にします。macOSは呼び出しごとに短命のAppKit/CoreGraphics子プロセスで画面一覧、位置、大きさ、作業領域、倍率、リフレッシュレートを取得します。子プロセスは最大3秒で打ち切り、失敗時は0台を返します。macOSの画素寸法はbacking pixel（論理pointに画面倍率を掛けた描画ピクセル）で、パネルのネイティブ画素数とは異なる場合があります。Windows 10 1703より前では、位置と大きさは拡大率を意識しないプログラムにWindowsが返す値で、拡大率は分かりません。保持するのは16台までです。 |
| `DISPLAY-RECT` | ( i -- x y w h ) | ディスプレイ i の位置と大きさ。単位はデスクトップのピクセルで、原点は主ディスプレイの左上です。主ディスプレイの左や上にあるディスプレイは、x や y が負になります。macOSではbacking scale適用後の描画ピクセル（論理pointに画面倍率を掛けた値）で、パネルのネイティブ画素数とは異なる場合があります。 |
| `DISPLAY-WORK` | ( i -- x y w h ) | ディスプレイ i のうち、ふつうのウィンドウが使える部分（Windowsのタスクバー、macOSのメニューバーやDockを除いた領域など）。単位は同じです。Linuxでは現在のデスクトップの作業領域を各ディスプレイに切り詰め、重なりがなければ幅と高さを0にします。macOSではbacking scale適用後の描画ピクセルで、パネルのネイティブ画素数とは異なる場合があります。 |
| `DISPLAY-SCALE` | ( i -- num den ) | ディスプレイ i の拡大率を、約分した分数で返します。100%は 1 1、150%は 3 2 です。分母が0なら、拡大率は分かりません。 |
| `DISPLAY-HZ` | ( i -- num den ) | ディスプレイ i のリフレッシュレート（Hz）を分数で返します。60 1 や、59.951 Hzなら 59951 1000 です。分母が0なら分かりません。 |
| `DISPLAY-PRIMARY` | ( -- i ) | `DISPLAYS` が取り込んだ中の主ディスプレイ。1台もなければ-1です。 |
| `WINDOW-DISPLAY` | ( -- i ) | `DISPLAYS` が取り込んだ中で、Sigmaのウィンドウがあるディスプレイ（ウィンドウの大部分がある方）。対象はホスト自身のウィンドウです。Tkのウィンドウを対象にできるのはWindowsだけで、LinuxとmacOSでは、nativeウィンドウが開いていても-1です。macOSはネイティブウィンドウへの問い合わせに失敗した場合や、応答が約1秒以内に届かない場合も-1を返します。要求と応答を合わせて約2秒かかることがあります。普段の時間は、測った機械ではmacOSで1回約1.3ミリ秒、Linuxで約0.1ミリ秒でした。毎フレーム呼ぶ代わりに、`WINDOW-CHANGES` が変わったときだけ呼ぶと短く済みます。ウィンドウがないときと、そのディスプレイが前回の `DISPLAYS` のときになかったときも-1です。 |
| `WINDOW-PIXELS` | ( -- w h ) | ホスト自身のウィンドウの、描画できる部分の今の大きさ（物理ピクセル）。利用者が枠をドラッグして変えた大きさ、フルスクリーンのときの画面全体、拡大率の違うディスプレイへ移って変わった大きさを返します。`WINDOW-SIZE` は大きさの指定で、こちらはウィンドウの実際の大きさです。`SHOW` がTkのウィンドウに表示しているとき（`DISPLAY-TK`）は、そのウィンドウの大きさを同じ物理ピクセルで返します。拡大率の違うディスプレイでは、Tkが答える数とは違います（Tk 8.6はそこでは引き伸ばして表示されます。Tkにとっての640×400は、125%では800×500画素です）。この語でTkが起動することはありません。呼ぶたびにTkへ問い合わせるので、ホスト自身のウィンドウの場合より遅くなります。そのようなウィンドウがなければ 0 0 です（`SHOW` がTkのウィンドウに表示する前、端末、物理ピクセルで大きさを取れないとき）。LinuxのXのウィンドウでも使えます。macOSの自身のウィンドウでも使え、単位はbacking pixel（pointに画面のbacking scaleを掛けた数）です（macOSのTkのウィンドウは0 0）。ホスト自身のウィンドウは、最小化している間、その前の大きさを返します。Windows 10 1703より前のWindowsでは、ディスプレイの拡大率を意識しないプログラムにWindowsが返す大きさです。 |
| `WINDOW-CHANGES` | ( -- n ) | ホスト自身のウィンドウが開いている間に、`WINDOW-PIXELS` の大きさ、ウィンドウの拡大率、ウィンドウのあるディスプレイ、ディスプレイの構成（追加、取外し、表示モードの変更）が変わるたびに増える数。ウィンドウを開いたときと閉じたときも増えます。プログラムは見た数を覚えておき、違っていたら `WINDOW-PIXELS`、`DISPLAYS`、`WINDOW-DISPLAY` を読み直します。2回の読取りの間の変化は1つずつは伝えません。語は、聞いた時点の状態を返します。この数と `DISPLAYS` が取り込む一覧は、同じ時点のものではありません。ディスプレイを1台戻したときは、一覧が変わってから4分の1秒ほどあとに数が増えました。ホストが対応していなければ0です。LinuxでもRandRの画面・CRTC・出力・リソース変更とデスクトップ作業領域の通知を数え、窓の大きさが同じでも回数が増えます。1つの構成変更を複数回数える場合があります。macOSはそれも数えます。macOSでは1つの変化が何回かに数えられることがあります（表示モードの変更で3〜5回）。数えるのはホスト自身のウィンドウだけで、Tkのウィンドウの変化は数えません。Tkで表示するプログラムは、必要なときに `WINDOW-PIXELS` を読んでください。 |
| `WINDOW-OPEN?` | ( -- flag ) | Tkを選択中はTkの画像ウィンドウ、それ以外はホスト自身のウィンドウが今開いているか。最小化中も真、閉じて隠れた後は偽です。問い合わせだけではwishを起動しません。 |
| `WINDOW-FOCUSED?` | ( -- flag ) | 選択中のTkのウィンドウ、またはホスト自身のウィンドウがキー入力を受けているか。TkのIME用ウィジェットも同じウィンドウとして扱い、別のtoplevelの入力欄は含めません。 |
| `WINDOW-MINIMIZED?` | ( -- flag ) | 選択中のTkのウィンドウ、またはホスト自身のウィンドウが最小化されているか。X11を入れたLinuxでは、取得できたWM_STATEの値をTkのキャッシュより優先し、取得できない場合はTkの値を使います。macOSでステージマネージャーが有効なときは、最小化ボタンでウィンドウが脇へ移るだけで最小化されません。macOSは最小化とみなさず、この語も偽を返します。 |
| `WINDOW-CLOSES` | ( -- n ) | 選択中のTkのウィンドウ、またはホスト自身のウィンドウについて、利用者が閉じた回数。Tkは既定では隠れ、次のSHOWで再表示します。WINDOW-KEEP-OPENが真のときは保留し、この語を読むと確認済みにします。受信済みの回数はTCL-STOP・再起動をまたいで保持し、新しいStateや保存アプリでは0です。Tkとnativeの回数は別々です。 |
| `WINDOW-KEEP-OPEN` | ( flag -- ) | 真にすると、利用者が閉じるボタン（またはシステムのキー）を押しても、ホスト自身のウィンドウは消えません。押したことは `WINDOW-CLOSES` に数えられ、プログラムが閉じるかどうかを決めます（保存していないことを知らせて確かめる、など）。閉じるときは `WINDOW-CLOSE` を呼び、閉じないならそのまま続けます。偽（初めの値）は今までどおりで、ウィンドウはすぐ消えます。プログラムが見ていないときに利用者がウィンドウを閉じられなくならないよう、決まりが1つあります。利用者が閉じるボタンを押したあと、プログラムが `WINDOW-CLOSES` を読まないうちにもう一度押すと、ウィンドウは消えます。ウィンドウを開いたままにするプログラムは、`WINDOW-CLOSES` をこまめに（フレームごとに）読んでください。あとで開くウィンドウにも効きます。nativeではWindows、Xの下のLinux、macOSに対応します。さらにTkの共通実装があります。TkはWindows・macOSとLinux（1337）で確認済みです（LinuxはTclによる要求。物理ボタン・実際のIME変換・実提示は対象外）。ほかでは指定を覚えるだけです。 |
| `WINDOW-CLOSE` | ( -- ) | 選択中のTkのウィンドウ（withdraw）、またはホスト自身のウィンドウを閉じます（nativeはウィンドウが消えるまで、最大5秒ほど待ちます。待ちが切れた場合、ウィンドウはそのあとで消え、次の `SHOW` はそれを待ってからウィンドウを開き直します）。`WINDOW-KEEP-OPEN` が真でも閉じ、`WINDOW-CLOSES` には数えません。ウィンドウがなければ何もしません。次の `SHOW` で、ウィンドウはまた開きます。nativeではWindows、Xの下のLinux、macOSに対応します。Tkの共通実装も対応し、Windowsで確認しました。TkはWindows・macOSとLinux（1337）で確認済みです（LinuxはTclによる要求。物理ボタン・実際のIME変換・実提示は対象外）。ほかでは何もしません。 |
| `WINDOW-FIT` | ( n -- ) | ホスト自身のウィンドウの中に、画像をどう置くかを決めます。ウィンドウの大きさによりません。0（初めの値）は、縦横の比を保って入る最大の大きさで中央に置きます。1は、画像の1画素を整数個の画素の正方形にして、入る最大の倍率で中央に置きます（どの画素も同じ大きさになります。ウィンドウが画像より小さいときは0と同じです）。2は、縦横の比によらずウィンドウ全体に広げます。余りは黒で、どの置き方でも `MOUSE` はマウスの下の画像の画素を返します。ほかの数は `NUMBER ERROR !` です。あとで開くウィンドウにも効きます。対応しているのは、Windowsのウィンドウ、Xの下のLinuxのウィンドウ、macOSのウィンドウです。ほかでは指定を覚えるだけで表示は変わりません（Tkのウィンドウは常に整数倍で置きます。置いた場所は `WINDOW-IMAGE-RECT` で分かります）。 数には名前があります：`FIT-ASPECT`（0）、`FIT-INTEGER`（1）、`FIT-STRETCH`（2）。`FIT-INTEGER WINDOW-FIT` と書けます。 |
| `WINDOW-ON` | ( i -- ) | ホスト自身のウィンドウを、`DISPLAYS` で取った画面 i に置きます。-1（初めの値）は場所をシステムに任せます。まだ開いていなければ次の `SHOW` でその画面に開き、開いていればすぐ、その画面の作業領域の中央へ移します。大きさは、入る限りそのままです（システムの単位で保つので、拡大率の違う画面では、利用者が移したときと同じく `WINDOW-PIXELS` が変わります）。フルスクリーンのウィンドウは、フルスクリーンを解いて移し、新しい画面を覆います。あとで開くウィンドウにも効きます。うまくいったかどうかは返さず、ウィンドウの場所は `WINDOW-DISPLAY` で分かります。ウィンドウを開くときにその画面がなければ、場所はシステムが決め（ふつうは主画面）、画面が戻っても自動では移しません。`DISPLAYS` が数えていない番号は `NUMBER ERROR !` です。Tkのウィンドウと端末では指定を覚えるだけです。辞書イメージには入りません。macOSのウィンドウで確認済みです。Xの下のLinuxでは、起動前指定、2画面間の移動、全画面中の移動と通常表示の中央への復帰を確認しました。移動先に入らない通常サイズの縮小と、1倍と2倍の混在倍率も確認しました。物理的な切断・再接続も確認しました。指定した画面がない間に開いた窓は、再接続後も主画面にとどまり（10秒間観測）、明示的なWINDOW-ONで副画面へ移りました。Windowsは100%・125%の3画面で93段階を確認しました。配置、全画面のclose/reopen、DPIの切替え、最小化・最大化中の移動を含みます。最大化中の移動では、再び最大化するときにウィンドウが活性化する可能性があります。Windowsの物理切断・再接続も確認しました。全画面の退避、画面不在中の再表示、再接続後10秒の位置維持と明示的な選び直しが成功しました。[Windows検証](../validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md)を参照してください。 |
| `WINDOW-TITLE` | ( addr u -- ) | ウィンドウのタイトルバーの文字を決めます（`S" My Game" WINDOW-TITLE`）。開いているウィンドウではすぐ変わり、あとで開くウィンドウにも効きます。空の文字列で、初めの「FORTH/Sigma graphics」に戻ります。文字はUTF-8で255バイトまでです。長すぎると `STRING TOO LONG !`、UTF-8として正しくないと `NUMBER ERROR !` で、題名は変わりません。改行などの制御文字は空白になります。Windows、macOS、Xの下のLinuxのウィンドウと、Tkのウィンドウに効きます（Tk 8.6は、絵文字のようにU+FFFFを超える文字を正しく出せないことがあります）。端末では指定を覚えるだけです。辞書イメージには入りません。 |
| `WINDOW-IMAGE-RECT` | ( -- x y w h ) | ウィンドウが今、画像を置いている長方形。単位はウィンドウの描画できる部分（`WINDOW-PIXELS`）の画素で、x と y はその左上からの位置です。200×120の画像を700×500のウィンドウに表示すると、`0 WINDOW-FIT` で `0 40 700 420`、1で `50 70 600 360`（3倍）、2で `0 0 700 500` です。値は、聞いた時点のウィンドウの大きさ・画像の大きさ・`WINDOW-FIT` から計算します。どれかが変わった直後は、ウィンドウがまだその位置に描き直していないことがあります。ホスト自身のウィンドウは、最小化している間、その前の大きさでの長方形を返します。そのようなウィンドウがないときと、画像を表示する前は、0 が4つです。`SHOW` がTkのウィンドウに表示しているときは、Tkのウィンドウでの長方形を、同じ物理ピクセルで返します（Tkが未マップ・非表示と判定している間は0が4つです。マップしたまま最小化するXWaylandでは長方形を取得できる場合があります。ウィンドウを小さくした直後は、長方形がウィンドウの外にはみ出すことがあります。Tkへ3回（大きさを変えている最中は最大9回）問い合わせるので、ホスト自身のウィンドウの場合より遅くなります）。Tkは `WINDOW-FIT` の指定によらず、縦横の比を保った整数倍で中央に置きます（200×120の画像を700×500のTkのウィンドウに表示すると、どの `WINDOW-FIT` でも `50 70 600 360` です。125%のディスプレイではウィンドウが875×625画素になり、`62 87 750 450` です）。 |
| `WINDOW-SMOOTH` | ( flag -- ) | ホスト自身のウィンドウが、画像を拡大・縮小して表示するときの画素の作り方を決めます。偽（初めの値）は、表示する各画素に、その位置が入っている画像の1画素をそのまま使います。倍率が整数でないと、画像の画素の幅や高さがそろわず（文字や細い線がでこぼこに見えます）、縮小すると行や列が抜けます。真は、表示する各画素を、それが覆う画像の部分の平均にします。画像のどの画素も同じ大きさになり、境目の画素だけが両側の色を混ぜた色になります（全体はぼやけません）。縮小しても、どの画素も少しずつ残ります。真のほうが遅くなります。測定した機械では、1画素を変えて `SHOW` を呼び `WINDOW-PAINT-WAIT` で待つループの1フレームあたりの時間（200フレームの平均を何回か測った中央値。表示のしかた4通り）が、偽で0.2〜0.8ミリ秒のところ、真では0.9〜4.3ミリ秒でした（リリースビルド。320×200から1280×800の画像を、1700×1000までのウィンドウに表示）。大きい画像を縮めるときは、真ではさらに時間がかかります。1700×1000のウィンドウで、2560×1440の画像は約20ミリ秒、3840×2160は約34ミリ秒、7680×4320は約87ミリ秒でした（偽では約2、4、11ミリ秒）。整数倍のときは、どちらでも同じ表示で、時間も同じです。あとで開くウィンドウにも効きます。nativeではWindows、Xの下のLinux、macOSに対応します。Tkは補間せず、真偽どちらもphotoのzoom/subsampleによる最近傍の拡大・縮小を使います。指定はnative窓用に保持します。`IMAGE-SMOOTH`は回転コピーの別の設定です。 |
| `WINDOW-FRAMES` | ( -- shown painted-through ) | `SHOW` は画像をホスト自身のウィンドウへ渡して戻ります。ウィンドウはそのすぐあとに描き、描くより速く画像が来たときは最新のものだけを描きます。`shown` はこの実行で `SHOW` がウィンドウへ渡した画像の数、`painted-through` はウィンドウが最後に描いた時点で渡されていた数です。ウィンドウが最新の画像を描き終えていれば、2つは等しくなります。ホストが対応していなければ、どちらも0です。 `painted-through` は「何番目の画像まで描いたか」で、描いた枚数ではありません。ウィンドウが描かずに飛ばした画像の分も進みます。 |
| `WINDOW-PAINT-WAIT` | ( ms -- flag ) | 最後の `SHOW` で渡した画像の全体をホスト自身のウィンドウが描くまで待ち、描いたかどうかを返します。待つのは最大 ms ミリ秒です（60000より大きい数は60000として扱います）。ちょうどウィンドウが描いている最中なら、それとは別に画像1枚を描く時間だけ長くかかり、その間に描き終えた画像は「描いた」に数えます。そのようなウィンドウがなければすぐ偽を返し、待っている間にウィンドウが閉じられたときと、時間が切れたときも偽です（最小化したウィンドウは描きません）。キーやCtrl+Cでは待ちを止められないので、短い時間を指定してください。分かるのはウィンドウが描いたことまでで、画像が画面に出たことまでは分かりません。Linuxでは、送った描画をXサーバーが処理し終えた時点で「描いた」に数えます。macOSでは、AppKitがウィンドウを描き終えた時点で数えます（ウィンドウサーバーが次の合成で表示します）。macOSは最小化中のウィンドウも描くため（Dockの中の絵を最新に保つため）、最小化中でも真を返すことがあります。 |
| `VSYNC-WAIT` | ( -- flag ) | システムが次に画面を合成するまで待ち、待てたかどうかを返します。合成はディスプレイのリフレッシュに合わせて行われます。ホストが対応していなければすぐ偽を返し、0.1秒より長くかかったとき（ディスプレイが休止中など）も偽です。真を返している間は、描いて `SHOW` を呼び、`VSYNC-WAIT` を呼ぶループが、`FRAME` を使わなくてもシステムの合成の周期で回ります。偽を返したときは待っていないので、そのときは `FRAME` で待つようにしてください。待ちが長くかかりすぎたあとは、その合成が終わるまで、すぐ偽を返します。リフレッシュレートの違うディスプレイがある機械で、どのディスプレイの周期になるかはシステムが決めます。画像が画面に出た時刻はシステムが知らせないので、この語でも分かりません。WindowsではTk以外の表示先でDwmFlushを使い、画面を1回合成するまで待ちます（特定のディスプレイの垂直同期ではありません）。 `DISPLAY-TK`、または `DISPLAY-AUTO` がTkを選んで `SHOW` している間はすぐ偽を返します。LinuxはXに合成を待つ簡単な方法がないため偽、macOSも未対応のため偽です。 |
| `MOUSE-CURSOR` | ( flag -- ) | ネイティブまたはTkのウィンドウの画像上で、マウスカーソルを表示する（真）か隠す（偽）かを切り替えます。初めは表示します。 |
| `TERMINAL-BLOCKS`、`TERMINAL-SIXEL` | ( -- ) | 端末への表示を、半角ブロック（既定）またはSixelにします。 |
| `DISPLAY-COLORS` | ( n -- ) | `SHOW` の色数を、フルカラー（0、既定）か、2、16、256色にします。色数の少ない端末や、昔のパソコンのような見た目のためです。2は明るさによる白黒、16はANSIの色（エスケープの30〜37と90〜97。近い色はxtermの既定の見え方で選ぶので、端末によっては違って見えます）、256はxtermの6×6×6の色と24段階の灰色（`ESC [ 38 ; 5 ; n m`）です。Sixelとウィンドウも同じ色を使います。画像の色は変わらないので、ファイルにはフルカラーで保存されます。ほかの値は `NUMBER ERROR !` になります。 |
| `DITHER` | ( flag -- ) | 色数を減らすとき、4×4のBayerの模様で色を混ぜる（真）か、いちばん近い色にする（偽、既定）かを決めます。模様は位置で決まるので、アニメーションでもちらつきません。 |
| `GFX-INIT` | ( w h -- ) | 新しい黒い画像を作ります。幅・高さは各1〜16384画素で、画像は1 GiBまでです（1画素4バイト）。新しい画像を作れなかったときは、前の画像が残ります。 |
| `GFX-WIDTH`、`GFX-HEIGHT` | ( -- n ) | 描画先の画像（[画像](#画像)を参照）の大きさ。描画先が画面で `GFX-INIT` の前なら0です。 |
| `GFX-PSET` | ( x y rgb -- ) | 1画素を色 rgb で塗ります。 |
| `GFX-PGET` | ( x y -- rgb ) | 1画素の色。画像の外は-1です。 |
| `CLIP!` | ( x y w h -- ) | これ以降、描画の語は、描画先の画像のうち x y から w×h の長方形の中の画素だけを変え、ほかの画素はそのままにします。ゲームの画面、得点の欄、小さい地図などを、互いを気にせずに描けます。対象は、点、線、長方形、円、`PAINT`（塗る範囲は長方形の端で止まります）、`CLS`（長方形の中だけを消します）、文字、`COPY-RECT` と `PUT-IMAGE`、`GFX-RGB`、ゲーム用の描画の語（スプライト、タイルマップ、色番号の絵、`RASTER-SCROLL` と `RASTER-COLOR`）です。長方形は画像の中に切り取られ、画像の外にある長方形を指定すると、どこにも描けなくなります。設定は画像ごとに持ちます。`DRAW-TO` でほかの画像へ切り替えるとその画像の設定で描き、戻すと元の画像の設定に戻ります。新しい画像には設定がありません。読取り（`GFX-PGET`、コピー元の画像）と `SHOW` は切り取りません。w か h が負なら `NUMBER ERROR !` です。 `DRAW-SPRITES` は、`CLIP!` に関係なく行ごとのスプライトを数えます。描ける部分の外にあるスプライトも、その行の数に入ります。GUIの語（`REQUIRE-GUI`）は、描く絵だけが切り取られます。効くのは、その語が描く画像の `CLIP!` です（`GUI-ASK`、`GUI-MESSAGE`、`GUI-CHOOSE`、`GUI-CHOOSE-XT` は、その前の描画先によらず画面に描きます）。マウスに反応する範囲は変わらないので、描かれていない部品もクリックを受けます。GUIの語は `CLIP!` の設定を変えません。 |
| `CLIP@` | ( -- x y w h ) | 描画先の画像のうち、描ける部分。`CLIP!` の長方形を画像の中に切り取ったもの、設定がなければ画像全体（0 0 と画像の大きさ）です。どこにも描けないときは、w か h が 0 です。 |
| `NO-CLIP` | ( -- ) | 描画先の画像の全体に、また描けるようにします。 |
| `IMAGE-KEEP-ALPHA` | ( flag -- ) | `LOAD-IMAGE` が、ファイルのアルファ（各画素がどれだけ見えるか。アルファチャンネル、PNGの `tRNS` チャンク、BMPのアルファのマスク）を画像の画素に残す（真）か、今までどおり画像を不透明にして、半分より透明な画素を `TRANSPARENT` の色にする（偽、初めの値）かを決めます。アルファを持つ画像は、`IMAGE-MODE` の4と5で使います（やわらかい輪郭、煙、ガラスなど）。色はファイルのとおりで、アルファを掛けた値ではありません。 |
| `IMAGE-MODE` 4、5 | | 0〜3のモードに加えて、4は、コピー元の各画素を、その画素自身のアルファで、そこにある画素の上に重ねます（0ならそこにある画素のまま、255なら置き換え、不透明な画素の上では128で半分ずつ混ぜます）。5は、そのアルファに `IMAGE-ALPHA`÷255 を掛けて重ねます（全体を薄くできます）。不透明な画像の上では結果も不透明です。アルファを持つ画像の上ではアルファも合成するので、表示の前に画像どうしを重ねておけます。ほかのモードと同じく、`TRANSPARENT` の色は先に除きます。0〜3のモードはアルファを見ないので、結果は今までと同じです。 |
| `GFX-ALPHA-PSET` | ( x y a -- ) | 描画先の画像の画素 x y のアルファを a（0〜255）にします。色は変わりません。`NEW-IMAGE` の画像に、描画でアルファを付けるための語で、`CLIP!` に従います。画面にはアルファを設定できません（`INVALID IMAGE HANDLE`）。画面は、何をコピーしても常に不透明です。 |
| `GFX-ALPHA-CLS` | ( a -- ) | 描画先の画像（`CLIP!` があれば描ける部分）のすべての画素のアルファを a にします。色は変わりません。`CLIP!` がなければ、`0 GFX-ALPHA-CLS` で画像全体が透明になります。画面には使えません。描画の語（線・図形・文字）は、描いた画素を不透明にします。半透明の図形を描くには、`0 GFX-ALPHA-CLS` で透明にした画像に描き、その画像を `IMAGE-MODE` 5 と `IMAGE-ALPHA`（半分なら128）でコピーします。 |
| `GFX-IMAGE-ALPHA@` | ( img x y -- a \| -1 ) | 任意の画像の画素 x y のアルファ。不透明な画素（画面のすべての画素と、アルファなしで作った画像の画素）は255、画像の外は-1です。 |
| `COPY-ROTATED-RECT` | ( src sx sy w h cx cy angle100 xscale1000 yscale1000 -- ) | 画像 src の sx sy から w×h の長方形を、回して拡大・縮小して、描画先の画像に描きます（向きを変える機体、回る弾、ズームする絵など）。長方形の w/2 h/2 の画素が画素 cx cy に来て、長方形はそこを中心に時計回りに angle100 だけ回ります。angle100 の単位は100分の1度です（9000で4分の1回転。負の数を含めてどんな数でも指定できます）。長方形自身の幅と高さの方向に、それぞれ xscale1000、yscale1000 の1000分の1倍になります（1000でそのまま、2000で2倍、500で半分。1〜64000）。`TRANSPARENT`、`IMAGE-MODE`、`IMAGE-ALPHA`、`CLIP!` は `COPY-RECT` と同じように効きます。`IMAGE-FLIP` と `IMAGE-SCALE` は効きません。どちらかの画像の外にあたる部分は描きません。angle100 が0で倍率が両方1000なら、`COPY-RECT` が cx−w/2、cy−h/2 に描くものと同じです。描画先の画像自身をコピー元にはできません（`NUMBER ERROR !`。倍率が1〜64000の外のときも同じです）。実行時の計算はすべて整数で行うので、同じ実行ファイルはどの機械でも同じ画素を描き、浮動小数点の語を外したビルドでも使えます。 |
| `PUT-ROTATED` | ( src cx cy angle100 scale1000 -- ) | 画像 src の全体を、中央を cx cy に置き、angle100 だけ回して、縦横とも scale1000 の1000分の1倍で描きます。`SHIP 160 100 4500 1000 PUT-ROTATED` は45度回して描きます。 |
| `IMAGE-SMOOTH` | ( flag -- ) | `COPY-ROTATED-RECT` と `PUT-ROTATED` が、描く各画素の色をコピー元からどう取るかを決めます。偽（初めの値）は、その位置が入っているコピー元の画素をそのまま使います（くっきりした、昔の機械のような絵）。真は、まわりの4画素を近さで重み付けして混ぜます（なめらかですが、遅くなります）。真のとき、長方形の端や `TRANSPARENT` の色の隣の画素は、一部だけ見える画素になります。`IMAGE-MODE` の4はその分だけ下地の上に重ねるので、縁がやわらかくなります。0〜3のモードは、半分以上見える画素を描きます。半分より小さく縮めるときも、各画素が読むのはまわりの4画素だけなので、細い線が消えることがあります。大きく縮めた絵が要るときは、小さな画像を前もって用意してください。 |
| `GFX-HLINE` | ( x1 x2 y rgb -- ) | x1からx2まで（両端を含む）の横線を引きます。 |
| `GFX-CLS` | ( rgb -- ) | 画像全体を色 rgb で塗ります。`CLIP!` があるときは、描ける部分だけです。 |
| `GFX-SAVE-PPM`、`GFX-SAVE-BMP`、`GFX-SAVE-PNG` | ( c-addr u -- ior ) | `SAVE-PPM`・`SAVE-BMP`・`SAVE-PNG` と同じですが、`THROW` せずに ior（0かエラー）を返します。`-Dfiles=false` の版でも使えます。 |
| `GFX-SAVE-PNG-ALPHA` | ( c-addr u -- ior ) | SAVE-PNG-ALPHAと同じ保存処理で、THROWせずiorを返します。-Dfiles=falseでも使えます。 |
| `GFX-SHOW-BLOCKS`、`GFX-SHOW-SIXEL`、`GFX-SHOW-WINDOW` | ( -- ) | 画像を、端末に半角ブロックで、Sixelで、またはウィンドウに表示します。 |
| `GFX-WINDOW?` | ( -- flag ) | ホストが画像をウィンドウに表示できれば真。 |
| `GFX-COLOR-MODE` | ( n flag -- ) | `GFX-SHOW-` の語の色数。`DISPLAY-COLORS` と `DITHER` と同じです（`SHOW` が毎回渡します）。 |

`GFX-` の語は、ライブラリを書くための基本の語です。ほかの語はForthの定義なので、`SEE`・`LOCATE`・`WHERE` で中身を見られます。計算があふれないように、座標と大きさは、`LINE`・`RECT`・`FILL-RECT` では -2^61〜2^61、円では -2^30〜2^30 に制限してから描きます（それを越える値の円は、値を上限に寄せて描きます）。`PAINT` は、まだ塗っていない行をヒープに置きます。非常に複雑な領域ではヒープが足りなくなり、`CANNOT ALLOCATE MEMORY !`（THROW -524）になります（そのときは途中まで塗られます）。

エラー: 大きさが範囲外なら `NUMBER ERROR !`、ホストが画像の領域を確保できなければ `OUT OF MEMORY !`、`GFX-INIT` の前に画像を使うと `NO GRAPHICS IMAGE !`（THROW -271）、`-Dgraphics=false` の版の `REQUIRE-GRAPHICS` は `GRAPHICS UNAVAILABLE !`（THROW -270）です。ライブラリの読み込みに失敗したときは、`REQUIRE-GRAPHICS` が加えたものをすべて取り除きます。`FORGET` や `MARKER` で `GRAPHICS` 語彙や `GFX-INIT` を消したあとは、`REQUIRE-GRAPHICS` でもう一度読み込めます。それより後ろの語だけを消した場合（`FORGET GFX-WIDTH` など）は、`REQUIRE-GRAPHICS` は何もせず、消えた語は戻りません。

Sigmaを作り直さずにライブラリの変更を試すには、組み込みのライブラリを読み込んでから、変えたファイルを `GRAPHICS` に読み込みます。その語が組み込みの語に代わります: `REQUIRE-GRAPHICS ALSO GRAPHICS DEFINITIONS DECIMAL INCLUDE src/graphics/graphics.fs`。

端末では、1文字で上下2画素を、24ビット色のエスケープで表示します。多くの端末（Windows Terminal と Windows のコンソール、xterm、GNOME Terminal など）で表示できます。画像が端末より大きいときは、縦横比を保って端末に収まるように縮め、縮めた1画素は元の画素の平均の色にします。1行はプロンプトのために残します。出力が端末でないとき（パイプやファイル）は、80桁24行とみなします。Sixel（`TERMINAL-SIXEL`）は、対応した端末では本物の画素で、216色で表示します。対応していない端末では、乱れた文字が出るか、何も表示されないことがあります。Windowsのコンソールは、UTF-8のコードページで半角ブロックを表示するので、Sigmaは書いている間だけコードページをUTF-8にして、終わったら元に戻します。

Windowsのウィンドウは専用のスレッドで動くので、Forthが入力を待っている間も、動かす・大きさを変える（画像はそれに合わせて伸び縮みします）・閉じることができます。キー入力はコンソールのままです。`SHOW` のたびに今の画像を描き直し、画像の大きさか `WINDOW-SIZE` の大きさが変わればウィンドウの大きさも合わせます（`WINDOW-SIZE` がなければ、1600×1200画素より大きい画像や、タスクバーを除いた画面の作業領域に入らない画像は縮めて表示します）。大きさを合わせたウィンドウは、入る範囲で作業領域の中へ動かします。Windows 10 1703以降では、ウィンドウは画面ごとのDPIに対応していて、大きさは画面の画素で数えます。そのためWindowsが画像を引き伸ばすことはなく、拡大率が100%より大きい画面では、同じ `WINDOW-SIZE` でも、Windowsが拡大していた以前のSigmaより小さく見えます。DPIの違う画面へ移したウィンドウは、描画領域をDPIの比で拡縮します（100%で640×400なら150%で960×600）。それより古いWindowsでは、ウィンドウはDPIに対応しません。ウィンドウの大きさを変えると、画像は縦横の比を保って描き直し、余りは黒にします。`MOUSE` はマウスの下の画像の画素を返します。ウィンドウがフォーカスかマウスを失ったときは、押していたボタンを離したことにし（`MOUSE-EVENT` にも離したことが届きます）、ウィンドウを閉じたあとの `MOUSE` は -1 -1 を返します。閉じたウィンドウは、次の `SHOW` で開き直します（ウィンドウが閉じるのとちょうど同時に表示した画像は、そのときまで表示されないことがあります）。`SHOW` がウィンドウの作成を待つのは最大5秒で（自動表示が初めて表示先を選ぶときは、ウィンドウとTkのウィンドウで合わせて5秒、ウィンドウはそのうち最大2秒）、時間内に作れなければ、Sigmaが終わるまでウィンドウを作り直しません。自動表示では、初めて表示先を選ぶときならTkのウィンドウか端末へ進みます。すでにウィンドウを選んでいたときは、その `SHOW` が `HOST FUNCTION ERROR`（-265）になり、次の `SHOW` で次の表示先へ進みます。`DISPLAY-WINDOW` のときは -265 になります。macOSにもSigma自身のウィンドウ（AppKit）があり、LinuxにはX11またはXWaylandのウィンドウがあります（このページの冒頭を参照）。ほかでは、`SHOW` は、Tcl/Tkのあるデスクトップではそのウィンドウに、ほかでは端末に表示します。

画像は辞書の一部ではありません。`SAVE` と `SAVESYS` はグラフィックスの語とそれを使う語を保存しますが、画素は保存しないので、プログラムは起動後に `GFX-INIT` で画像を作ります。辞書は、読み込んだときのグラフィックスのライブラリを持ち続けます。`REQUIRE-GRAPHICS` は新しい版のライブラリの語を加えないので、それを使うには、その辞書をソースから作り直します。

保留中にWINDOW-KEEP-OPENを偽へ戻すと、nativeとTkとも保留だけを捨て、ウィンドウは閉じません。次の利用者の閉じる要求で閉じます。動作中wishへの設定送信がホスト障害で失敗すると、そのwishを終了し、次回SHOWで現在の設定を渡し直します。

語の一覧：[`GRAPHICS`](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [GUI](../word-reference/WORD_REFERENCE.md#w-464f5254483a475549), [DRAW-SPRITES](../word-reference/WORD_REFERENCE.md#w-47414d453a445241572d53505249544553), [RASTER-COLOR](../word-reference/WORD_REFERENCE.md#w-47414d453a5241535445522d434f4c4f52), [RASTER-SCROLL](../word-reference/WORD_REFERENCE.md#w-47414d453a5241535445522d5343524f4c4c), [`CIRCLE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434952434c45), [`CLIP!`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434c495021), [`CLIP@`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434c495040),
[`CLS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434c53), [`COLOR`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f52), [`COLOR!`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f5221), [`COLOR@`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f5240), [COPY-RECT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f50592d52454354), [`COPY-ROTATED-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f50592d524f54415445442d52454354), [`DISPLAY-AUTO`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d4155544f), [`DISPLAY-COLORS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d434f4c4f5253),
[`DISPLAY-HZ`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d485a), [`DISPLAY-PRIMARY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5052494d415259), [`DISPLAY-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d52454354), [`DISPLAY-SCALE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5343414c45), [`DISPLAY-TERMINAL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5445524d494e414c), [`DISPLAY-TK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d544b), [`DISPLAY-WINDOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d57494e444f57), [`DISPLAY-WORK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d574f524b),
[`DISPLAYS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c415953), [`DITHER`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444954484552), [DRAW-TO](../word-reference/WORD_REFERENCE.md#w-47524150484943533a445241572d544f), [`FILL-CIRCLE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46494c4c2d434952434c45), [`FILL-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46494c4c2d52454354), [`FIT-ASPECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4649542d415350454354), [`FIT-INTEGER`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4649542d494e5445474552), [`FIT-STRETCH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4649542d53545245544348),
[`FRAME`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [`FULLSCREEN`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46554c4c53435245454e), [`FULLSCREEN?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46554c4c53435245454e3f), [`GFX-ALPHA-CLS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d414c5048412d434c53), [`GFX-ALPHA-PSET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d414c5048412d50534554), [`GFX-CLS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434c53), [`GFX-COLOR-MODE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434f4c4f522d4d4f4445), [`GFX-HEIGHT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d484549474854),
[`GFX-HLINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d484c494e45), [`GFX-IMAGE-ALPHA@`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494d4147452d414c50484140), [`GFX-INIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954), [`GFX-PGET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d50474554), [`GFX-PSET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d50534554), [GFX-RGB](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d524742), [`GFX-SAVE-BMP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d534156452d424d50), [`GFX-SAVE-PNG`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d534156452d504e47),
[`GFX-SAVE-PNG-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d534156452d504e472d414c504841), [`GFX-SAVE-PPM`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d534156452d50504d), [`GFX-SHOW-BLOCKS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d53484f572d424c4f434b53), [`GFX-SHOW-SIXEL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d53484f572d534958454c), [`GFX-SHOW-WINDOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d53484f572d57494e444f57), [`GFX-WIDTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d5749445448), [`GFX-WINDOW?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d57494e444f573f), [`IMAGE-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d414c504841),
[IMAGE-FLIP](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d464c4950), [`IMAGE-KEEP-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d4b4545502d414c504841), [`IMAGE-MODE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d4d4f4445), [IMAGE-SCALE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d5343414c45), [`IMAGE-SMOOTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d534d4f4f5448), [`INKEY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494e4b4559), [`LINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c494e45), [`LOAD-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c4f41442d494d414745),
[`MOUSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f555345), [`MOUSE-CURSOR`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d435552534f52), [`MOUSE-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d4556454e54), [`NEW-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4e45572d494d414745), [`NO-CLIP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4e4f2d434c4950), [`PAINT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5041494e54), [`PSET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a50534554), [PUT-IMAGE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5055542d494d414745),
[`PUT-ROTATED`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5055542d524f5441544544), [`RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a52454354), [`RGB`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a524742), [`SAVE-BMP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a534156452d424d50), [`SAVE-PNG`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a534156452d504e47), [`SAVE-PNG-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a534156452d504e472d414c504841), [`SAVE-PPM`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a534156452d50504d), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57),
[TCL-STOP](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d53544f50), [`TERMINAL-BLOCKS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5445524d494e414c2d424c4f434b53), [`TERMINAL-SIXEL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5445524d494e414c2d534958454c), [`TRANSPARENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5452414e53504152454e54), [`VSYNC-WAIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5653594e432d57414954), [`WINDOW-CHANGES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4348414e474553), [`WINDOW-CLOSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d434c4f5345), [`WINDOW-CLOSES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d434c4f534553),
[`WINDOW-DISPLAY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d444953504c4159), [`WINDOW-FIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d464954), [`WINDOW-FOCUSED?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d464f43555345443f), [`WINDOW-FRAMES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4652414d4553), [`WINDOW-IMAGE-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d494d4147452d52454354), [`WINDOW-KEEP-OPEN`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4b4545502d4f50454e), [`WINDOW-MINIMIZED?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4d494e494d495a45443f), [`WINDOW-ON`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4f4e),
[`WINDOW-OPEN?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4f50454e3f), [`WINDOW-PAINT-WAIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d5041494e542d57414954), [`WINDOW-PIXELS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d504958454c53), [`WINDOW-SIZE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d53495a45), [`WINDOW-SMOOTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d534d4f4f5448), [GUI-ASK](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d41534b), [GUI-CHOOSE](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d43484f4f5345), [GUI-CHOOSE-XT](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d43484f4f53452d5854),
[GUI-MESSAGE](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d455353414745), [`REQUIRE-GRAPHICS`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353), [REQUIRE-GUI](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d475549)

### ディスプレイとウィンドウの語が使える範囲

描画、クリッピング、画像のアルファ、コピー、ファイル保存はメモリー上の画像を操作するので、表示backendに依存しません。SHOWは選択したbackendへ表示します。端末の半ブロックとSixelは出力形式が異なりますが、native窓の機能を備えていない点は同じです。

次の表は、該当backendだけで窓を開いた場合です。nativeはWindows、Linux/X11、macOS AppKitを指します。ディスプレイ情報はSHOWとは独立してOSから取得します。端末を選んでいても、利用可能なXサーバーがあればDISPLAYSで情報を取得できます。

| 語・機能 | Windows native | Linux/X11 native | macOS native | Windows Tk | Linux/X11 Tk | macOS Tk | 端末（半ブロック・Sixel） |
| --- | --- | --- | --- | --- | --- | --- | --- |
| DISPLAYSとDISPLAY-RECT/WORK/SCALE/HZ/PRIMARY | 対応します | RandR 1.5。倍率は不明です | 期限付きprobeで取得します | OSの情報を取得します | Xの情報を取得します | OSの情報を取得します | OSから取得可能な情報を返します |
| WINDOW-DISPLAY | 画面番号です | 画面番号です | 画面番号です | 画面番号です | -1です | -1です | -1です |
| WINDOW-PIXELS | 物理ピクセルです | Xサーバーの画素です | backing pixelです | 物理ピクセルです | Xサーバーの画素です | 0 0です | 0 0です |
| WINDOW-CHANGES | nativeの変更回数です | nativeの変更回数です | nativeの変更回数です | 0です | 0です | 0です | 0です |
| WINDOW-OPEN?, WINDOW-FOCUSED?, WINDOW-MINIMIZED?, WINDOW-CLOSES | 対応します | 対応します | 対応します | 対応します | 対応します | 対応します | 偽・0です |
| WINDOW-KEEP-OPEN, WINDOW-CLOSE | 対応します | 対応します | 対応します | 対応します | 対応します | 対応します | 端末の窓は操作しません |
| WINDOW-FIT | 3方式に対応します | 3方式に対応します | 3方式に対応します | native用の設定です。Tkは整数倍です | native用の設定です。Tkは整数倍です | native用の設定です。Tkは整数倍です | native用の設定です |
| WINDOW-ON | nativeを配置します | nativeを配置します | nativeを配置します | Tkは配置しません | Tkは配置しません | Tkは配置しません | 端末は配置しません |
| WINDOW-TITLE | 対応します | 対応します | 対応します | 対応します | 対応します | 対応します | 端末の題名は変えません |
| WINDOW-IMAGE-RECT | 対応します | 対応します | 対応します | 対応します | 対応します | 0が4つです | 0が4つです |
| WINDOW-SMOOTH | 対応します | 対応します | 対応します | 補間しません | 補間しません | 補間しません | 端末表示は補間しません |
| WINDOW-FRAMES, WINDOW-PAINT-WAIT | 回数・待機に対応します | 回数・待機に対応します | 回数・待機に対応します | 0 0・偽です | 0 0・偽です | 0 0・偽です | 0 0・偽です |
| VSYNC-WAIT | 期限付きDwmFlush待機です | 常に偽です | 常に偽です | 常に偽です | 常に偽です | 常に偽です | WindowsはDwmFlush、Linux・macOSは偽です |

WINDOW-SIZEは描画領域の希望サイズを指定し、WINDOW-PIXELSは実際のサイズを読みます。native窓はWINDOW-FITの全方式とWINDOW-SMOOTHに対応します。Tkは指定によらず整数倍のzoom/subsampleで中央に置き、補間しません。macOSのTkでは物理ピクセルを取得できず、WINDOW-PIXELSとWINDOW-IMAGE-RECTは0を返します。Linuxの寸法はXサーバーの画素であり、XWaylandではcompositorの拡大によって物理ピクセルと異なる場合があります。DISPLAY-SCALEは不明です。macOSではbacking pixel（論理ポイントにbacking scaleを掛けた値）を使い、混在倍率のデスクトップ座標は近似値です。

DISPLAYSは最大16画面のスナップショットを取得します。その番号は次の取得まで使ってください。Windowsは直接取得し、Linuxは別のX接続を使って呼出し全体を2秒に制限します。macOSは短時間だけ動くAppKit/CoreGraphicsのprobeを使い、3秒に制限します。取得失敗時は0画面、倍率や更新周波数が不明なら分母0です。DISPLAYSが0のときは番号付きのDISPLAY-語を呼ばないでください。WINDOW-CHANGESは通知の回数であり、同時点のスナップショットを並べたものではありません。変化したらDISPLAYSと窓の情報を取り直し、1回の構成変更で複数回増えることを考慮してください。

Tkや端末へ切り替えても、開いているnative窓は閉じません。Tk選択中の4つの状態語とWINDOW-CLOSEはTkを対象とし、フレーム情報は0 0、待機は偽で、nativeの結果を流用しません。WINDOW-KEEP-OPENは両backendに設定します。WINDOW-CHANGESは常にnativeの情報、WINDOW-FITも常にnativeの配置設定です。Tk選択中以外は、端末表示を選んでいても、native窓が残っていれば状態・寸法・表示矩形・所属画面・描画完了の照会はその窓を対象にします。backendを切り替える前後でWINDOW-CLOSESの差分を取らないでください。

SHOWの受理、描画処理の完了、画面への実提示は別の段階です。WINDOW-FRAMESは送信した番号とpainted-throughの番号を返し、省略された送信を描いた枚数には数えません。両方が等しいことやWINDOW-PAINT-WAITの真はbackendの描画処理完了を表し、モニターへの実提示を保証しません。LinuxではXサーバーの処理、macOSではAppKitの描画を待ちます。最小化中はWindows・Linuxのnative窓は描画せず、macOSではDock用の画像を描き続ける場合があります。VSYNC-WAITはWindowsのシステム合成に周期を合わせるだけで、特定の画面やフレームの提示を待つものではありません。偽ならFRAMEで周期を保ってください。LinuxとmacOSでは常に偽です。

Tkの状態照会はTclと往復し、保留中のイベントも処理します。TCL-EVALの結果とTCL-ERROR$は保持します。Linux/X11では開いている窓の各状態照会に別のX接続（最大2秒）も使い、WINDOW-IMAGE-RECTは寸法の問い合わせを最大3回繰り返す場合があります。毎フレームの重複した照会は避けてください。X11なしではTkの最小化キャッシュを使うため、窓をマップしたまま最小化するXWaylandでは検出できない場合があります。macOSのAquaではFocusOutがなくてもUnmapで保持キーを解放します。受信済みの閉じる回数はTCL-STOP・再起動後も残りますが、停止時の読取り上限を超えた未受信通知は数えません。WM_DELETE_WINDOWを置き換えると標準の閉じる通知も置き換わります。

検証記録は[Windowsのnative表示・接続変更・合成待機](../validation/WINDOWS_NATIVE_DISPLAY_VALIDATION.md)、[Linuxの混在倍率](../validation/LINUX_MIXED_SCALE_VALIDATION.md)と[物理的な接続変更](../validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md)、[LinuxのTk](../validation/LINUX_TK_DISPLAY_VALIDATION.md)、[macOSのTk](../validation/MACOS_TK_DISPLAY_VALIDATION.md)、[macOSの表示契約](../validation/MACOS_DISPLAY_CONTRACT_VALIDATION.md)にあります。LinuxのTkの状態遷移と閉じる要求はTclによる操作で確認しており、物理ボタン、実際のIME変換、画面への実提示を証明するものではありません。WindowsとmacOSのTkでは、実際のボタンでの最小化、復帰、閉じる操作も確認しました。現在の対応状況は[互換性](../spec/COMPATIBILITY.ja.md)にもまとめています。

これらは実行中の状態です。画面のスナップショット、描画画像、クリップ・配置設定、回数は辞書イメージに保存しません。保存アプリを新しく起動すると、これらを持たずに始まります。動いているSigmaへの復元では描画画像を消し、ホストの窓、配置設定、回数、画面のスナップショットは保持します。-Dgraphics=falseのビルドには、これらのグラフィックスの語はありません。

語の一覧：[`CLIP!`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434c495021), [`COPY-ROTATED-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f50592d524f54415445442d52454354), [`DISPLAY-AUTO`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d4155544f), [`DISPLAY-COLORS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d434f4c4f5253), [`DISPLAY-HZ`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d485a), [`DISPLAY-PRIMARY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5052494d415259), [`DISPLAY-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d52454354), [`DISPLAY-SCALE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5343414c45),
[`DISPLAY-TERMINAL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5445524d494e414c), [`DISPLAY-TK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d544b), [`DISPLAY-WINDOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d57494e444f57), [`DISPLAY-WORK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d574f524b), [`DISPLAYS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c415953), [`FRAME`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [`GFX-RGB`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d524742), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57),
[TCL-ERROR$](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d4552524f5224), [TCL-EVAL](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d4556414c), [TCL-STOP](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d53544f50), [`VSYNC-WAIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5653594e432d57414954), [`WINDOW-CHANGES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4348414e474553), [`WINDOW-CLOSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d434c4f5345), [`WINDOW-CLOSES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d434c4f534553), [`WINDOW-DISPLAY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d444953504c4159),
[`WINDOW-FIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d464954), [`WINDOW-FOCUSED?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d464f43555345443f), [`WINDOW-FRAMES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4652414d4553), [`WINDOW-IMAGE-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d494d4147452d52454354), [`WINDOW-KEEP-OPEN`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4b4545502d4f50454e), [`WINDOW-MINIMIZED?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4d494e494d495a45443f), [`WINDOW-ON`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4f4e), [`WINDOW-OPEN?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d4f50454e3f),
[`WINDOW-PAINT-WAIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d5041494e542d57414954), [`WINDOW-PIXELS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d504958454c53), [WINDOW-SIZE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d53495a45), [`WINDOW-SMOOTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d534d4f4f5448)

### 画像

`GFX-INIT` の画像（画面）のほかに、描いたり写したりするための画像を作れます。MSX2のページやAmigaのブリッターのように、スプライト、タイル、背景、一度描いて何度も写す絵などに使います。画像はハンドルで指し、`SCREEN`（0）は画面を指します。描画の語（`PSET`、`LINE`、`TEXT`、`PAINT` など）、`GFX-WIDTH`、`GFX-HEIGHT`、`SAVE-` の語は、`DRAW-TO` で選んだ画像を使います。`SHOW` は常に画面を表示します。

| 語 | スタック | 動作 |
|---|---|---|
| `NEW-IMAGE` | ( w h -- img ) | 黒い画像を作ります。各辺は1〜16384です。256枚、合計1 GiBまで（画面は数えません）で、それを超えると `OUT OF MEMORY !` です。 |
| `FREE-IMAGE` | ( img -- ) | 画像を解放します。そのハンドルはもう画像を指しません。描画先だったときは、描画先は画面に戻ります。 |
| `IMAGE-SIZE` | ( img -- w h ) | 画像の幅と高さ。画面なら画面の大きさです（`GFX-INIT` の前は0 0）。 |
| `SCREEN` | ( -- 0 ) | 画面のハンドル。 |
| `DRAW-TO` | ( img -- ) | 以後、その画像に描きます。`SCREEN DRAW-TO` で画面に戻ります。 |
| `DRAWING` | ( -- img ) | 描画先の画像のハンドル。 |
| `COPY-RECT` | ( src sx sy w h dx dy -- ) | 画像 src の sx sy にある w×h の長方形を、描画先の dx dy に写します。どちらかの画像からはみ出す部分は写しません。同じ画像の中で2つの長方形が重なってもかまいません（各画素は、上書きされる前に読みます）。 |
| `PUT-IMAGE` | ( src x y -- ) | 画像 src 全体を、描画先の x y に写します。 |
| `TRANSPARENT` | ( rgb\|-1 -- ) | `COPY-RECT` と `PUT-IMAGE` は、この色の画素を写しません。-1（初めの値）なら、すべて写します。 |
| `IMAGE-FLIP` | ( n -- ) | `COPY-RECT` と `PUT-IMAGE` で長方形を反転します。0は反転なし（初めの値）、1は左右、2は上下、3は両方です。ほかの値は `NUMBER ERROR !` です。 |
| `IMAGE-MODE` | ( n -- ) | `COPY-RECT` と `PUT-IMAGE` が画素を置く方法。0 は上書き（初めの値）、1 は XOR、2 は加算（赤・緑・青の各色は255まで）、3 は `IMAGE-ALPHA` の濃さで混ぜます。透明色の画素は先に除きます。 4と5は下の表にあります。数には名前があります：`MODE-COPY`（0）、`MODE-XOR`（1）、`MODE-ADD`（2）、`MODE-BLEND`（3）、`MODE-SOURCE-OVER`（4）、`MODE-SOURCE-OVER-FADE`（5）。 |
| `IMAGE-ALPHA` | ( n -- ) | モード3で写すものの濃さ。0 は写さず、255 はそのまま、初めは128です。各色は `(写すもの × n + 元の色 × (255 − n) + 127) ÷ 255` です。 |
| `IMAGE-SCALE` | ( n -- ) | `COPY-RECT` と `PUT-IMAGE` は、1画素を n×n で描きます。1（初めの値）〜16で、長方形は描画先で w×n、h×n の大きさになります。反転、透明色、モードも合わせて効きます。画素は混ぜません。色とアルファを混ぜてなめらかに拡大するには、角度0の `COPY-ROTATED-RECT` と `TRUE IMAGE-SMOOTH` を使います。 |
| `LOAD-IMAGE` | ( c-addr u -- img ) | PNG、BMP、PPM/PGM のファイルを新しい画像に読み込みます（下を参照）。 |

`LOAD-IMAGE` が読める形式は次のとおりです。PNG はすべての色の種類とビット深度で、インターレース（Adam7）も読めます。BMP は1、4、8、16、24、32ビットで、行が下からのものも上からのものも、色のマスク（`BI_BITFIELDS`）のものも、古い12バイトの見出しのものも読めます。RLE で圧縮したものは読めません。PPM と PGM は、2進（P6、P5）とテキスト（P3、P2）で、最大値は65535までのどの値でも読めます。16ビットの値は上位8ビットを使い、8ビットより少ない値は0〜255に広げます。IMAGE-KEEP-ALPHAが偽（初期値）のときは画像を不透明にするので、半分以上透明な画素（アルファが128未満。アルファの値、PNG の `tRNS`、BMP のアルファのマスクによる）は `TRANSPARENT` で決めた色にします。-1 なら黒にします。`TRANSPARENT` の後でスプライトを読み込めば、`PUT-IMAGE` は透明な部分を写しません。開けない・読めないファイルは、その ior で `THROW` します。ほかの形式や壊れたファイル（PNG は各チャンクの CRC と圧縮データのチェックサムを確かめます）は `IMAGE FORMAT ERROR !`（THROW -279）、各辺が16384より大きい絵は `NUMBER ERROR !` です。ファイル全体を一時的に辞書の外のメモリーに読むので、ファイルは2 GiBまでです。`-Dfiles=false` の版でも使えます。

```forth
REQUIRE-GRAPHICS  ALSO GRAPHICS
320 200 GFX-INIT
16 16 NEW-IMAGE CONSTANT BALL
BALL DRAW-TO  $FF00FF GFX-CLS  255 255 0 COLOR  8 8 7 FILL-CIRCLE  SCREEN DRAW-TO
$FF00FF TRANSPARENT
: BALLS ( -- )   10 0 DO  BALL I 30 * 10 + 90 PUT-IMAGE  LOOP ;
BALLS  1 IMAGE-FLIP BALL 0 0 PUT-IMAGE  0 IMAGE-FLIP  SHOW
```

画像を指さないハンドル（作っていない、解放した、`SAVE` や `SAVESYS` の前から持っていた）は `INVALID IMAGE HANDLE !`（THROW -278）です。同じ画像の重なる場所へ反転または拡大して写すと `NUMBER ERROR !` になるので、別の画像を経由して写してください。`IMAGE-FLIP`、`IMAGE-MODE`、`IMAGE-ALPHA`、`IMAGE-SCALE` の範囲外の値も `NUMBER ERROR !` です。画像は画面と同じく辞書の一部ではありません。辞書を復元すると（`SAVESYS` で作った実行ファイルの起動も）すべて解放されるので、プログラムは起動後に画像を作ります。保存した辞書の変数に残したハンドルは、新しい画像が同じ位置と世代番号になると、偶然その画像を指すことがあります。ハンドルを残さずに、画像を作り直してください。`TRANSPARENT`、`IMAGE-FLIP`、`IMAGE-MODE`、`IMAGE-ALPHA`、`IMAGE-SCALE` の値は、`COLOR` と同じくライブラリの変数で、辞書と一緒に保存されます。下にある `GFX-` の語は、`GFX-IMAGE-NEW` ( w h -- img )、`GFX-IMAGE-FREE` ( img -- )、`GFX-IMAGE-SIZE` ( img -- w h )、`GFX-TARGET` ( img -- )、`GFX-TARGET@` ( -- img )、`GFX-COPY` ( src sx sy w h dx dy key flip mode alpha scale -- )、`GFX-IMAGE-LOAD` ( c-addr u key -- img ior ) です。`GFX-COPY` の key は透明色で、負の数なら透明色なしです。`GFX-IMAGE-LOAD` の key は透明な画素に付ける色です。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`COLOR`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f52), [`COPY-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f50592d52454354), [`COPY-ROTATED-RECT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f50592d524f54415445442d52454354), [`DRAW-TO`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a445241572d544f), [`DRAWING`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a44524157494e47), [FILL-CIRCLE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46494c4c2d434952434c45), [`FREE-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a465245452d494d414745),
[GFX-CLS](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434c53), [`GFX-COPY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434f5059), [`GFX-HEIGHT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d484549474854), [`GFX-IMAGE-FREE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494d4147452d46524545), [`GFX-IMAGE-LOAD`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494d4147452d4c4f4144), [`GFX-IMAGE-NEW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494d4147452d4e4557), [`GFX-IMAGE-SIZE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494d4147452d53495a45), [`GFX-INIT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954),
[`GFX-TARGET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d544152474554), [`GFX-TARGET@`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54415247455440), [`GFX-WIDTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d5749445448), [`IMAGE-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d414c504841), [`IMAGE-FLIP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d464c4950), [IMAGE-KEEP-ALPHA](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d4b4545502d414c504841), [`IMAGE-MODE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d4d4f4445), [`IMAGE-SCALE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d5343414c45),
[`IMAGE-SIZE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d53495a45), [IMAGE-SMOOTH](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d534d4f4f5448), [`LINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c494e45), [`LOAD-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c4f41442d494d414745), [MODE-ADD](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d414444), [MODE-BLEND](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d424c454e44), [MODE-COPY](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d434f5059), [MODE-SOURCE-OVER](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d534f555243452d4f564552),
[MODE-SOURCE-OVER-FADE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d534f555243452d4f5645522d46414445), [MODE-XOR](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f44452d584f52), [`NEW-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4e45572d494d414745), [`PAINT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5041494e54), [`PSET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a50534554), [`PUT-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5055542d494d414745), [`SCREEN`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53435245454e), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57),
[`TEXT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54455854), [`TRANSPARENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5452414e53504152454e54), [REQUIRE-GRAPHICS](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

### 文字

`TEXT` は、文字列を今のフォントで描きます。初めは組み込みのフォントで、美咲ゴシック（門真なむ氏、自由に利用できるフォント。[THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) を参照）のASCIIの文字を、幅4画素・高さ8画素で描きます。`LOAD-FONT` はBDFのフォントファイルを読んで使い（どのOSでも）、`SYSTEM-FONT` はシステムに登録されたフォントを名前で使います（Windows、macOS、Linux）。文字列はUTF-8として読み、フォントにない文字は1つの `?` で描きます（フォントに `?` もなければ描きません）。UTF-8でないバイトも1バイトごとに同じです。制御文字は描きません。

```forth
REQUIRE-GRAPHICS  ALSO GRAPHICS
160 40 GFX-INIT
255 255 0 COLOR  S" Hello, Sigma!" 4 4 TEXT
2 TEXT-SCALE  0 255 255 COLOR
S" FORTH/Sigma" 2DUP TEXT-WIDTH  160 SWAP - 2/  20 TEXT     \ 中央にそろえる
SHOW
```

| 語 | スタック | 説明 |
| --- | --- | --- |
| `TEXT` | ( c-addr u x y -- ) | 文字列を、行の左上が x y になるように、今の色で描く。字の線の間の画素はそのまま。なめらかにしたシステムのフォントでは、縁の画素は今の色と画像の色を混ぜる。 |
| `TEXT-SCALE` | ( n -- ) | フォントの1画素を n×n 画素で描く。1〜256（ほかは `NUMBER ERROR !`）。初めは1。 |
| `TEXT-WIDTH` | ( c-addr u -- w ) | `TEXT` が今の倍率で描いたときの幅（画素）。画像は要らない。 |
| `TEXT-HEIGHT` | ( -- h ) | 今のフォントの1行の高さ（今の倍率で）。 |
| `LOAD-FONT` | ( c-addr u -- ) | 名前のBDFフォントファイルを読んで使う。開けないファイルはそのエラーを、読めるBDFフォントでないファイルは `FONT ERROR !`（THROW -272）を THROW し、フォントは元のまま。1行の高さは256画素まで、1字の幅は512画素まで。使っていたフォントは、新しいフォントを最後まで読み終えるまで残す。 |
| `SYSTEM-FONT` | ( c-addr u height -- ) | システムのその名前のフォント（Windowsでは `Consolas`、`MS Gothic`、`メイリオ` など、macOSでは `Hiragino Sans`、`HiraginoSans-W3`、`ヒラギノ角ゴシック`、`Osaka` など、Linuxでは `DejaVu Sans`、`Noto Sans CJK JP` など）を、1行 height 画素（1〜256）で、灰色の濃淡でなめらかにして使う。macOSでは、ファミリー名、フルネーム、PostScript名と、それを利用者の言語で表した名前で探す。Linuxでは、Sigmaがフォントファイル（TrueTypeとOpenType：`.ttf`、`.otf`、`.ttc`、`.otc`）を自分で読む。`/usr/share/fonts`、`/usr/local/share/fonts`、`~/.local/share/fonts`（または `$XDG_DATA_HOME/fonts`）、`~/.fonts` の下を探し、ファミリー名、フルネーム、PostScript名のどれかが指定の名前と同じフォントを使う（どの言語の名前でもよく、ASCIIの大文字と小文字は区別しない）。ファミリー名で指定したときは、標準の太さのフォントを使う。名前に `/` があれば、フォントファイルのパスとして扱う（コレクションなら最初のフォント）。Sigmaにフォントは入っていない。アクセント付きの文字を2つの字形から組み立てる一部のOpenTypeフォント（URWの `C059` など）では、アクセントなしで描かれる。フォントファイルの破損は検査しないので、信頼できるファイルだけを指定すること。フォントにない文字は `?` で描き、ほかのフォントで補わない。WindowsではU+10000以上の文字も `?` で描く。その名前のフォントがなければ `FONT ERROR !`（Linuxでは、パスのファイルがフォントでないときも）。 |
| `BUILTIN-FONT` | ( -- ) | 組み込みのフォントに戻す。 |
| `GFX-GLYPH-LOAD` | ( code -- advance \| -1 ) | 今のフォントの文字番号の字形を読み込み、ペンを進める幅を返す。フォントになければ -1。 |
| `GFX-GLYPH-BOX` | ( -- left width height ) | 読み込んだ字形の箱。ペンから `left` 画素右（負なら左）、行の上端から。 |
| `GFX-GLYPH-ALPHA` | ( x y -- a ) | 読み込んだ字形の箱の x y の濃さ。0（なし）〜255（全面）。箱の外は0。 |
| `GFX-FONT-HEIGHT` | ( -- h ) | 今のフォントの1行の高さ。 |
| `GFX-FONT-LOAD`, `GFX-FONT-SYSTEM`, `GFX-FONT-BUILTIN` | ( c-addr u -- ior ), ( c-addr u height -- ior ), ( -- ) | `LOAD-FONT`、`SYSTEM-FONT`、`BUILTIN-FONT` と同じだが、ior（0、ファイルのエラー、-272）を返す。 |

フォントは辞書の一部ではありません。`SAVE` と `SAVESYS` は保存せず、プログラムは画像がない状態で始まるのと同じく、組み込みのフォントで始まります。BDFのフォントは論理メモリの外に置きます。`LOAD-FONT` ではどのBDFフォントも使えます。例えば、漢字を含む美咲ゴシック全体（<https://littlelimit.net/misaki.htm> の `misaki_gothic.bdf`）を読み込めば、同じプログラムがどのOSでも同じ画素を描きます。システムのフォントは、OSによって描き方もフォントの名前も違います。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`BUILTIN-FONT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4255494c54494e2d464f4e54), [COLOR](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f52), [`GFX-FONT-BUILTIN`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d464f4e542d4255494c54494e), [`GFX-FONT-HEIGHT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d464f4e542d484549474854), [`GFX-FONT-LOAD`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d464f4e542d4c4f4144), [`GFX-FONT-SYSTEM`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d464f4e542d53595354454d), [`GFX-GLYPH-ALPHA`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d474c5950482d414c504841),
[`GFX-GLYPH-BOX`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d474c5950482d424f58), [`GFX-GLYPH-LOAD`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d474c5950482d4c4f4144), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954), [`LOAD-FONT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c4f41442d464f4e54), [SHOW](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [`SYSTEM-FONT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53595354454d2d464f4e54), [`TEXT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54455854), [`TEXT-HEIGHT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a544558542d484549474854),
[`TEXT-SCALE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a544558542d5343414c45), [`TEXT-WIDTH`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a544558542d5749445448), [REQUIRE-GRAPHICS](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

### Tcl/Tk

TCL の語は、Sigmaが別のプログラムとして起動するTcl/Tkのインタープリター（`wish`）でTclのスクリプトを実行します。最初に必要になったときに起動し、パイプでやり取りします。SigmaにTclのライブラリはリンクしません。これで、Tkの部品（ウィジェット）を使えるほか、`DISPLAY-TK` で画像をTkのウィンドウに表示できます。Sigma自身のウィンドウがない環境でも使えます。Tcl/Tkが入っている必要があり、`TCL-PROGRAM` で指定したプログラム、なければ環境変数 `SIGMA_WISH`、なければ `PATH` の `wish`、Windowsではそれもなければ Git for Windows に付いているもの（`%ProgramW6432%`、`%ProgramFiles%`、`%LOCALAPPDATA%\Programs` の下の `Git\mingw64\bin\wish.exe`。ふつうは `C:\Program Files\Git\mingw64\bin\wish.exe`）を使います。Linuxでは `tk` のパッケージにあります。macOSでは `brew install tcl-tk` で入れます。システムの `/usr/bin/wish`（Tcl/Tk 8.5）は最近のmacOSでは起動しないので、Sigmaは `PATH` のそれを飛ばし、`PATH` にほかの `wish` がなければ、Homebrewのもの（`/opt/homebrew/bin/wish`、`/usr/local/bin/wish`）かMacPortsのもの（`/opt/local/bin/wish`）のうち、最初にあるものを使います。

```forth
REQUIRE-GRAPHICS  ALSO GRAPHICS
S" expr {6 * 7}" TCL-EVAL TYPE                  \ 42
S" button .b -text Press -command {sigma_event pressed}; pack .b; wm deiconify ." TCL
: WAIT-PRESS   BEGIN TCL-EVENT 0= WHILE 10 MS REPEAT TYPE ;
WAIT-PRESS                                       \ ボタンを押すと pressed
```

`examples/calculator.fs` は、まとまったプログラムの例です。ボタンとキーはTkで、計算はForthで行う電卓です（`sigma.exe < examples/calculator.fs`）。 `examples/graphs-tk.fs` は、`examples/graphs.fs` と同じ8つのグラフを、Tkのcanvasに線、長方形、扇形、円、文字として描きます。位置の計算はForthで行い、1コマ分のTclのスクリプトをまとめて送ります。

| 語 | スタック | 説明 |
| --- | --- | --- |
| `TCL` | ( c-addr u -- ) | Tclのスクリプト（UTF-8）を大域で実行する。失敗すると `TCL ERROR !`（THROW -273）。 |
| `TCL-EVAL` | ( c-addr u -- c-addr2 u2 ) | Tclのスクリプトを実行して結果を返す。結果は次のスクリプトまで有効。 |
| `TCL-ERROR$` | ( -- c-addr u ) | 最後に失敗したスクリプトのメッセージ。 |
| `TCL-EVENT` | ( -- c-addr u true \| false ) | Tcl側が `sigma_event` で送った次の文字列（ボタンの `-command` からなど）を、待たずに返す。文字列は次の `TCL-EVENT` まで有効。 |
| `TCL-PROGRAM` | ( c-addr u -- ) | 次に起動するプログラム（`PATH` の名前かパス）。空なら `SIGMA_WISH`、`wish`、Git for Windows のもの、macOSではHomebrewかMacPortsのもの。 |
| `TCL-STOP` | ( -- ) | Tclのプログラムを止めます。上記の上限内で受信済みの閉じる通知を記録し、ほかの未読メッセージは捨てます。後片付けに失敗するとHOST FUNCTION ERRORで、次回に再試行します。 |
| `DISPLAY-TK` | ( -- ) | `SHOW` で、画像をTkのウィンドウ `.` に表示する（PNGで送り、`DISPLAY-COLORS` の色数に従う）。そこで押したキーとマウスは `INKEY` と `MOUSE` に届く。ウィンドウを閉じると、次の `SHOW` まで隠れる。`WINDOW-SIZE` があれば、画像は入る最大の整数倍で表示し（Tkは整数倍でしか拡大しないため）、入らなければ整数分の1に縮めます。ウィンドウの大きさを変えたときも同じです。 |
| `GFX-TCL`、`GFX-TCL-ERROR`、`GFX-TCL-EVENT`、`GFX-TCL-PROGRAM`、`GFX-TCL-STOP`、`GFX-SHOW-TK` | | 下の層の語。`GFX-TCL` ( c-addr u -- c-addr2 u2 flag ) は、スクリプトのエラーでは THROW せず、結果か、真のフラグとメッセージを返す。プログラムを起動できないときと、プログラムが終わったときは、この語も `HOST FUNCTION ERROR !` になる。 |

プログラムを起動できないときや、プログラムが終わったときは、`HOST FUNCTION ERROR !`（THROW -265）になり、次に使うときに起動し直します。スクリプトは終わるまで実行するので、待つスクリプト（`vwait` など）はSigmaも待たせます。その間にTkのウィンドウで Ctrl+C を押すと `USER INTERRUPT !` になり、プログラムを終えます（次のスクリプトで起動し直します）。`return`・`break`・`continue` で終わるスクリプトも結果を返し、エラーだけが `TCL ERROR !` です。結果とイベントはヒープに置き、`SAVE` と `SAVESYS` はその前にこれらを解放します。そのため、それより前に TCL の語が返した文字列は、その後は使えません。そのとき受け取りの途中だったメッセージは捨て、プログラムは動いたままです。Sigmaがまだ読んでいないものが4 MiBを超えてプログラムにたまっている間（Sigmaが読むのは TCL の語、`INKEY`、`KEY-HELD?`、`MOUSE` の中だけ）、プログラムは新しいイベント、押したキー、マウスの知らせを捨てます。結果とキーを離した知らせは必ず送ります。`SHOW` のたびに画像全体を送るので、大きな画像は更新が遅くなります。Tcl側の取り決めは `src/graphics/sigma_tk.tcl` にあります。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`DISPLAY-COLORS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d434f4c4f5253), [`DISPLAY-TK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d544b), [`GFX-SHOW-TK`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d53484f572d544b), [`GFX-TCL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54434c), [`GFX-TCL-ERROR`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54434c2d4552524f52), [`GFX-TCL-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54434c2d4556454e54), [`GFX-TCL-PROGRAM`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54434c2d50524f4752414d),
[`GFX-TCL-STOP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54434c2d53544f50), [`INKEY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494e4b4559), [`KEY-HELD?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b45592d48454c443f), [`MOUSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f555345), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [`TCL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c), [`TCL-ERROR$`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d4552524f5224), [`TCL-EVAL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d4556414c),
[`TCL-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d4556454e54), [`TCL-PROGRAM`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d50524f4752414d), [`TCL-STOP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54434c2d53544f50), [`WINDOW-SIZE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a57494e444f572d53495a45), [REQUIRE-GRAPHICS](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

### キー、マウス、アニメーション

`INKEY` は、端末とウィンドウからキーを待たずに読みます。`MOUSE` は、マウスの下にある画像の画素を返します。`KEY`、`KEY?`、`ACCEPT` は変わらず、行を読みます（LinuxとmacOSの端末の `ACCEPT` は、Sigmaが行を編集します）。

```forth
REQUIRE-GRAPHICS  ALSO GRAPHICS
80 40 GFX-INIT  DISPLAY-TERMINAL  MOUSE-ON
VARIABLE X  40 X !
: STEP ( -- flag )   \ q で偽
   INKEY  DUP K-LEFT = IF -1 X +! THEN  DUP K-RIGHT = IF 1 X +! THEN
   [CHAR] q <>
   MOUSE 1 AND IF PSET ELSE 2DROP THEN ;
: RUN   BEGIN  0 0 255 COLOR  X @ 20 3 FILL-CIRCLE  255 255 255 COLOR  33 FRAME  STEP 0= UNTIL  MOUSE-OFF ;
RUN
```

`examples/paddle.fs` は、これらの語で作ったゲームです。3方の壁で跳ね返るボールを、上下キーで動かすパッドで打ち返します（`sigma.exe examples/paddle.fs`）。`examples/runner.fs`（Classic Runner）はもっと大きな例で、はしごを登り、ロープにぶら下がり、穴を掘り、追ってくる敵をかわしながら金塊を集めるタイルのゲームです。下の行に、1コマの処理にかかった時間と、1秒に表示したコマ数を出します。`examples/hopper.fs`（Sky Hopper）は横スクロールのアクションゲームです。2つのコースを走って跳び、敵を踏み、殻を蹴り、ブロックを下から叩いてコインや体が大きくなるベリーを出し、最後の気球に乗ります。キーと、mapped のゲームパッドで操作できます。`examples/shmup.fs`（Sigma Storm）は縦スクロールのシューティングゲームです。3つのステージに、敵の編隊、途中の空母、部位を壊せるボスがあり、5段階の武器、ボム、得点を増やすチェインがあります。キーと、mapped のゲームパッドで操作でき、専用の曲と効果音があり、F1 で1コマにかかる時間を表示します。 `examples/shmup-c64.fs` と `examples/shmup-amiga.fs` は、`examples/shmup.fs` と同じ縦スクロールのシューティングゲームを、コモドール64と Amiga の画面、色、音の雰囲気にしたものです。この3本はゲーム用の語で描きます。絵はシート上のスプライトで、自機の弾は画素が重なったところで敵に当たります（`PIXEL-HIT?`）。背景は色番号の絵で、海の面では水の色が回ります（Amiga 版の copper は、行の帯ごとのパレットで `GFX-INDEXED` で描きます）。雲は半透明で、爆発、レーザー、弾は光を加算して光り、ボムとボスの爆発では行が横に揺れます（`RASTER-SCROLL`）。`examples/klondike.fs` は、`MOUSE` で遊ぶカードゲームのクロンダイクです。カードや並びをドラッグして動かし、カードをクリックすると置ける場所へ送ります。1枚めくりと3枚めくり、Undo、ヒントがあります。カードはすべて起動時に描き、`GFX-HLINE` の線の集まりとして表示します。`examples/waterworks.fs`（Waterworks）は、青写真の上に水が来る前に管を置いて道を延ばすゲームです。岩、タンク、ポンプ、トンネル、排水口のある8つのステージがあり、マウスまたはキーで操作します。`examples/sweeper.fs`（Sonar Sweep）は、数字を手がかりに海底の機雷を探すゲームです。広さの違う3つの海域があり、最初に開くマスとその周りには機雷がありません。マウスまたはキーで操作します。`examples/pinball.fs`（Ninth Inning）は、古い木製の台の写真をもとに盤面を配置した、野球場のピンボールです。ボーナス倍率を上げる4つのレーン、4つのドロップターゲット、3つのターゲット、ダグアウトとキックアウトの穴があり、塁に出た走者がホームに還ると得点になります。玉の物理は固定小数点で1コマに8回計算します。

| 語 | スタック | 説明 |
| --- | --- | --- |
| `INKEY` | ( -- key \| -1 ) | 押されたキーを待たずに1つ返す。なければ -1。文字はそのバイト（UTF-8の文字は1バイトずつ順に）、Enter は13、Backspace は8、Tab は9、Esc は27。Ctrl+C は `USER INTERRUPT !`（-28）を THROW する。 |
| `K-UP`, `K-DOWN`, `K-LEFT`, `K-RIGHT`, `K-HOME`, `K-END`, `K-PRIOR`, `K-NEXT`, `K-INSERT`, `K-DELETE`, `K-F1` .. `K-F12` | ( -- key ) | 文字でないキーに `INKEY` が返す番号（256〜277）。 |
| `MOUSE` | ( -- x y buttons ) | 最後に動いたときにマウスの下にあった画像の画素と、押されているボタン（1 左、2 右、4 中）。位置が分からない間は -1 -1。その間に押されたキーは `INKEY` のために残る。 |
| `MOUSE-EVENT` | ( -- x y button kind true \| false ) | まだ読んでいないマウスのイベントのうち最も古いもの。待たずに読み、なければ偽。kind は 1 押下、2 解放（button は 1 左、2 右、4 中）、3 ホイールの1刻み（button は 1 上（向こう側）、-1 下）で、x y はそのときの画像の画素。`MOUSE` と違い、2回の読み取りの間の押下と解放の両方を残す。64個まで残し、それを超えると古いものから捨てる。その間に読んだキーは `INKEY` のために残る。端末は `MOUSE-ON` の後にホイールを報告する（横の回転は報告しない）。Tk のウィンドウは `<MouseWheel>` と、X11 ではボタン4と5から報告する。 |
| `MOUSE-CAPTURE` | ( flag -- ) | 真なら、Sigma自身のウィンドウがマウスを取り込む。カーソルを隠してウィンドウの中に留め、`MOUSE` と `MOUSE-EVENT` の位置は取り込んだ時の画素のまま変わらない（ボタンは今までどおり）。偽ならやめ、カーソルを元の位置へ戻す。取り込めるのは、ウィンドウがフォーカスを持つ間（`WINDOW-FOCUSED?`）だけ。LinuxのXWaylandでは、マウスがウィンドウの中にあることも要るので、クリックされた時に始めるとよい。端末とTkのウィンドウでは何もしないので、実行した後に `MOUSE-CAPTURE?` で確かめる。Linuxのデスクトップがカーソルを戻すことを許さない場合は、少し動いた所で自動で解除するので、使っている間も確かめる。画面の倍率が1.0以外のXWaylandでは、やめた後のカーソルが元の位置からずれることがある。フォーカスを失った時、最小化した時、閉じた時、プログラムがエラーで終わった時は自動で解除し、取り込み直さない。解除のキーは決まっていないので、プログラムで用意する（Alt+Tab、macOSではCommand+Tabで、いつでも抜けられる）。 |
| `MOUSE-CAPTURE?` | ( -- flag ) | 今マウスを取り込んでいるか。 |
| `MOUSE-DELTA` | ( -- dx dy ) | 取り込んだマウスが、前に読んだ時から動いた量（画像の画素）。ウィンドウの端で止まらず、1画素に満たない分は次へ繰り越す。OSのポインターの速さの設定がかかる。WindowsとLinuxではカーソルの動きから求めるので、1回の入力でウィンドウの半分より大きく動いた分は切られることがある。小さいウィンドウで使う時は注意する。画面の倍率が1.0以外のXWaylandでは、XWaylandが倍率を掛けずに動きを渡すため、カーソルの動きより小さい値になることがある（倍率2で半分）。取り込んでいなければ 0 0。 |
| `MOUSE-EVENT-DELTA` | ( -- dx dy ) | `MOUSE-EVENT` が最後に返したイベントの前に動いた量。同じ動きは一度しか返さないので、イベントごとにこれを読み、最後に `MOUSE-DELTA` で残りを読めば、動きとクリックの順番が分かる。読まなければ `MOUSE-DELTA` に含まれる。 |
| `MOUSE-ON`, `MOUSE-OFF` | ( -- ) | 端末にマウスの報告を頼む、または止める。ウィンドウはいつも報告する。 |
| `FRAME` | ( ms -- ) | 前の `FRAME` から ms ミリ秒たつまで待ってから `SHOW` する。描いて `FRAME` を呼ぶループは一定の間隔で動く。描くのに時間がかかったときは待たない。 |
| `KEY-HELD?` | ( key -- flag ) | そのキー（1バイトの文字か、`K-UP` などの番号）を今押しているか。キーボードがキーを繰り返すのを待たずに（最初に約0.5秒待つ）、押している間動かすゲームに使う。Windowsのコンソール、ウィンドウ、Tkのウィンドウはキーを離したときと、フォーカスを失ったときを知らせる。LinuxとmacOSの端末は知らせないので、最後に押してから0.6秒は押しているとみなす（押し続けると繰り返されるので、押している間は続く。繰り返しが始まった後は、最後の繰り返しから0.12秒で、離すとすぐ止まる）。端末は最後に押したキーしか繰り返さないので、方向キーは、別の方向キーを押すと押していないことになる。その間に読んだキーは `INKEY` のために残る。 |
| `GFX-INKEY`, `GFX-MOUSE`, `GFX-KEY-HELD` | `INKEY`, `MOUSE`, `KEY-HELD?` と同じ | 下の層の語。 |
| `GFX-MOUSE-MODE` | ( flag -- ) | 真で `MOUSE-ON`、偽で `MOUSE-OFF` と同じ。 |

最初の `INKEY` か `MOUSE` で、端末はキーを1つずつ、エコーなしで渡すようになります。Sigmaは、次に行や `KEY` を読むとき、`SYSTEM` を実行するとき、終わるときに、プログラム向けに打たれた入力を捨てて、端末を行入力に戻します。キーを1つずつ渡している間は、Ctrl+C でSigmaは終わりません。Ctrl+C は `INKEY` に届き、`INKEY` が THROW するので、キーを読むループはこれで止められます（`INKEY` も `MOUSE` も呼ばなくなったループは止められません）。標準入力が端末でないときは、`INKEY` はウィンドウのキーだけを受け取ります。

LinuxとmacOSでは、文字でないキーは端末からエスケープシーケンスで届き、`INKEY` が解読します。バイトが分かれて届く並び（遅い回線など）は、残りを50 msまで待ち、その間に何も続かない Esc は Esc キーとします。マウスは、xterm のSGR形式の報告で届きます。多くの端末（xterm、GNOME Terminal、iTerm2、Windows Terminal など）が送ります。`MOUSE-ON` で頼み、`MOUSE-OFF`、行入力に戻るとき、終わるときに止めます。Windowsでは、コンソールがキーとマウスをそのまま渡します。キーを1つずつ渡している間は、コンソールのマウスでの範囲選択は止まります。ウィンドウで押したキーも `INKEY` に届き、ウィンドウのマウスは、引き伸ばした画像のうちマウスの下にある画素を返します。

システムやほかのプログラムがショートカットとして使っているファンクションキーは、ウィンドウの `INKEY` に届きません。macOSでは、F11 が「デスクトップを表示」のショートカットになっている間は届きません。システム設定のキーボードショートカットでその割り当てを外すか、プログラムで別のキーを使います。

端末でマウスの下の画素を求めるため、Sigmaは `SHOW` で画像を描いた後に、端末にカーソルの位置を問い合わせます（`MOUSE-ON` の後だけ）。そのため、位置は `MOUSE-ON` の後の最初の `SHOW` から分かります。半角ブロックでは1文字が2画素で、Sixelでは文字の大きさを端末から得るか、10×20画素と仮定します。

端末への `SHOW` は、間に何も書いていなければ、前に描いた画像の上に描きます。そのため、アニメーションは流れずに同じ場所で動きます。間に何か書いたとき（プロンプトなど）は、下に新しく描きます。Sixelでは、画像が占める行数を文字の高さから数えるので、端末によっては合わないことがあります。 `STDOUT WRITE-FILE`・`WRITE-LINE`の直接出力も次の画像を新しい位置に描く契機になります。通常のファイル出力や文字列だけへのキャプチャは再描画位置に影響しません。`SYSTEM`・`SH`・外部エディタのコールバックは出力量をVMで数えられないため、無出力や失敗時も安全側で次の画像を新しい位置から描きます。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`PIXEL-HIT?`](../word-reference/WORD_REFERENCE.md#w-47414d453a504958454c2d4849543f), [`RASTER-SCROLL`](../word-reference/WORD_REFERENCE.md#w-47414d453a5241535445522d5343524f4c4c), [COLOR](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f52), [DISPLAY-TERMINAL](../word-reference/WORD_REFERENCE.md#w-47524150484943533a444953504c41592d5445524d494e414c), [FILL-CIRCLE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a46494c4c2d434952434c45), [`FRAME`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [`GFX-HLINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d484c494e45),
[`GFX-INDEXED`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4445584544), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954), [`GFX-INKEY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4b4559), [`GFX-KEY-HELD`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d4b45592d48454c44), [`GFX-MOUSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d4d4f555345), [`GFX-MOUSE-MODE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d4d4f5553452d4d4f4445), [`INKEY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494e4b4559), [K-DELETE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d44454c455445),
[K-DOWN](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d444f574e), [K-END](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d454e44), [K-F1](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d4631), [K-F12](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d463132), [K-HOME](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d484f4d45), [K-INSERT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d494e53455254), [K-LEFT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d4c454654), [K-NEXT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d4e455854),
[K-PRIOR](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d5052494f52), [K-RIGHT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d5249474854), [`K-UP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b2d5550), [`KEY-HELD?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b45592d48454c443f), [`MOUSE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f555345), [`MOUSE-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d4556454e54), [`MOUSE-OFF`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d4f4646), [`MOUSE-ON`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d4f4e),
[PSET](../word-reference/WORD_REFERENCE.md#w-47524150484943533a50534554), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [REQUIRE-GRAPHICS](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

### GUI

`REQUIRE-GUI` は GUI の語を `GUI` 語彙に読み込みます（グラフィックスの語が読み込まれていなければ、先に読み込みます）。`ALSO GUI` で使えるようになります。語はすべて Forth で書かれているので、GUI の語を読み込んだ辞書は、グラフィックスの語を読み込んだ辞書と同じ形式で保存されます。ボタン、チェックボックス、入力欄、リスト、メニューバーとプルダウンメニュー、ファンクションキー欄、パネル、ダイアログを、描画先の画像（`DRAW-TO`）に描きます。見た目は平らなもので、色と線の太さは設定で変えられます。名前はすべて `GUI-` で始まるので、プログラムの語を隠しません。

部品は毎フレーム描き直します。`GUI-BEGIN` と `GUI-END` の間で各部品の語を呼ぶと、その部品を描き、そのフレームで利用者が部品に何をしたかを返します。部品が表す値（チェックボックスのフラグ、入力欄の文字、リストの選択）は、プログラムの変数に持ちます。`GUI-BEGIN` は、マウス（`MOUSE-EVENT` を使うので、フレームの間のクリックも取りこぼしません）、キー、最初のゲームパッドを1回だけ読みます。どの部品も取らなかったキーは、次の `GUI-BEGIN` まで `GUI-KEY` で読めます。キーはフォーカスのある部品に行きます。クリックするとその部品に、Tab で次の部品にフォーカスが移ります。フォーカスのある部品がなければ、フォーカスを取れる最初の部品がフォーカスを持ちます。最初のゲームパッドは `GAMEPAD-MAPPED?` が真のときだけキーとして働きます。十字キーが矢印、A が Enter、B が Esc です。raw のパッドはGUIでは無視します。静的Linux musl版はevdevのraw入力を使います（[制限と検証状況](../validation/LINUX_NATIVE_VALIDATION.md)）。

確認したUSB 0583:a021の機器では、起動時と再接続後、機器から入力が報告されるまでrawの軸が-32768になります。この初期値を中立位置として扱わないでください。操作後に手を離した軸は128でした。evdevバックエンドは機器のデッドゾーンを適用しないため、raw軸を使うプログラム側で処理します。このバックエンドではmapped配置とGAMEPAD-MAPは利用できません。

部品には、フレームの中でプログラムが作った順に番号が付きます。GUI がフレームをまたいで持つ値は4つの変数にあり、プログラムは `BASE` と同じように読み書きできます。`GUI-FOCUSED` はキーが行く部品で、フォーカスを取れる部品の中で1から数えます（範囲の外なら、次のフレームで最初の部品が取ります）。`GUI-ACTIVE` は左ボタンが押された部品で、すべての部品の中で1から数え、なければ0です。`GUI-MENU-OPEN` はメニューバーの開いているメニューで、0から数え、なければ -1 です。`GUI-MENU-ITEM` は開いているメニューの強調している項目です。あるフレームでだけ作る部品があると、その後の部品の番号がずれます。そのようなプログラムは、`GUI-FOCUSED` を設定し直すか、その部品を最後に作ります。

| 語 | スタック | 動作 |
|---|---|---|
| `GUI-BEGIN`、`GUI-END` | ( -- ) | フレームの GUI を始める、終える。`GUI-END` は開いているプルダウンメニューをほかの部品の上に描きます。 |
| `GUI-BUTTON` | ( c-addr u x y -- flag ) | ボタン。クリックされたとき、またはフォーカスがあって Enter か Space が押されたときに真。大きさは `GUI-BUTTON-SIZE` ( c-addr u -- w h ) で分かります。 |
| `GUI-CHECK` | ( addr c-addr u x y -- flag ) | ラベル付きのチェックボックス。ボックスかラベルのクリック、または Space か Enter で addr のフラグが変わり、変わったときに真。 |
| `GUI-FIELD` | ( buf room len-addr x y w -- flag ) | 幅 w 画素の1行の入力欄。buf の文字列（room バイトまで、長さは len-addr）を編集します。`INKEY` が返す文字のバイト（UTF-8 も）、Backspace、Delete、左右の矢印、Home、End が使えます。TkのウィンドウとSigma自身のウィンドウ（Windows、macOS、X11またはXWaylandのLinux）では、フォーカスがある間、IMEで日本語を変換して入力できます。変換中の文字はカーソルの位置に下線つきで表示され、候補ウィンドウはカーソルに付いて動き、確定した文字だけが入ります。Enter が押されたときに真。 |
| `GUI-LIST` | ( c-addr u var x y w -- flag ) | 項目 "a\|b\|c" を縦に並べた、幅 w 画素のリスト（0 なら最も広い項目に合わせます）。var のセルが選んでいる項目で、マウスを項目の上に置くか、フォーカスがあるときの上下の矢印で選びます。項目をクリックしたとき、または Enter か Space で真。 |
| `GUI-LIST-XT` | ( xt n var x y w -- flag ) | 同じリストを、xt ( i -- c-addr u ) が返す n 個の項目で作ります。項目はプログラムのどのデータ（文字列の配列、ディレクトリの一覧など）にあってもよく、\| を含めることもできます。項目がなければ何も描きません。 |
| `GUI-MENUBAR` | ( c-addr u -- n ) | 項目 "a\|b\|c" の見出しを並べた、上端のバー。見出しをクリックするとそのメニューが開きます（もう一度で閉じる）。開いている間は、ほかの見出しの上にマウスを置くか、左右の矢印でそのメニューに移り、Esc で閉じます。開いているメニューの番号を返し、なければ -1。`GUI-BEGIN` のすぐ後に呼びます。 |
| `GUI-MENU` | ( c-addr u -- item \| -1 ) | `GUI-MENUBAR` のすぐ後で、開いているメニューの項目を描きます。"-" は区切り線、`~` で始まる項目は灰色で選べません。このフレームでクリックか Enter で選ばれた項目を返し、なければ -1。上下の矢印で選べる項目の間を移ります。メニューの外をクリックすると閉じます。メニューが開いている間は、キーとメニュー上のマウスはメニューが取ります。 |
| `GUI-FKEYS` | ( c-addr u -- n \| -1 ) | F1、F2… のラベル "a\|b\|c" を並べた、下端のバー。押されたキーかクリックされたラベルの番号（F1 は0）を返し、なければ -1。 |
| `GUI-PANEL` | ( x y w h -- ) | パネル。部品のまとまりの背景と枠を描きます。 |
| `GUI-TILES` | ( img size -- ) | パネルを、画像の9枚のタイルで描くようにします。タイルは各辺 size 画素で、画像の左上から3×3（角、辺、中央）。`0 0 GUI-TILES` で枠に戻ります。 |
| `GUI-LABEL` | ( c-addr u x y -- ) | `GUI-TEXT` の色の文字。 |
| `GUI-ENABLE` | ( flag -- ) | 偽にした後の部品は灰色で描き、入力を受けません。真にするか、次の `GUI-BEGIN` まで続きます。 |
| `GUI-KEY` | ( -- key \| -1 ) | このフレームでどの部品も取らなかった次のキー。 |
| `GUI-DIALOG` | ( c-addr u c-addr2 u2 -- n \| -1 ) | メッセージとボタン "a\|b" のダイアログを中央に描きます。このフレームで選ばれたボタンの番号（最初は0）を返し、なければ -1。Esc は最後のボタンです。 |
| `GUI-YES-NO` | ( c-addr u -- n ) | はい（Yes）といいえ（No）のダイアログ。はいなら1、いいえ（Esc も）なら0、答えがない間は -1。 |
| `GUI-ASK` | ( c-addr u -- flag ) | はい/いいえで尋ね、答えを待ちます。はいなら真。 |
| `GUI-MESSAGE` | ( c-addr u -- ) | メッセージを OK と一緒に出し、閉じられる（OK、Enter、Esc）まで待ちます。 |
| `GUI-CHOOSE` | ( c-addr u -- n ) | リスト "a\|b\|c" を中央に出し、選ばれるまで待ちます。最初の項目は0、Esc なら -1。 |
| `GUI-CHOOSE-XT` | ( xt n -- n ) | 同じことを、xt ( i -- c-addr u ) が返す n 個の項目で行います。項目がなければ、すぐに -1 を返します。 |

`GUI-ASK`、`GUI-MESSAGE`、`GUI-CHOOSE` は画面に描き、答えが出るまで毎フレーム画面を表示します（`SHOW`、`16 FRAME`）。始めたときの画面の上に描き、終わると画面を元に戻します。その間、プログラムは進みません。Ctrl+C で止まります（`USER INTERRUPT`）。

```forth
REQUIRE-GUI  ALSO GRAPHICS ALSO GUI
320 200 GFX-INIT
VARIABLE SOUND-ON   CREATE NAME 16 ALLOT  VARIABLE NAME-LEN
: SETTINGS ( -- )
   BEGIN
      GUI-BACKGROUND GUI-COLOR@ GFX-CLS
      GUI-BEGIN
      SOUND-ON S" Sound" 10 10 GUI-CHECK DROP
      NAME 16 NAME-LEN 10 30 120 GUI-FIELD DROP
      S" OK" 10 60 GUI-BUTTON
      GUI-END  SHOW  16 FRAME
   UNTIL ;
```

色は役割ごとに `GUI-COLOR!` ( rgb role -- ) で設定し、`GUI-COLOR@` ( role -- rgb ) で読みます。`GUI-DEFAULT` で、すべての色と線の太さが初めの値に戻ります。

| 役割 | 使うところ | 初めの値 |
|---|---|---|
| `GUI-BACKGROUND` | パネル、ダイアログ、メニュー、バー | F0F0F0 |
| `GUI-FACE` | ボタン | E1E1E1 |
| `GUI-HOVER` | マウスの下のボタン | EBEBEB |
| `GUI-PRESSED` | 押されているボタン | C8C8C8 |
| `GUI-TEXT` | 文字 | 000000 |
| `GUI-DISABLED` | 使えない部品の文字 | 8C8C8C |
| `GUI-BORDER` | 枠と線 | 8A8A8A |
| `GUI-FIELD-FACE` | 入力欄とチェックボックス | FFFFFF |
| `GUI-FOCUS` | フォーカスのある部品の枠 | 3A73D9 |
| `GUI-SELECTION` | リストやメニューで選んでいる項目 | 3A73D9 |
| `GUI-SELECTED-TEXT` | 選んでいる項目の文字 | FFFFFF |

`GUI-BORDER-WIDTH` ( n -- ) と `GUI-FOCUS-WIDTH` ( n -- ) で、枠とフォーカスの枠の太さを0〜8画素で設定します（初めは1）。ほかの値は `NUMBER ERROR !` です。文字は `TEXT` の字体と倍率を使い、部品の大きさは `TEXT-HEIGHT` に合わせます。入力欄は、カーソルが見える位置から文字を表示します。ほかのグラフィックスの語と同じく、GUI は辞書の外に何も持たず、設定とプログラムの変数の値は辞書と一緒に保存されます。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`GUI`](../word-reference/WORD_REFERENCE.md#w-464f5254483a475549), [`DRAW-TO`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a445241572d544f), [FRAME](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [GAMEPAD-MAP](../word-reference/WORD_REFERENCE.md#w-47524150484943533a47414d455041442d4d4150), [`GAMEPAD-MAPPED?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a47414d455041442d4d41505045443f), [GFX-CLS](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434c53), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954),
[`INKEY`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494e4b4559), [`MOUSE-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4f5553452d4556454e54), [`SHOW`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [`TEXT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a54455854), [`TEXT-HEIGHT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a544558542d484549474854), [`GUI-ACTIVE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d414354495645), [`GUI-ASK`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d41534b), [`GUI-BACKGROUND`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4241434b47524f554e44),
[`GUI-BEGIN`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d424547494e), [`GUI-BORDER`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d424f52444552), [`GUI-BORDER-WIDTH`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d424f524445522d5749445448), [`GUI-BUTTON`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d425554544f4e), [`GUI-BUTTON-SIZE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d425554544f4e2d53495a45), [`GUI-CHECK`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d434845434b), [`GUI-CHOOSE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d43484f4f5345), [`GUI-CHOOSE-XT`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d43484f4f53452d5854),
[`GUI-COLOR!`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d434f4c4f5221), [`GUI-COLOR@`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d434f4c4f5240), [`GUI-DEFAULT`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d44454641554c54), [`GUI-DIALOG`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4449414c4f47), [`GUI-DISABLED`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d44495341424c4544), [`GUI-ENABLE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d454e41424c45), [`GUI-END`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d454e44), [`GUI-FACE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d46414345),
[`GUI-FIELD`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4649454c44), [`GUI-FIELD-FACE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4649454c442d46414345), [`GUI-FKEYS`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d464b455953), [`GUI-FOCUS`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d464f435553), [`GUI-FOCUS-WIDTH`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d464f4355532d5749445448), [`GUI-FOCUSED`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d464f4355534544), [`GUI-HOVER`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d484f564552), [`GUI-KEY`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4b4559),
[`GUI-LABEL`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4c4142454c), [`GUI-LIST`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4c495354), [`GUI-LIST-XT`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4c4953542d5854), [`GUI-MENU`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d454e55), [`GUI-MENU-ITEM`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d454e552d4954454d), [`GUI-MENU-OPEN`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d454e552d4f50454e), [`GUI-MENUBAR`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d454e55424152), [`GUI-MESSAGE`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d4d455353414745),
[`GUI-PANEL`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d50414e454c), [`GUI-PRESSED`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d50524553534544), [`GUI-SELECTED-TEXT`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d53454c45435445442d54455854), [`GUI-SELECTION`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d53454c454354494f4e), [`GUI-TEXT`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d54455854), [`GUI-TILES`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d54494c4553), [`GUI-YES-NO`](../word-reference/WORD_REFERENCE.md#w-4755493a4755492d5945532d4e4f), [`REQUIRE-GUI`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d475549)

### スプライトとタイルマップ

`REQUIRE-GAME` はゲーム用の語を `GAME` 語彙に読み込みます（グラフィックスの語が読み込まれていなければ、先に読み込みます）。`ALSO GAME` で使えるようになります。語は、プログラムが作って持つデータを扱う小さな Forth の語です。スプライトと地図は辞書の中の構造体で、`SPRITE:` か `TILEMAP:` で作ります（配列なら `/SPRITE` バイトの領域に `INIT-SPRITE`）。そのフィールドは、プログラムが `@` と `!` で読み書きします。何をいつ動かし、描き、調べるかはプログラムのループが決め、ライブラリがプログラムを呼び返すことはありません。

| 語 | スタック | 動作 |
|---|---|---|
| `SPRITE:` | ( img sx sy w h "name" -- ) | 画像 img の sx sy にある w×h の長方形を表示するスプライトを定義します。位置は0 0、表示する、1コマ、反転なし、透明色なしで始まります。name はそのアドレスを返します。 |
| `INIT-SPRITE` | ( img sx sy w h spr -- ) | 同じことを spr の `/SPRITE` バイトに行います。配列で使います: `CREATE ENEMIES 8 /SPRITE * ALLOT`。 |
| `PUT-SPRITE` | ( x y spr -- ) | スプライトを x y に置きます。 |
| `SPRITE-ANIM` | ( n delay spr -- ) | 最初のコマの右に並んだ n コマのアニメーション。各コマを `ANIMATE` の delay 回分表示します。 |
| `ANIMATE` | ( spr -- ) | アニメーションを1段進めます。 |
| `DRAW-SPRITE` | ( spr -- ) | 表示するスプライトを、コマ、反転、透明色に従って描画先に描きます。 |
| `HIT?` | ( spr1 spr2 -- flag ) | 表示する2つのスプライトの長方形が重なっているか。 |
| `PIXEL-HIT?` | ( spr1 spr2 -- flag ) | 表示する2つのスプライトが、同じ場所に画素を表示しているか（透明色は除きます）。 |
| `SPRITE-PIXEL?` | ( x y spr -- flag ) | スプライトが x y に画素を表示しているか。 |
| `TILEMAP:` | ( img tw th cols rows "name" -- ) | cols×rows タイルの地図を定義します（すべてタイル0）。タイル n は、画像 img の左上から行に沿って n 枚目の tw×th の長方形です。name はそのアドレスを返します。 |
| `TILE@`、`TILE!` | ( col row map -- n )、( n col row map -- ) | タイル（0〜255）を読む、設定する。地図の外は `NUMBER ERROR !`。 |
| `>TILE` | ( x y map -- col row ) | 地図の画素 x y の下にあるタイル。 |
| `DRAW-TILEMAP` | ( sx sy x y w h map -- ) | 描画先の x y にある w×h の長方形に、地図をその画素 sx sy から見た絵を描きます。描くのはその長方形だけで、その中のタイルだけを計算します。地図の外と、地図の透明色の画素は、元のままにします。 |

スプライトのフィールド（それぞれアドレスを返します）は、`SPRITE-X`、`SPRITE-Y`、`SPRITE-IMAGE`、`SPRITE-SX`、`SPRITE-SY`、`SPRITE-W`、`SPRITE-H`、`SPRITE-FRAMES`、`SPRITE-FRAME`、`SPRITE-DELAY`、`SPRITE-TICK`、`SPRITE-FLIP`（`IMAGE-FLIP` と同じ）、`SPRITE-KEY`（透明色、なしは -1）、`SPRITE-SHOWN` です。地図のフィールドは `TILEMAP-IMAGE`、`TILEMAP-TW`、`TILEMAP-TH`、`TILEMAP-COLS`、`TILEMAP-ROWS`、`TILEMAP-KEY` で、タイルのバイトは行ごとに `TILEMAP-DATA` ( map -- addr ) にあります。Amiga のような2枚の背景は、2つの地図で作ります。奥の地図を描き、次に手前の地図を透明色付きで描きます。スクロールは sx と sy を変えるだけです。

```forth
REQUIRE-GAME  ALSO GRAPHICS ALSO GAME
256 192 GFX-INIT
S" tiles.png" LOAD-IMAGE CONSTANT SHEET
SHEET 16 16 32 12 TILEMAP: LEVEL
SHEET 0 32 16 16 SPRITE: HERO   4 6 HERO SPRITE-ANIM
VARIABLE SCROLL
: STEP ( -- )
   1 SCROLL +!  HERO ANIMATE
   SCROLL @ 0  0 0 256 192 LEVEL DRAW-TILEMAP
   HERO DRAW-SPRITE  SHOW 16 FRAME ;
```

下にある語は、任意の画像の画素の色を返す `GFX-PIXEL` ( img x y -- rgb | -1 ) と、任意のアドレスにあるタイルのバイトの地図を描く `GFX-TILEMAP` ( addr cols rows img tw th sx sy x y w h key -- ) です。構造体は辞書にあるので、`SAVE` と `SAVESYS` で保存されます。ただし、画像のハンドルは復元の後は無効なので、プログラムは起動後に画像を作り、`SPRITE-IMAGE` と `TILEMAP-IMAGE` を設定し直します。

語の一覧：[`GAME`](../word-reference/WORD_REFERENCE.md#w-464f5254483a47414d45), [GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`/SPRITE`](../word-reference/WORD_REFERENCE.md#w-47414d453a2f535052495445), [`>TILE`](../word-reference/WORD_REFERENCE.md#w-47414d453a3e54494c45), [`ANIMATE`](../word-reference/WORD_REFERENCE.md#w-47414d453a414e494d415445), [`DRAW-SPRITE`](../word-reference/WORD_REFERENCE.md#w-47414d453a445241572d535052495445), [`DRAW-TILEMAP`](../word-reference/WORD_REFERENCE.md#w-47414d453a445241572d54494c454d4150), [`HIT?`](../word-reference/WORD_REFERENCE.md#w-47414d453a4849543f),
[`INIT-SPRITE`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e49542d535052495445), [`PIXEL-HIT?`](../word-reference/WORD_REFERENCE.md#w-47414d453a504958454c2d4849543f), [`PUT-SPRITE`](../word-reference/WORD_REFERENCE.md#w-47414d453a5055542d535052495445), [`SPRITE-ANIM`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d414e494d), [`SPRITE-DELAY`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d44454c4159), [`SPRITE-FLIP`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d464c4950), [`SPRITE-FRAME`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d4652414d45), [`SPRITE-FRAMES`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d4652414d4553),
[`SPRITE-H`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d48), [`SPRITE-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d494d414745), [`SPRITE-KEY`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d4b4559), [`SPRITE-PIXEL?`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d504958454c3f), [`SPRITE-SHOWN`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d53484f574e), [`SPRITE-SX`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d5358), [`SPRITE-SY`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d5359), [`SPRITE-TICK`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d5449434b),
[`SPRITE-W`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d57), [`SPRITE-X`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d58), [`SPRITE-Y`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954452d59), [`SPRITE:`](../word-reference/WORD_REFERENCE.md#w-47414d453a5350524954453a), [`TILE!`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c4521), [`TILE@`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c4540), [`TILEMAP-COLS`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d434f4c53), [`TILEMAP-DATA`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d44415441),
[`TILEMAP-IMAGE`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d494d414745), [`TILEMAP-KEY`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d4b4559), [`TILEMAP-ROWS`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d524f5753), [`TILEMAP-TH`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d5448), [`TILEMAP-TW`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41502d5457), [`TILEMAP:`](../word-reference/WORD_REFERENCE.md#w-47414d453a54494c454d41503a), [FRAME](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954),
[`GFX-PIXEL`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d504958454c), [`GFX-TILEMAP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d54494c454d4150), [`IMAGE-FLIP`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d464c4950), [LOAD-IMAGE](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c4f41442d494d414745), [SHOW](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [`REQUIRE-GAME`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d47414d45)

### パレットと行ごとの効果

これもゲーム用の語です。パレットは256セルで、色番号0〜255の色を持ちます。色番号の絵は、画素ごとに1バイトを持ちます。パレットの色を変えると、次にその絵を描いたとき、その番号の画素がすべて変わります。色を順に回して水の流れや光の動きを表すのは、この方法です。行ごとの効果は、描いた後の描画先を、行ごとに表の自分のセルの値で変えます。走査線ごとにレジスタを書き換えたビデオチップと同じ効果です。色の数、1行に表示するスプライトの数、表の中身は、プログラムが決める数です。

| 語 | スタック | 動作 |
|---|---|---|
| `PALETTE:` | ( "name" -- ) | パレットを定義します（すべて黒）。name はそのアドレスを返します。 |
| `PALETTE!`、`PALETTE@` | ( rgb n pal -- )、( n pal -- rgb ) | 番号 n の色を設定する、読む。0〜255 の外は `NUMBER ERROR !`。 |
| `ROTATE-PALETTE` | ( first count pal -- ) | 番号 first から first + count - 1 の色を1つずつ上へ回します。各番号は1つ下の番号の色になり、first は最後の番号の色になります。 |
| `INDEXED:` | ( w h "name" -- ) | w×h の色番号の絵を定義します（すべて0）。フィールドは `INDEXED-W` と `INDEXED-H` で、バイトは行ごとに `INDEXED-DATA` ( pic -- addr ) にあります。 |
| `INDEX@`、`INDEX!` | ( x y pic -- n )、( n x y pic -- ) | 画素の色番号を読む、設定する。絵の外は `NUMBER ERROR !`。 |
| `DRAW-INDEXED` | ( x y pic pal key -- ) | 絵を描画先の x y に、パレットの色で描きます。番号 key の画素は描きません（なしは -1）。 |
| `RASTER-SCROLL` | ( table x y w h -- ) | x y にある w×h の長方形の各行を、h セルの表の自分のセルの数だけ右へずらします（負の数なら左）。片側から出た画素は反対側から入ります。 |
| `RASTER-COLOR` | ( table rgb x y w h -- ) | 長方形の各行で、色 rgb の画素を、表の自分のセルの色にします。 |
| `DRAW-SPRITES` | ( array n limit -- ) | `/SPRITE` 構造体の配列の n 個のスプライトを順に描きます。ただし各行には、その行に表示する最初の limit 個だけを描き、後のスプライトはその行が欠けます。limit が0なら、すべて描きます。 |

```forth
REQUIRE-GAME  ALSO GRAPHICS ALSO GAME
256 192 GFX-INIT
PALETTE: PAL   16 16 INDEXED: WAVE
$0000AA 1 PAL PALETTE!  $3355FF 2 PAL PALETTE!  $AACCFF 3 PAL PALETTE!
: MAKE-WAVE ( -- )   16 0 DO 16 0 DO  I J + 3 MOD 1+  I J WAVE INDEX!  LOOP LOOP ;  MAKE-WAVE
CREATE WOBBLE 192 CELLS ALLOT
: STEP ( n -- )
   192 0 DO  DUP I + 8 / 1 AND 2*  WOBBLE I CELLS + !  LOOP DROP
   1 3 PAL ROTATE-PALETTE
   0 GFX-CLS  100 80 WAVE PAL 0 DRAW-INDEXED
   WOBBLE 0 0 256 192 RASTER-SCROLL  SHOW 16 FRAME ;
```

下にある語は、任意のアドレスの色番号を任意の256セルの色で描く `GFX-INDEXED` ( addr w h palette x y key -- )、`GFX-ROW-SHIFT` ( table x y w h -- )、`GFX-ROW-COLOR` ( table rgb x y w h -- ) です。

`GFX-RGB` ( addr w h stride x y key -- ) は、メモリ上の色そのものを描きます。1行に256色を超える絵（エミュレータが自分で合成した画面など）に使います。1画素は4バイトで、`L!` が書き込む形の色 `$RRGGBB` です。4バイト目は使いません。各行は前の行から `stride` バイト後に始まるので、幅の広いバッファの一部を描けます。0 は w × 4 を表し、それより小さい数はエラーになります。色 `key` の画素は描かず（負の数ならなし）、描画先の画像からはみ出た部分も描きません。絵の全体がメモリの中にある必要があります。反転と拡大はしません。画像に描いてから、`IMAGE-SCALE` を使ってコピーしてください。

```forth
CREATE FRAME-BUFFER 256 240 * 4 * ALLOT
: PIXEL! ( rgb x y -- )   256 * + 4 * FRAME-BUFFER + L! ;
: SHOW-FRAME ( -- )   FRAME-BUFFER 256 240 0 0 0 -1 GFX-RGB  SHOW ;
```

語の一覧：[GAME](../word-reference/WORD_REFERENCE.md#w-464f5254483a47414d45), [GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`/SPRITE`](../word-reference/WORD_REFERENCE.md#w-47414d453a2f535052495445), [`DRAW-INDEXED`](../word-reference/WORD_REFERENCE.md#w-47414d453a445241572d494e4445584544), [`DRAW-SPRITES`](../word-reference/WORD_REFERENCE.md#w-47414d453a445241572d53505249544553), [`INDEX!`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455821), [`INDEX@`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455840), [`INDEXED-DATA`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455845442d44415441),
[`INDEXED-H`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455845442d48), [`INDEXED-W`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455845442d57), [`INDEXED:`](../word-reference/WORD_REFERENCE.md#w-47414d453a494e44455845443a), [`PALETTE!`](../word-reference/WORD_REFERENCE.md#w-47414d453a50414c4554544521), [`PALETTE:`](../word-reference/WORD_REFERENCE.md#w-47414d453a50414c455454453a), [`PALETTE@`](../word-reference/WORD_REFERENCE.md#w-47414d453a50414c4554544540), [`RASTER-COLOR`](../word-reference/WORD_REFERENCE.md#w-47414d453a5241535445522d434f4c4f52), [`RASTER-SCROLL`](../word-reference/WORD_REFERENCE.md#w-47414d453a5241535445522d5343524f4c4c),
[`ROTATE-PALETTE`](../word-reference/WORD_REFERENCE.md#w-47414d453a524f544154452d50414c45545445), [FRAME](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4652414d45), [GFX-CLS](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d434c53), [`GFX-INDEXED`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4445584544), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954), [`GFX-RGB`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d524742), [`GFX-ROW-COLOR`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d524f572d434f4c4f52), [`GFX-ROW-SHIFT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d524f572d5348494654),
[`IMAGE-SCALE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a494d4147452d5343414c45), [SHOW](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [REQUIRE-GAME](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d47414d45)

### 数学座標と関数のグラフ

浮動小数点数の語がある版では、ライブラリは数学の座標でも描けます（`src/graphics/graphics_float.fs`。`-Dfloat=false` の版には、これらの語はありません）。`X-RANGE` と `Y-RANGE` で、画像に平面のどの部分を映すかを決めます。x は左端から右端へ向かって増え、y は下端から上端へ向かって増えます。どちらも初めは -1 から 1 です。点は、いちばん近い画素に描きます。

```forth
REQUIRE-GRAPHICS  ALSO GRAPHICS
320 200 GFX-INIT
-3.2e0 3.2e0 X-RANGE  -1.5e0 1.5e0 Y-RANGE
128 128 128 COLOR  AXES
255 255 0 COLOR  ' FSIN PLOT
: PARABOLA ( F: x -- y )  FDUP F* 1e0 F- ;
0 255 255 COLOR  ' PARABOLA PLOT
SHOW
```

`examples/trig.fs` は、sin x・cos x・tan x のグラフを、格子、目盛りの文字、凡例とともに描きます。tan x が画像よりはるかに大きい所では `PLOT` に NaN を返し、漸近線のところでグラフを切ります（`sigma.exe examples/trig.fs`）。`examples/graphs.fs` は、棒グラフ、折れ線グラフ、円グラフ、散布図と回帰直線、ヒストグラム、関数のグラフ、リサージュ図形、極座標のバラ曲線の8つを、描き進めるアニメーションで順に表示します（Space か Enter で次へ、Q か Esc で終了）。

| 語 | スタック | 説明 |
| --- | --- | --- |
| `X-RANGE` | ( F: lo hi -- ) | 左端を x = lo、右端を x = hi にする。 |
| `Y-RANGE` | ( F: lo hi -- ) | 下端を y = lo、上端を y = hi にする。 |
| `MPSET` | ( F: x y -- ) | 点 x y の画素を描く。 |
| `MLINE` | ( F: x1 y1 x2 y2 -- ) | 2点を結ぶ線。 |
| `AXES` | ( -- ) | x = 0 と y = 0 の軸を、画像の端から端まで描く。範囲の外にある軸は描かない。 |
| `PLOT` | ( xt -- ) | 関数 xt ( F: x -- y ) のグラフ。画像の各列の x での y を求め、隣の列どうしを線で結ぶ。 |

範囲は lo が hi より小さく、どちらも有限でなければなりません。そうでないと、`X-RANGE` と `Y-RANGE` は `NUMBER ERROR !` になり、範囲は元のままです。数でない座標（NaN）は何も描かず、`PLOT` は y が NaN のところ（関数が定義されないところなど）を空けます。画素の位置が -2^61 .. 2^61 を超えるとき（無限大を含む）は、`LINE` と同じくその限界まで寄せるので、そのような端を持つ線は向きが変わることがあります。

語の一覧：[GRAPHICS](../word-reference/WORD_REFERENCE.md#w-464f5254483a4752415048494353), [`AXES`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a41584553), [COLOR](../word-reference/WORD_REFERENCE.md#w-47524150484943533a434f4c4f52), [GFX-INIT](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4746582d494e4954), [`LINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4c494e45), [`MLINE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d4c494e45), [`MPSET`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4d50534554), [`PLOT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a504c4f54),
[SHOW](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53484f57), [`X-RANGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a582d52414e4745), [`Y-RANGE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a592d52414e4745), [REQUIRE-GRAPHICS](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

## サウンド

Sigma は、MSX BASIC の `PLAY` のように音楽を鳴らします。音は、機種の制限を持たない16声の「標準の音」で作ります。録音した音（WAV ファイル）と、ProTracker のモジュール（MOD ファイル）も鳴らせます。機種らしさ（MSX、Atari ST、NES、コモドール64、コナミの SCC、Amiga）は、`include/` のライブラリが加えます。ライブラリは標準の音の語だけで書いてあります。音は専用の音のスレッドが作るので、音楽が鳴っている間もプログラムは先へ進みます。音の語は、起動したときの辞書にはありません。`REQUIRE-AUDIO` を最初に実行したときに、`AUDIO` 語彙、`SND-` の語、Forth で書いた音のライブラリ（`src/audio/audio.fs`、プログラムに組み込み済み）が加わります。2回目以降は何もしません。グラフィックスの語と同じく検索順序は変えないので、`ALSO AUDIO` で語を見えるようにします。

```forth
REQUIRE-AUDIO
ALSO AUDIO
S" T150 O4 L8 CDEFGAB>C" PLAY               \ 声部A。MSX BASIC の PLAY "..." と同じ
S" O4 C2" S" O4 E2" S" O4 G2" PLAY3         \ 和音。3つの声部が同時に始まる
BEEP
1 INSTRUMENT PULSE 16384 DUTY 5 150 35000 100 ADSR   \ 音色1: 幅1/4のパルスで、だんだん小さくなる
2 INSTRUMENT TRIANGLE
: TUNE S" T120 L8 O4 @1 V12 CEGE CEGE" S" T120 L4 O3 @2 V12 CGCG" PLAY2 ;
TUNE
REQUIRE nes-sound.fs                        \ include/ のライブラリ
NES-SOUND                                   \ ここからは、音色が NES の段階になる
TUNE
```

`PLAY` は、MSX と同じく、音符が声部の待ち行列（各32個）に入りきったところで戻ります。そのあとは、音楽がひとりでに進みます。待ち行列がいっぱいの間、`PLAY` は待ちます。このとき Ctrl+C を押すと、音楽を止めて `USER INTERRUPT !`（THROW -28）になります。待っていないときの Ctrl+C は、これまでどおりです。音の出力装置がないときも、語は同じ時間で、音を出さずに動きます（どちらなのかは `AUDIO?` で分かります）。

セッションが終わると、Sigmaは音声の処理を止めて出力装置を解放します。待ち行列の音楽を最後まで鳴らすまで待つ動作ではありません。音声の後始末が完了しない場合は、`audio shutdown incomplete`を表示し、終了コード1で終わります。

単位はどの語でも同じです。周波数は Hz、時間はミリ秒、割合は 0〜65535、音程の差はセント（半音の1/100）です。引数はすべて整数です。

語の一覧：[ADSR](../word-reference/WORD_REFERENCE.md#w-415544494f3a41445352), [`AUDIO?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a415544494f3f), [BEEP](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [DUTY](../word-reference/WORD_REFERENCE.md#w-415544494f3a44555459), [INSTRUMENT](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e54), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [PLAY2](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [PLAY3](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415933),
[PULSE](../word-reference/WORD_REFERENCE.md#w-415544494f3a50554c5345), [TRIANGLE](../word-reference/WORD_REFERENCE.md#w-415544494f3a545249414e474c45), [`AUDIO`](../word-reference/WORD_REFERENCE.md#w-464f5254483a415544494f), [`REQUIRE-AUDIO`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d415544494f)

### MML（音楽の記述）

`PLAY` などの語は、MSX BASIC の MML（MSX Red Book が説明する MSX1 の ROM のもの）を受け付けます。大文字と小文字は同じに扱い、空白は読み飛ばします。声部ごとに、オクターブ、長さ、テンポ、音量、音色を、次の `PLAY` まで覚えています。`0 PLAYS` のあとも覚えています。`BEEP` で初期値に戻ります。コマンドだけの `PLAY`（`S" @1 V12" PLAY`）で、次の `PLAY` のためにこれらを設定できます。

| コマンド | 意味 |
| --- | --- |
| `A`〜`G` | 音符。`+` か `#`（シャープ）か `-`（フラット）、長さ 1〜64（省略すると `L` の値）、付点（1つごとに1.5倍）を続けられる。`B+` は同じオクターブの `C`、`C-` は同じオクターブの `B` になる（ROM の表のとおり）。 |
| `R` | 休符。長さ 1〜64（省略すると4）と付点。 |
| `N` | 番号 0〜96 で音符を指定する。オクターブは n / 12 + 1、音は n を12で割った余り（`N36` は `O4 C`）。0 は休符。 |
| `O` | オクターブ 1〜8（初め4、数を省略すると4）。 |
| `<`、`>` | 1オクターブ下げる、上げる。 |
| `L` | 長さを書かない音符の長さ 1〜64（4: 4分音符）。 |
| `T` | テンポ 32〜255（1分間の4分音符の数、初め120）。音符の長さは 12000 / (長さ × テンポ) を1/50秒の単位にしたもの（5未満は5）。 |
| `V` | 音量 0〜15（8）。`V15` が最大で、1段下げるごとに 3 dB 小さくなり、`V0` は無音。`V-STEPS` を設定した音色（機種のライブラリが設定する）では、その16段の値になる。`V` は `S` を解除する。 |
| `S` | エンベロープの形 0〜15（0）。PSG の8種類の形のどれかで、後ろの音符が、音色のエンベロープの代わりにこれを使う。この音符は、`V` の値によらず最大の音量で鳴る。 |
| `M` | `S` のエンベロープの周期 1〜65535（255）。1回の上りまたは下りは、MSX と同じく 256 × M / 1789773 秒。 |
| `@` | 音色 0〜63（0）。 |
| `P` | 声部の左と右の大きさ。`P左,右` で、それぞれ -100〜100（百分率。負は逆相）。`P100,0` は左だけ、`P70,30` は左寄り、`P100,100` は中央。音色の `INSTRUMENT-PAN`、声の `VOICE-PAN` と掛け合わせる。`P` だけなら `P100,100`。 |
| `Y` | ビブラート。`Y深さ,速さ` で、深さはセント、速さは整数の Hz（1以上）。音色の `VIBRATO` の深さと速さを置き換える（始まるまでの時間は音色のもの）。`Y0` と `Y` だけは、音色のビブラートも止める。`Y` を書くまでは、音色のビブラートで鳴る。 |
| `K` | 音程に足すセント -100〜100（0）。 |
| `Q` | 音符の長さのうち鳴らす割合。8分のいくつかを 1〜8 で指定する（8）。`長さ × Q / 8`（付点を含む。1/50秒未満は1/50秒）で音符の終わりと同じように止め、残りは無音になる。音色の `NOTE-LIMIT` がそれより短ければ、そちらで止まる。 |
| `&` | 音符の後に書く。次の音符を鳴らし直さずにつなぐ。同じ高さならタイ、違う高さならスラーになる。エンベロープ、波形、ビブラートは続く。 |
| `_` | 音符の後に書く。`&` と同じくつなぎ、次の音符の高さへなめらかに移る。移る時間は音色の `PORTAMENTO`。それが 0 なら、次の音符の長さ全体で移る。 |

数を省略すると、かっこ内の既定値になります（ROM と同じ）。ただし `N` には数が必要です。これ以外の文字や範囲外の数は `INVALID MML !`（THROW -274）になり、その `PLAY` は何も鳴らしません。BASIC の変数を使う `X` と `=変数名;` は扱いません。Forth のプログラムで文字列をつないで渡してください。

`@`、`P`、`Y`、`K`、`Q`、`&`、`_` は Sigma で足した命令で、MSX BASIC にはありません。`P`、`Y`、`K`、`Q` は次に始まる音符から効き、次の `PLAY` へも `@` のあとへも残り、`BEEP` で初めの値に戻ります。命令と数の間、`,` の前後には空白を書けます。`P`、`K`、`P` の `,` の直後の `-` は符号です。音符の直後の `-` は、これまでどおりフラットです。数が1つだけの `P`、深さだけで速さのない `Y`、余分な `,` は誤りです。

`&` か `_` で次へつないだ音符は、長さの全部を鳴らします。`Q` は、つないだ音符の最後の1つにだけ効きます。2つの音符の間に命令を書けます（`C&>C`、`C_V12E`）。つないだ先の音符は新しい音量と `K` で鳴りますが、`P`、`Y`、音色は最初の音符が始まったときのままです。間の休符と `@`、`PLAY` の最後の音符の後の `&` と `_` は誤りです。次の `PLAY` へはつなぎません。最初の音符がすでに終わっているとき（エンベロープが 0 になった、`NOTE-LIMIT` で止まった）は、つないだ先の音符は鳴りません。

```forth
S" P100,0 O4 L4 C&E_>C2" S" P0,100 Y20,6 O3 L2 Q6 C G" PLAY2   \ 左: スラーとなめらかな移動。右: ビブラート、音を切る
```

定義の外の `S"` の文字列は1つずつ別の場所に置かれるので、8声の `PLAYS` も1行で書けます。くり返し鳴らす曲は、文字列が辞書に入る定義の中に書くのがよい方法です。

語の一覧：[`BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [INSTRUMENT-PAN](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e542d50414e), [`NOTE-LIMIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f54452d4c494d4954), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [PLAY2](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [`PLAYS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415953), [`PORTAMENTO`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504f5254414d454e544f), [`V-STEPS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a562d5354455053),
[`VIBRATO`](../word-reference/WORD_REFERENCE.md#w-415544494f3a5649425241544f), [VOICE-PAN](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d50414e)

### 演奏の語

標準の音は16声です。`PLAY` は声1〜8、`SFX` と `PLAY-TONE` は声9〜12、モジュールは声13〜16を使います。互いに声を取り合いません。

| ワード | スタック | 説明 |
| --- | --- | --- |
| `REQUIRE-AUDIO` | ( -- ) | 音の語を読み込む（最初の1回だけ）。`REQUIRE-GRAPHICS` と同じく解析器が扱う語で、定義の中では使えない。 |
| `PLAY` | ( c-addr u -- ) | MML を声部Aで鳴らす。音符のない声部BとCも、次の `PLAY` をAと同時に始める。 |
| `PLAY2`、`PLAY3` | ( c-addr1 u1 c-addr2 u2 -- )、( c-addr1 u1 c-addr2 u2 c-addr3 u3 -- ) | 声部AとB、またはA、B、Cを同時に鳴らし始める。 |
| `PLAY-RESET` | ( -- ) | `0 PLAYS` と同じくMMLの演奏とその声を停止し、声部のMMLの設定（オクターブ、長さ、テンポ、音量、音色、`S` と `M`、`P`、`Y`、`K`、`Q`）を起動時の値に戻す。音は鳴らさない。SFX・MOD・標本・音色は保持する。`BEEP` は音を鳴らして同じことを行い、SFX と MOD も止める。 |
| `PLAYS` | ( c-addr1 u1 ... c-addrn un n -- ) | 最初の n 声を同時に鳴らし始める。n は 1〜8。`0 PLAYS` はMMLの演奏とその声を停止し、SFX・MOD・標本・音色・声部のMMLの設定を保持する。音のスレッドが停止を受け付けてから戻る。 |
| `PLAY?` | ( n -- flag ) | 声部 n（1〜8。0 ならいずれか）に、まだ鳴らす音符があるか。MSX BASIC の `PLAY(n)`。音符のない声部も、`PLAY` の区切りを音のスレッドが受け取るまで（1/50秒以内）は真になる。 |
| `PLAY-TONE` | ( hz ms -- ) | hz（0〜1000000）の矩形波を ms ミリ秒、音楽と並べて鳴らす。`SFX` の声の1つを使う。 |
| `BEEP` | ( -- ) | 音楽、効果音、モジュールを止め、声部のMMLの設定を初めの状態にして、ビープ音（約1316 Hz の矩形波を `V7` で 40 ms）を鳴らす。音のスレッドが音楽を止めてから戻る。音色と、すべての声にかかる設定は残る。 |
| `AUDIO?` | ( -- flag ) | 音が出力装置に届くか。実行中に出力が失敗すると（Linuxで音を流すコマンドが終わるなど）偽になり、プログラムを起動し直すまで音は出ない。 |

語の一覧：[`AUDIO?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a415544494f3f), [`BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [PLAY-RESET](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c41592d5245534554), [`PLAY-TONE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c41592d544f4e45), [`PLAY2`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [`PLAY3`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415933), [`PLAY?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c41593f),
[`PLAYS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415953), [`SFX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534658), [`REQUIRE-AUDIO`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d415544494f), [`REQUIRE-GRAPHICS`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

### 音色

MML の `@n` は音色 n で鳴らします。`INSTRUMENT` は、この表の語で変える音色を選びます。変更は、その音色で次に始まる音符から効きます。音色は、設定し直すまで、設定された内容を持ち続けます。

```forth
1 INSTRUMENT  PULSE 16384 DUTY  10 200 40000 300 ADSR  12 6 150 VIBRATO
2 INSTRUMENT  SAW  1 800 20000 FILTER  65535 20000 INSTRUMENT-PAN
S" @1 V12 CDEF" S" @2 V12 O3 C2G2" PLAY2
```

| ワード | スタック | 説明 |
| --- | --- | --- |
| `INSTRUMENT` | ( n -- ) | 下の語で変える音色 n（0〜63）を選ぶ。 |
| `SQUARE`、`PULSE`、`TRIANGLE`、`SAW`、`NOISE` | ( -- ) | 音色の波形。矩形波（幅が周期の半分のパルス。初めはこれ）、`DUTY` の幅のパルス、三角波、のこぎり波、シフトレジスタのノイズ。 |
| `DUTY` | ( ratio -- ) | `PULSE` の幅。1周期に対する割合 0〜65535（初め32768）。 |
| `WAVETABLE` | ( addr n -- ) | addr からのセルにある n 個（1〜65536）の符号付き16ビットの値を、音色の1周期の波形にする。標本の領域を n 個分使う。 |
| `SAMPLE-INSTRUMENT` | ( n -- ) | 音色が標本 n（0〜63）を音符で鳴らすようにする。`O4 C` で標本そのままの速さになる。-1 で外し、矩形波に戻す。 |
| `NOISE-LFSR` | ( bits tap -- ) | ノイズのシフトレジスタ。長さは bits（2〜32）ビットで、ビット tap（1〜bits - 1）とビット0を帰還する。初めは `15 1`。ノイズは音符の1周期に16回進むので、高い音符ほど明るいノイズになる。 |
| `NOISE-RATE` | ( hz -- ) | 音符によらず、ノイズを1秒に hz 回（1/1000 Hz 単位）進める。0 で、初めと同じく音符の1周期に16回。 |
| `NOISE-MIX` | ( mode -- ) | ノイズを音色の音と混ぜる。0 混ぜない、1 足す、2 ゲート（両方が高いときだけ高い。PSG の混ぜ方）。 |
| `ADSR` | ( attack-ms decay-ms sustain release-ms -- ) | エンベロープの簡単な書き方。直線のアタック、sustain（0〜65535）までの指数のディケイ、音符が止まるまでの保持、指数のリリース。`ENVELOPE` の区切りとして設定する。 |
| `ENVELOPE` | ( addr n loop release -- ) | addr からの n 個（0〜16）の区切りでエンベロープを書く。区切りは3セルで、到達する値（0〜65535）、時間（ミリ秒）、曲線（0 直線、1 指数）。loop は最後の区切りのあとに戻る区切りの番号、release は音符が止まるまで留まる区切りの番号（どちらも -1 でなし）。n = 0 でエンベロープなし。 |
| `PITCH-SWEEP` | ( cents ms -- ) | 音符が鳴っている間、ms ミリ秒ごとに音程を cents 変える（負で下がる）。 |
| `PITCH-SWEEP-LIMIT` | ( low-hz high-hz -- ) | 音程が low-hz〜high-hz の外にある間、音符を消音する。`0 0` で制限なし。 |
| `PORTAMENTO` | ( ms -- ) | 前の音符から ms ミリ秒かけて次の音符へ移る。0 でなし。 |
| `VIBRATO` | ( cents hz delay-ms -- ) | 深さ cents、速さ hz のビブラート。音符の開始から delay-ms 後に始まる。`0 0 0` でなし。 |
| `RING`、`SYNC` | ( voice -- ) | 音色の波形に、源の声（1〜16）の発振を掛ける。または、その声の1周期ごとに波形を最初に戻す。0 でなし。 |
| `PITCH-MOD` | ( voice cents -- ) | 源の声（1〜16）の出力で、音程を最大 cents 変える。声 0 でなし。 |
| `VOLUME-MOD` | ( voice ratio -- ) | 源の声（1〜16）の出力で、音量を最大 ratio（0〜65535）変える。声 0 でなし。 |
| `MOD-ONLY` | ( flag -- ) | 真なら、この音色の声は出力に混ぜず、変調の源にだけ使う。 |
| `PHASE-RESET` | ( flag -- ) | 真なら、音符ごとに波形を先頭から始める。 |
| `NOTE-LIMIT` | ( ms -- ) | 音符を、開始から ms ミリ秒で止める。0 で制限なし。 |
| `FILTER` | ( mode hz resonance -- ) | 音色を、その音色のフィルターに通す。mode は 0 なし、1 ローパス、2 バンドパス、3 ハイパス、4 ローパス＋ハイパス（ノッチ）、5 ローパス＋バンドパス、6 バンドパス＋ハイパス、7 三つすべて。周波数は 0〜1000000 Hz、resonance は 0〜65535。 |
| `INSTRUMENT-PAN` | ( left right -- ) | 音色の左右それぞれの音量 -65535〜65535（負は逆相）。初めは `65535 65535`。 |
| `REVERB-SEND` | ( ratio -- ) | 音色の音をリバーブへ送る量 0〜65535（初め0）。 |

時間は 0〜3600000 ミリ秒です。範囲外の数は `NUMBER ERROR !` になります。

まだ鳴っている声で次の音符が始まるとき、エンベロープは 0 からではなく、その声の今の音量から始まります。休符なしで続く音符の始まりごとに、ノイズが出ないようにするためです。鳴っていなかった声は 0 から始まります。

語の一覧：[`ADSR`](../word-reference/WORD_REFERENCE.md#w-415544494f3a41445352), [`DUTY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a44555459), [`ENVELOPE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a454e56454c4f5045), [`FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a46494c544552), [`INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e54), [`INSTRUMENT-PAN`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e542d50414e), [`MOD-ONLY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d4f442d4f4e4c59), [`NOISE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f495345),
[`NOISE-LFSR`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f4953452d4c465352), [`NOISE-MIX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f4953452d4d4958), [`NOISE-RATE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f4953452d52415445), [`NOTE-LIMIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4e4f54452d4c494d4954), [`PHASE-RESET`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50484153452d5245534554), [`PITCH-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50495443482d4d4f44), [`PITCH-SWEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50495443482d5357454550), [`PITCH-SWEEP-LIMIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50495443482d53574545502d4c494d4954),
[PLAY2](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [`PORTAMENTO`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504f5254414d454e544f), [`PULSE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50554c5345), [`REVERB-SEND`](../word-reference/WORD_REFERENCE.md#w-415544494f3a5245564552422d53454e44), [`RING`](../word-reference/WORD_REFERENCE.md#w-415544494f3a52494e47), [`SAMPLE-INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53414d504c452d494e535452554d454e54), [`SAW`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534157), [`SQUARE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a535155415245),
[`SYNC`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53594e43), [`TRIANGLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a545249414e474c45), [`VIBRATO`](../word-reference/WORD_REFERENCE.md#w-415544494f3a5649425241544f), [`VOLUME-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4c554d452d4d4f44), [`WAVETABLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a574156455441424c45)

### 機種の段階

標準の音を、機種が持つ段階に丸める語です。次の節のライブラリはこれらの語で書いてあり、プログラムから直接使うこともできます。初めの6語は `INSTRUMENT` で選んだ音色に、あとの3語はすべての声に設定します。時計（clock）は 1/1000 Hz 単位で、Hz の整数にならない時計も指定できます。

| ワード | スタック | 説明 |
| --- | --- | --- |
| `PITCH-PERIOD` | ( clock divider offset min max -- ) | 音程を clock / (divider × (周期 + offset)) に丸める。周期は min〜max の整数（min + offset は1以上）。標本の音色では、再生の速さを丸める。clock 0 で丸めない。 |
| `PITCH-STEP` | ( clock bits -- ) | 音程を clock × n / 2^bits（n は整数、bits は 1〜32）に丸める。SID の周波数レジスタの形。clock 0 で丸めない。 |
| `VOLUME-STEPS` | ( addr n -- ) | 音量とエンベロープを、addr からのセルにある昇順の n 段（0〜128）の値（0〜65535）のうち、デシベルで最も近い段に丸める。0 で丸めない。 |
| `V-STEPS` | ( addr n -- ) | MML の `V0`〜`V15` が、addr からのセルにある16個の値（0〜65535）を選ぶようにする。機種の音量レジスタと同じ動き。n は16。0 で1段 3 dB に戻す。`S` のエンベロープには使わない。 |
| `S-STEPS` | ( flag -- ) | 真なら、MML の `S` のエンベロープが、`VOLUME-STEPS` の段を同じ時間ずつ進む。PSG のエンベロープと同じ動きで、`MSX-SOUND` と `ST-SOUND` が設定する。偽ならデシベルで等しい速さで変わる（初期値）。`VOLUME-STEPS` を設定していない音色では、どちらも同じ。 |
| `DUTY-STEPS` | ( n -- ) | パルスの幅を n 段に丸める（0 と1周期全体にはしない）。0 で丸めない。 |
| `INTERPOLATION` | ( mode -- ) | 波形表と標本の読み方。0 は階段（初め）、1 は値の間を直線でつなぐ。 |
| `VOICE-LIMIT` | ( n -- ) | `PLAY` の声 1〜n だけを鳴らす（1〜8、初め8）。 |
| `MIXER` | ( mode -- ) | 声の混ぜ方。0 は足し算（初め）、1 は声1〜5を NES の式で混ぜる（声1・2を矩形波、声3を三角波、声4をノイズ、声5を DMC として扱い、その声の左右・フィルター・リバーブは使わない）。 |
| `OUTPUT-BITS` | ( bits rate -- ) | 出力を bits ビット（1〜16、0 で丸めない）に丸め、rate Hz（0 で毎フレーム）ごとに更新する。 |

語の一覧：[`DUTY-STEPS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a445554592d5354455053), [`INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e54), [`INTERPOLATION`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e544552504f4c4154494f4e), [`MIXER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d49584552), [`OUTPUT-BITS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4f55545055542d42495453), [`PITCH-PERIOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50495443482d504552494f44), [`PITCH-STEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a50495443482d53544550), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159),
[`V-STEPS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a562d5354455053), [`VOICE-LIMIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d4c494d4954), [`VOLUME-STEPS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4c554d452d5354455053)

### すべての声にかかる設定

すぐに効き、`BEEP` と停止のあとも残ります。

| ワード | スタック | 説明 |
| --- | --- | --- |
| `REVERB` | ( delay-ms feedback volume -- ) | リバーブ。遅れ 0〜341 ms、帰還 -65535〜65535、出力の量 0〜65535（0 で切る）。音色が `REVERB-SEND` で送った音にかかる。 |
| `REVERB-FIR` | ( addr n -- ) | リバーブの帰還に、addr からのセルにある n 個（0〜8）の符号付きの係数（128 を1とする）をかける。0 で係数なし。 |
| `VOICE-PAN` | ( left right voice -- ) | 声 1〜16 の左右それぞれの音量 -65535〜65535（負は逆相）。その声が何を鳴らしても効く。初めは `65535 65535`。音色の `INSTRUMENT-PAN`、MML の `P` と掛け合わせる。 |
| `MASTER-FILTER` | ( mode hz stage -- ) | すべての声にかけるフィルター。stage は 1 か 2 で、1段目が先にかかるので、2つを続けてかけられる。mode は 0 なし、1 ローパス、3 ハイパス（2極、1オクターブで 12 dB）、11 ローパス、13 ハイパス（1極、1オクターブで 6 dB）。周波数は hz。 |
| `TONE-CONTROL` | ( bass treble -- ) | 低音（約 200 Hz 以下）と高音（約 4 kHz 以上）を -12〜12 dB の範囲で増減する。 |
| `MASTER-VOLUME` | ( ratio -- ) | すべての声の音量 0〜65535（初め65535）。 |
| `VOICE-HOLD` | ( instrument hz volume voice -- ) | 声 1〜16 で、音色（0〜63）を hz（1/1000 Hz 単位）と音量（0〜65535）で、次の指示まで鳴らし続ける。同じ音色をもう一度指定すると、エンベロープを続けたまま、音程と音量が変わり、音色の今の設定（波形、デューティー、フィルターなど。エンベロープを除く）を取り込む。鳴っている途中の音色を変えるのに使う。別の音色では最初から鳴らす。エンベロープが 0 で終わっても、声は 0 のまま保つ。音量 0 でその場で止める。`PLAY`、`SFX`、モジュール、停止は、それぞれの声を取り戻す。 |
| `VOICE-OSC` | ( voice -- n ) | 声 1〜16 の発振の値 -32768〜32767。 |
| `VOICE-ENV` | ( voice -- ratio ) | 声のエンベロープの値 0〜65535。 |
| `VOICE-POS` | ( voice -- n ) | 声が鳴らしている標本の再生位置。標本を鳴らしていなければ -1。 |
| `VOICE-ENDS` | ( voice -- n ) | 声の標本が終わった回数とループした回数の合計。増え続ける。 |
| `VOICE-ON?` | ( voice -- flag ) | 声が鳴っているか。 |

`VOICE-` の語が読む値は、音のスレッドが数ミリ秒ごとに書きます。音のスレッドは Forth を呼ばないので、標本の終わりやループは、プログラムが `VOICE-ENDS` を読み直して知ります。大きな音の16声を同時に鳴らすと、出力の上限を超えて音が切れることがあります。このための音量の自動調整はしません。

語の一覧：[`BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [`INSTRUMENT-PAN`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e542d50414e), [`MASTER-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d41535445522d46494c544552), [`MASTER-VOLUME`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d41535445522d564f4c554d45), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [`REVERB`](../word-reference/WORD_REFERENCE.md#w-415544494f3a524556455242), [`REVERB-FIR`](../word-reference/WORD_REFERENCE.md#w-415544494f3a5245564552422d464952), [`REVERB-SEND`](../word-reference/WORD_REFERENCE.md#w-415544494f3a5245564552422d53454e44),
[`SFX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534658), [`TONE-CONTROL`](../word-reference/WORD_REFERENCE.md#w-415544494f3a544f4e452d434f4e54524f4c), [`VOICE-ENDS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d454e4453), [`VOICE-ENV`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d454e56), [`VOICE-HOLD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d484f4c44), [`VOICE-ON?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d4f4e3f), [`VOICE-OSC`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d4f5343), [`VOICE-PAN`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d50414e),
[`VOICE-POS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d504f53)

### 機種のライブラリ

`include/` のファイルは、標準の音に機種らしさを加えます。上の節の語で設定を行う Forth のソースで、語は `AUDIO` 語彙に入ります。起動時の `FPATH` は、カレントディレクトリ、プログラムと同じフォルダーにある `include` の順なので、どのディレクトリからでも `REQUIRE msx-sound.fs` でライブラリを読み込めます（`FPATH` は[ユーザーマニュアル](USER_MANUAL.ja.md)を参照）。

```forth
REQUIRE-AUDIO  ALSO AUDIO
REQUIRE chips.fs
NES-SOUND                                    \ すべての音色が NES の段階になる
1 INSTRUMENT NES-TRIANGLE  2 INSTRUMENT NES-NOISE
S" O5 L8 CEGE" S" O5 L8 EGBG" S" @1 O3 L4 CG" S" @2 O8 L8 BBBB" 4 PLAYS
STANDARD-SOUND                               \ 機種をやめる
3 INSTRUMENT SCC STYLE  4 INSTRUMENT C64 STYLE SAW
S" @3 O4 L8 CDEF" S" @4 O3 L4 CG" PLAY2      \ 1つの PLAY で2つの機種
```

| ファイル | ワード | スタック | 説明 |
| --- | --- | --- | --- |
| `chip-sound.fs` | `STANDARD-SOUND` | ( -- ) | 標準の音に戻す。64の音色すべてから機種の段階をなくし、`VOICE-LIMIT`、`MIXER`、`OUTPUT-BITS`、`MASTER-FILTER`、`MOD-FILTER`、すべての声の `VOICE-PAN` を起動時の値に戻す。音色の波形やエンベロープなどと、`MASTER-VOLUME`、リバーブ、`TONE-CONTROL` は変えない。 |
| | `STANDARD-STEPS` | ( -- ) | 選んだ音色から機種の段階をなくす。 |
| `msx-sound.fs` | `MSX-SOUND` | ( -- ) | MSX の AY-3-8910（1789773 Hz）。3声、周期 1〜4095、AY の16段の音量、17ビットのノイズ。 |
| | `MSX-STEPS`、`AY-STEPS` | ( -- )、( clock -- ) | 選んだ音色を PSG の段階にする。時計は MSX のもの、または clock。 |
| | `SOUND` | ( reg value -- ) | PSG のレジスタ reg（0〜13）に value（0〜255）を書く（MSX BASIC の `SOUND`）。声1〜3を音色61〜63で鳴らし、途中で `INSTRUMENT` でこれらの音色を選ぶ。R7 の初めの値は、MSX BASIC と同じ 184（音程あり、ノイズなし）。`PLAY`、`BEEP`、停止はこれらの声を取り戻し、次の `SOUND` でまた鳴る。 |
| `st-sound.fs` | `ST-SOUND`、`ST-STEPS` | ( -- ) | Atari ST の YM2149（2 MHz）。3声と、1.5 dB 刻みの32段の音量。 |
| | `STE-SOUND` | ( -- ) | STE。`ST-SOUND` を5声にする（2声は標本用）。低音・高音の調整は `TONE-CONTROL` で行う。 |
| | `STE-LEFT`、`STE-RIGHT`、`STE-STEPS` | ( -- ) | 選んだ音色を STE の標本のチャンネルにする。標本を1秒に 50066 / 周期 個の速さで鳴らし（周期は 1〜8。STE の 1、2、4、8 だけではない）、左または右に置く。`STE-STEPS` は速さだけを設定する。2チャンネルの WAV は1つに混ぜて読み込むので、左と右は2つの標本を2つの声で鳴らす。 |
| `nes-sound.fs` | `NES-SOUND` | ( -- ) | NES の APU（NTSC）。5声を NES の式で混ぜる（`MIXER` 1）。11ビットのタイマー、16段の音量、8分の1刻みのデューティ。出力のフィルター（90 Hz のハイパスと 14 kHz のローパス、どちらも1極）を `MASTER-FILTER` の2段に設定する。 |
| | `NES-STEPS`、`NES-PULSE` | ( -- ) | 選んだ音色を矩形波の段階にする。`NES-PULSE` は波形もパルスにする。 |
| | `NES-TRIANGLE` | ( -- ) | 選んだ音色を32段の三角波にする。`V` によらず最大の音量で鳴る。呼ぶたびに領域を32個分使う。 |
| | `NES-NOISE` | ( -- ) | 選んだ音色をノイズにする。ノイズの周期は音符に従う（NES の16種類だけでなく、4〜4068 の整数）。低い音符は低い響き、高い音符はシャーという音になる。 |
| | `NES-SHORT-NOISE` | ( -- ) | `NES-NOISE` と同じで、ノイズを短い周期のモードにする。93（または31）回で繰り返し、金属的な音になる。 |
| | `NES-DMC` | ( -- ) | 選んだ音色を DMC にする。標本を鳴らす音色（`SAMPLE-INSTRUMENT`）に使う。標本を1秒に 1789773 / 周期 個の速さで鳴らし（周期は NES の16種類だけでなく、54〜428 の整数）、`V` によらず最大の音量で鳴る。声5で鳴らす。標本は DMC の1ビットごとに1つの値を持つ。1ビット差分は、先にプログラムで値に直しておく。 |
| `c64-sound.fs` | `C64-SOUND`、`C64-STEPS` | ( -- ) | C64 の SID（PAL）。3声、周波数レジスタ（985248 Hz × n / 2^24）、12ビットのパルス幅、23ビットのノイズ。 |
| | `C64-FILTER` | ( mode cutoff resonance -- ) | 選んだ音色に、SID のフィルターをレジスタの値で設定する。mode は SID のビットの和（1 ローパス、2 バンドパス、4 ハイパス。0 でなし）、cutoff は 0〜2047（30 Hz から、1段 5.8 Hz）、resonance は 0〜15。フィルターは声ごとに別で、6581 の歪みはない。鳴っている途中で動かすには、設定し直してから `VOICE-HOLD` でその音色を指定する。 |
| `scc-sound.fs` | `SCC-SOUND`、`SCC-STEPS` | ( -- ) | コナミの SCC。5声、3579545 / (32 × (周期 + 1)) Hz、16段の音量。 |
| | `SCC-WAVE` | ( c-addr n -- ) | c-addr からの符号付きの32バイトを、音色 n の波形にし、SCC の段階を設定する。実行後は音色 n が選ばれている。呼ぶたびに領域を32個分使う。 |
| `amiga-sound.fs` | `AMIGA-SOUND`、`AMIGA-STEPS` | ( -- ) | Amiga の Paula（PAL）。4声、標本を1秒に 3546895 / 周期 個の速さで鳴らす（周期は123以上）。65段の音量。A500 のローパス（1極、約 4.9 kHz）を `MASTER-FILTER` の1段目に設定する。声1・4を左、声2・3を右に置く（`VOICE-PAN`）。`VOICE-LIMIT` を大きくして鳴らすそのあとの声は、中央のまま。 |
| | `AMIGA-FILTER` | ( flag -- ) | LED フィルター（約 3.3 kHz のローパス。4.9 kHz のローパスのあとに、`MASTER-FILTER` の2段目としてかかる）を入れるか切るか。モジュールの効果 `E0x` も、モジュールの声に同じフィルターを使う。 |
| `chips.fs` | `STYLE` | ( chip -- ) | 選んだ音色を、`MSX`（1）、`ST`（2）、`NES`（4）、`C64`（8）、`SCC`（16）、`AMIGA`（32）の段階にする。0 で標準の音の段階にする。1つの `PLAY` の声部を、別々の機種の音にできる。これら以外は `NUMBER ERROR !`。このファイルは、上の6つのライブラリを読み込む。 |

`MSX-SOUND` などの語は、64の音色すべてに機種の段階を設定し（実行後は音色0が選ばれている）、`VOICE-LIMIT` で `PLAY` の声をその機種の声の数に限り、`MIXER`、`OUTPUT-BITS`、`MASTER-FILTER`、`MOD-FILTER`、声の `VOICE-PAN` をその機種の値にします。音楽は止めず、声部のMMLの設定も変えません。音楽は `0 PLAYS` で止め、音色と音量は MML で指定してください。機種より多い声を鳴らすには、機種の語のあとで `VOICE-LIMIT` を大きくします。`NES-TRIANGLE`、`NES-NOISE`、`NES-SHORT-NOISE`、`NES-DMC`、`STE-LEFT`、`STE-RIGHT`、`SCC-WAVE` は自分の段階を設定するので、音色の波形とエンベロープは、機種の語のあとで設定してください。

ライブラリは、資料に書かれた動きに従って、音の高さと音量を機種と同じように丸めます。次の点は再現しません。NES のデューティが4種類だけであること（8分の1刻みのどれも鳴る）、NES のノイズと DMC の周期が16種類だけであること、DMC の1ビット差分（プログラムで値に直す）。PSG の3声が1つのエンベロープと1つのノイズを共有すること（声ごとに別に進む）、1 ms より短いエンベロープの周期。C64 のフィルターが送った声をまとめた1つであることとその歪み（声ごとに別のフィルターになる）、合成波形（`WAVETABLE` で鳴らす）、8ビットのノイズの出力。機種をレジスタの単位で再現するモデルは別のライブラリで、[PCMストリーム](#pcmストリーム)で説明します。

語の一覧：[`BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [`INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a494e535452554d454e54), [`MASTER-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d41535445522d46494c544552), [MASTER-VOLUME](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d41535445522d564f4c554d45), [`MIXER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d49584552), [`MOD-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d4f442d46494c544552), [`OUTPUT-BITS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4f55545055542d42495453), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159),
[PLAY2](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [PLAYS](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415953), [`SAMPLE-INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53414d504c452d494e535452554d454e54), [SAW](../word-reference/WORD_REFERENCE.md#w-415544494f3a534157), [`TONE-CONTROL`](../word-reference/WORD_REFERENCE.md#w-415544494f3a544f4e452d434f4e54524f4c), [`VOICE-HOLD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d484f4c44), [`VOICE-LIMIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d4c494d4954), [`VOICE-PAN`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d50414e),
[`WAVETABLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a574156455441424c45), [`AUDIO`](../word-reference/WORD_REFERENCE.md#w-464f5254483a415544494f), [REQUIRE-AUDIO](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d415544494f)

### 録音した音

標本 0〜63 は、辞書のメモリーとは別の 64 MiB の領域に置く、録音した音です。この領域は増えるだけで、標本を読み直すと新しい場所を使います。`FREE-SAMPLES` で空にします。波形表も同じ領域に置きます。

| ワード | スタック | 説明 |
| --- | --- | --- |
| `LOAD-SAMPLE` | ( c-addr u n -- ) | 8ビットか16ビットの PCM の WAV ファイル（モノラルかステレオ。ステレオはモノラルにまとめる）を、標本 n に読み込む。読めないファイルはそのエラー、そのような WAV でないファイルは `SAMPLE ERROR !`（THROW -276）、領域が足りなければ `OUT OF MEMORY !`。エラーのときは何も変わらない。データが、ファイルに書かれた大きさより前で終わっているときは、ある分だけを標本にする。 |
| `SAMPLE` | ( c-addr u rate n -- ) | c-addr からの符号付き8ビットの u バイトを、rate Hz（1000〜192000）で録音した標本 n にする。 |
| `LOOP-SAMPLE` | ( start end n -- ) | 標本 n を鳴らすとき、フレーム start から end までをくり返す。`0 0` でくり返さない。 |
| `SFX` | ( n -- ) | 標本 n をその速さで1回、すぐに、曲と並べて、声9〜12で鳴らす。同時に4つまで。5つ目は一番古いものと入れ替わる。 |
| `FREE-SAMPLES` | ( -- ) | 音楽、効果音、モジュールを止め、すべての標本、波形表、モジュールを消す。 |

標本を MML の音符で鳴らすには、[音色](#音色)の `SAMPLE-INSTRUMENT` を使います。

語の一覧：[`FREE-SAMPLES`](../word-reference/WORD_REFERENCE.md#w-415544494f3a465245452d53414d504c4553), [`LOAD-SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4c4f41442d53414d504c45), [`LOOP-SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4c4f4f502d53414d504c45), [`SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53414d504c45), [`SAMPLE-INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53414d504c452d494e535452554d454e54), [`SFX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534658)

### モジュール

| ワード | スタック | 説明 |
| --- | --- | --- |
| `LOAD-MOD` | ( c-addr u -- ) | ProTracker の4チャンネルのモジュール（`M.K.`、`M!K!`、`FLT4`、`4CHN`）を領域に読み込む。ほかのファイルは `MOD ERROR !`（THROW -277）、領域が足りなければ `OUT OF MEMORY !`。 |
| `PLAY-MOD` | ( flag -- ) | モジュールを最初から、`PLAY` や `SFX` と並べて、声13〜16で鳴らす。flag が真なら、終わったあと最初からくり返す。flag が偽なら、演奏済みの行に来たところで終わる（最後の行の後、または `Bxx`・`Dxx` で戻ったとき）。曲の終わりの `Dxx` がまだ演奏していない行へ移る場合は、その行を先に演奏する。 |
| `STOP-MOD` | ( -- ) | モジュールを止める。 |
| `MOD?` | ( -- flag ) | モジュールが鳴っているか。 |
| `MOD-FILTER` | ( mode hz -- ) | モジュールの効果 `E0x` が、モジュールの声に入り切りするフィルター。mode は `FILTER` と同じで、0（なし、初め）〜7。`AMIGA-SOUND` は、ここに Amiga の LED フィルターを設定する。 |

モジュールは、Paula の周期（PAL の時計）で鳴り、チャンネルは形式の決まりどおり左・右・右・左に振り分けます。鳴らす効果は、アルペジオ、上下のポルタメント、トーンポルタメント、ビブラート、トレモロ、音量の変化、サンプルのオフセット、位置の移動、パターンの区切り、音量の設定、速さとテンポ、細かいポルタメントと細かい音量の変化、パターンのループ、リトリガー、ノートカット、ノートディレイ、パターンディレイです。ビブラートとトレモロは常に正弦波です（`E4x`、`E7x`）。`E3x`、`E5x`、`E8x`、`EFx` は何もしません。音符がなくサンプル番号だけの行は、新しい音を始めません。今の音が終わるかループが一周した時点で、新しいサンプルのループに切り替わり（すでに音が止まっていれば、すぐに）、新しいサンプルにループがなければ無音になります。識別子が `FLT4` のモジュールでは、番号だけの行は鳴っている音を変えません。

語の一覧：[`FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a46494c544552), [`LOAD-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4c4f41442d4d4f44), [`MOD-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d4f442d46494c544552), [`MOD?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a4d4f443f), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [`PLAY-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c41592d4d4f44), [`SFX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534658), [`STOP-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53544f502d4d4f44)

### 音の出力装置

| システム | 出力先 |
| --- | --- |
| Windows | waveOut、48 kHz 16ビット ステレオ。10 msのバッファ8個で、最大80 ms分のPCMを先行して送る。装置は20 msの無音から始める。装置・OS側の遅延は別に加わる。 |
| Linux（配布版、静的リンク） | `pacat`、`pw-play`、`aplay` のうち最初に起動できたコマンドに、パイプで送る（約40 ms）。`pw-play` には、起動を見守る0.1秒の間、無音を送る。測定では、そのぶん音が約60 ms遅れた。 |
| Linux（ライブラリを読み込める版） | PulseAudio、次に ALSA、次に上のコマンド。 |
| macOS | AudioToolbox の AudioQueue で、既定の出力装置に送る。48 kHz 16ビット ステレオ（約80 ms）。フレームワークは実行時に読み込む。 |

プログラムが終了するとき、音のスレッドは、装置に渡した音が鳴り終わるのを待ってから装置を閉じます。mode 1の `SND-PCM-STOP` が戻った直後や、`PLAY?` が曲の終わりを知らせた直後に終了しても、音の最後まで聞こえます。そのぶん、終了はWindowsで約0.16秒、macOSで約0.14秒、Linuxで0.1秒未満だけ遅くなります（待ちの上限はWindowsが0.4秒、macOSが0.3秒）。

`BEEP`、`FREE-SAMPLES`、`PLAY` が待っている間の Ctrl+C は、音楽、効果音、モジュールを止めます。`0 PLAYS` は音楽だけ、`STOP-MOD` はモジュールだけを止めます。音量 0 の `VOICE-HOLD` は、1つの声を止めます（効果音は声9〜12）。音の状態（音色、標本、待ち行列）は辞書に含まれません。`SAVE` と `SAVESYS` は音の語とそれを使う語を保存しますが、音色の設定や標本の読み込みは、プログラムが起動してから行ってください。音の語を読み込んだ辞書は `SIGIMG47` で保存します。`SAVESYS` の前に読み込んだ `include/` のライブラリは保存したプログラムに入るので、そのプログラムには `include` フォルダーが要りません。

`SND-` の語は、ライブラリを書くための基本の語です: `SND-PLAY`、`SND-PLAYS`、`SND-PLAY-TONE`、`SND-BEEP`、`SND-PLAYING`、`SND-DEVICE`、`SND-INSTRUMENT`、`SND-WAVE`、`SND-DUTY`、`SND-ADSR`、`SND-RING`、`SND-SYNC`、`SND-FILTER`、`SND-WAVETABLE`、`SND-TONE`（そのほかの音色の語。番号で選ぶ）、`SND-GLOBAL`（すべての声にかかる設定の語）、`SND-VOICE`（値を読む `VOICE-` の語）、`SND-HOLD`、`SND-LOAD-SAMPLE`、`SND-SAMPLE`、`SND-LOOP-SAMPLE`、`SND-SAMPLE-INSTRUMENT`、`SND-SFX`、`SND-FREE-SAMPLES`、`SND-LOAD-MOD`、`SND-PLAY-MOD`、`SND-STOP-MOD`、`SND-MOD-PLAYING`、`SND-MOD-FILTER`。それぞれの説明は `HELP` で見られます。`SND-LOAD-SAMPLE` と `SND-LOAD-MOD` は、エラーを THROW せずに ior を返します。`SND-SOUND`、`SND-CHIP`、`SND-CHIPS`、`SND-STYLE`、`SND-AMIGA-FILTER` は、ほかの語の番号を変えないためだけに残してあり、実行すると `HOST FUNCTION UNAVAILABLE !`（THROW -21）になります。

エラー: `-Daudio=false` の版の `REQUIRE-AUDIO` は `AUDIO UNAVAILABLE !`（THROW -275）、範囲外の数は `NUMBER ERROR !`、音のスレッドを持たないホストでは `HOST FUNCTION UNAVAILABLE !` です。`REQUIRE-GRAPHICS` と同じく、ライブラリの読み込みに失敗したときは加えたものを取り除き、`FORGET` や `MARKER` で消したあとは `REQUIRE-AUDIO` でもう一度読み込めます。

`examples/music.fs` は、短い曲を、標準の音、各機種の段階、いくつかの機種を混ぜた1つの `PLAY` で鳴らし、`SAMPLE` で作った効果音を鳴らします。`examples/fur-elise.fs` は、ベートーヴェンの「エリーゼのために」の主部、最初の中間部、主部の再現（1〜58小節）を、プログラムが自分で作る標本のピアノで、Paula の段階で鳴らします。`examples/fur-elise-simple.fs` は、主部だけを2つの声部の `PLAY2` で鳴らす短いプログラムです。`examples/pastoral.fs` は、ベートーヴェンの交響曲第6番「田園」第1楽章の提示部（1〜138小節）を、弦と管の波形を作って8声で鳴らします。

語の一覧：[`BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a42454550), [`FREE-SAMPLES`](../word-reference/WORD_REFERENCE.md#w-415544494f3a465245452d53414d504c4553), [`PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c4159), [`PLAY2`](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415932), [PLAYS](../word-reference/WORD_REFERENCE.md#w-415544494f3a504c415953), [`SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53414d504c45), [`SND-ADSR`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d41445352), [`SND-AMIGA-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d414d4947412d46494c544552),
[`SND-BEEP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d42454550), [`SND-CHIP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d43484950), [`SND-CHIPS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4348495053), [`SND-DEVICE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d444556494345), [`SND-DUTY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d44555459), [`SND-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d46494c544552), [`SND-FREE-SAMPLES`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d465245452d53414d504c4553), [`SND-GLOBAL`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d474c4f42414c),
[`SND-HOLD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d484f4c44), [`SND-INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d494e535452554d454e54), [`SND-LOAD-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4c4f41442d4d4f44), [`SND-LOAD-SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4c4f41442d53414d504c45), [`SND-LOOP-SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4c4f4f502d53414d504c45), [`SND-MOD-FILTER`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4d4f442d46494c544552), [`SND-MOD-PLAYING`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d4d4f442d504c4159494e47), [`SND-PLAY`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d504c4159),
[`SND-PLAY-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d504c41592d4d4f44), [`SND-PLAY-TONE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d504c41592d544f4e45), [`SND-PLAYING`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d504c4159494e47), [`SND-PLAYS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d504c415953), [`SND-RING`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d52494e47), [`SND-SAMPLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d53414d504c45), [`SND-SAMPLE-INSTRUMENT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d53414d504c452d494e535452554d454e54), [`SND-SFX`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d534658),
[`SND-SOUND`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d534f554e44), [`SND-STOP-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d53544f502d4d4f44), [`SND-STYLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d5354594c45), [`SND-SYNC`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d53594e43), [`SND-TONE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d544f4e45), [`SND-VOICE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d564f494345), [`SND-WAVE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d57415645), [`SND-WAVETABLE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d574156455441424c45),
[`STOP-MOD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a53544f502d4d4f44), [`VOICE-HOLD`](../word-reference/WORD_REFERENCE.md#w-415544494f3a564f4943452d484f4c44), [AUDIO](../word-reference/WORD_REFERENCE.md#w-464f5254483a415544494f), [`REQUIRE-AUDIO`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d415544494f), [`REQUIRE-GRAPHICS`](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d4752415048494353)

## Physical keys

物理キー、タスク制御、描画完了をTASK-WAIT-MANYで待つなどの複合待機は、[拡張機能の手引き](EXTENSION.ja.md)を参照してください。

語の一覧：[TASK-WAIT-MANY](../word-reference/WORD_REFERENCE.md#w-455854454e53494f4e3a5441534b2d574149542d4d414e59), [`KEY-EVENT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a4b45592d4556454e54), [`SC-A`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53432d41), [`SC-LSHIFT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53432d4c5348494654), [`SC-PRESS`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53432d5052455353), [`SC-RELEASE`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53432d52454c45415345), [`SC-RSHIFT`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a53432d525348494654), [`SCAN-INPUT?`](../word-reference/WORD_REFERENCE.md#w-47524150484943533a5343414e2d494e5055543f)

## PCMストリーム

`REQUIRE-AUDIO ALSO AUDIO`で、符号付き16bitリトルエンディアン、mono/stereoのチャンネル交互配置のPCMを使えます。MML・SFX・モジュールと混合します。入力は8000..192000Hz、容量は256..65536入力フレームの2の冪で、40ms..1秒に相当する範囲です。音声hostにつき1ストリームです。装置がなければ無音で消費し、`AUDIO?`で区別できます。

```forth
REQUIRE-AUDIO ALSO AUDIO
CREATE PCM-ZERO 16384 ALLOT
PCM-ZERO 16384 0 FILL
48000 2 4096 PCM-OPEN THROW CONSTANT PCM-ID
4096 1000 PCM-ID PCM-WAIT THROW .
PCM-ZERO 4096 PCM-ID PCM-WRITE THROW .
PCM-ID PCM-QUEUED THROW .
PCM-ID PCM-UNDERRUNS THROW .
: PCM-DRAIN  1 1000 PCM-ID PCM-STOP THROW 0= IF -528 THROW THEN ;
PCM-DRAIN
PCM-ID PCM-CLOSE THROW
```

この例はブロック全体の空きを待ち、無音のステレオ4096フレームをコピーし、残量とアンダーラン回数を読んでからengineで消費し、閉じます。連続送信では、PCM-WRITEの返すwrittenごとに元アドレスをwritten × channels × 2バイト進め、残りのフレーム数からwrittenを引きます。部分書込みは正常な動作です。空きがなければ、期限を指定したPCM-WAITで待ってから再試行してください。iorだけでなくflagも確認します。偽は期限切れであり、指定した量を書けるという意味ではありません。PCM-DRAINは期限切れで-528をTHROWし、PCM-IDを残すため、停止やcloseを再試行できます。PCM-CLOSEも再試行が必要な場合があり、成功するまでIDを捨てないでください。出力先は[音の出力装置](#音の出力装置)と同じで、混合・周波数変換後は48 kHz、符号付き16ビットのステレオです。

| 語 | スタック効果 | 意味 |
| --- | --- | --- |
| PCM-OPEN | hz channels capacity -- pcm ior | 開く。同一プロセス内で正のIDを割り当てる |
| PCM-WRITE | addr frames pcm -- written ior | 完全なフレーム単位でコピー。待機せず、満杯なら0,0 |
| PCM-QUEUED | pcm -- frames ior | engineが未消費の入力フレーム数。出力保持中の1フレームを含む |
| PCM-WAIT | frames ms pcm -- flag ior | 入力の空きを待つ。0msは照会、負数は無期限 |
| PCM-STOP | mode ms pcm -- flag ior | 0は破棄、1はengineで消費してから切り離す |
| PCM-CLOSE | pcm -- ior | 破棄と切離しを最大1000ms待つ。成功時だけIDを無効にする |
| PCM-UNDERRUNS | pcm -- u ior | 最初の出力後に空になった回数。飽和し、意図したdrain末尾は除外 |

この例は無音を渡します。1フレームは各チャンネルのサンプル1個ずつで、stereo s16LEなら4byteです。WRITEは受理した入力をコピーするため、呼出し後に元の領域を再利用できます。QUEUEDとdrainはengineの消費を表し、装置の再生位置ではありません。周波数変換はsample holdで、アンチエイリアス処理はありません。

engineは入力を均等にではなく、まとめて消費します。装置を開始するとき（最初の音の語）には、先行して送るバッファをすべて埋めます。macOSでは80 ms分、Windowsでは（20 msの無音の後の）60 ms分です。その後も、10 msのブロックをいくつかまとめて消費することがあります。キューがそれより浅いストリームは、WRITEがすべて受理されていても、途中で空になって無音が入り、アンダーランが数えられます。音を鳴らし始める前に約100 ms分の入力を書くか、100 msの無音から始め、その後も同じくらいの量をキューに保ってください。Windowsでの測定（20 msごとに20 ms分の入力を書くストリーム）では、何も入れずに始めたストリームは開始の直後にアンダーランが1回数えられ、50 ms分以上を入れて始めたストリームでは数えられませんでした。装置の開始時に80 ms分（macOSと同じ量）を消費していた以前のWindows版では、50 ms分では足りず、100 ms分で足りました。

WAIT/STOPの期限切れはfalse,0、中断はTHROW -28です。切離し前にdrainを取り消した場合は受理済み入力を保ち、書込みを続けられます。切離し要求後はSTOPの再試行で応答を確認できます。CLOSEは期限切れで-528、中断で-516を返し、closingのIDを保持するため再試行できます。停止要求中・closingへのWRITE/WAITは-534、不正IDは-521です。不正数値はTHROW -24、不正メモリはTHROW -9で、副作用の前に検査します。hostやscope復元の失敗はTHROW -265です。WAITには容量と同じフレーム数も指定できます。

内部語`SND-PCM-OPEN`・`SND-PCM-WRITE`・`SND-PCM-QUEUED`・`SND-PCM-WAIT`・`SND-PCM-STOP`・`SND-PCM-CLOSE`・`SND-PCM-UNDERRUNS`も同じ効果です。audio=falseですべて除外し、graphics/debug/extensionには依存しません。IDは開いたStateが所有し、同一プロセス内では再利用しません。イメージに実行中ストリームは保存しません。所有中の完全復元はbusy（-528）、LOAD-DICTIONARYの追記は対象のPCMを保持します。保存アプリはPCM未所有で起動します。追加した7個のBuiltinタグで画像ABIが変わるため、古いイメージはソースから保存し直してください。[実装と検証の記録](../development/PCM_PUBLIC_IMPLEMENTATION.ja.md)も参照してください。

独自の[Forth合成例](../../tests/audio/pcm-synth.fs)は、音声を起動せず4声の汎用音源を定義します。[PCM送出例](../../tests/audio/pcm-synth-play.fs)は部分書込みとclose再試行に対応します。リポジトリ直下で`sigma tests/audio/pcm-synth-play.fs -e "PS-DEMO-SETUP 96 FALSE PS-STREAM BYE"`を実行すると、約1秒分を合成して無音を渡します。TRUEを指定した場合だけ生成波形を出力します。特定チップのエミュレーションではありません。[仕様・測定・残件](../development/PCM_SYNTH_PROTOTYPE.ja.md)を参照してください。

[NES APUのForth例](../development/NES_APU_FORTH.ja.md)は、技術資料に基づくNTSCのpulse 2声・triangle・noiseと、envelope/length/sweep/linear counterを扱います。PCM生成中も予定された書込みのCPU時刻順を保ちます。Builtinは追加しません。CPU/PPUのバス競合・アナログフィルターは試作の対象外で、DMCは下記の拡張で扱います。`sigma tests/audio/nes-apu-play.fs -e "NA-DEMO-SETUP 16 FALSE NA-STREAM BYE"`は無音を渡し、TRUEを明示した場合だけ生成波形を渡します。読み込むだけでは再生しません。

[DMC拡張](../development/NES_DMC_FORTH.ja.md)ではForth例に5声目、専用サンプルメモリ、reader/buffer/IRQ/loopと直接DAC書込みを追加しました。DMAの待ちは0とするモデルで、CPU/PPUのバス競合は対象外です。5声と8kHz直接DACの負荷を別に測定し、読み込むだけでは再生しません。

[C64 SIDのForthモデル](../development/SID_FORTH.ja.md)は、3声の時刻指定レジスタ、TEST/SYNC/RING、ADSRと独自の整数フィルター近似を扱います。合成波形、実際の6581/8580のアナログ特性、ROM互換は対象外です。`sigma tests/audio/sid-play.fs -e "SI-DEMO-SETUP 16 FALSE SI-STREAM BYE"`は合成後に無音を送り、TRUEを明示すると生成音を送ります。読み込むだけでは再生しません。

[PaulaのForthレジスタモデル](../development/PAULA_FORTH.ja.md)は、4声ステレオの標本出力、DMA/手動DAT、IRQ mask、attachと時刻指定書込みを扱います。bus待ちを省いたモデルで、Agnusの競合・アナログfilter・ROM互換は含みません。`sigma tests/audio/paula-play.fs -e "PA-DEMO-MEMORY PA-DEMO-SETUP 16 FALSE PA-STREAM BYE"`は合成後にステレオ無音を送り、TRUEだけ生成音を送ります。読込みだけでは再生しません。Macでのステレオ実聴と中断の確認結果は、リンク先のモデル文書に記録しています。

[YM2149/STのForthモデル](../development/YM2149_FORTH.ja.md)は、既存ST-SOUND/SOUNDの非同期経路に、時刻指定・読取り・仮想I/OポートとST選択/dataのモデルを補います。点標本のPCMはnativeの内部step平均とは別です。nativeの固定音量0はPSG sourceを無音にし、envelope level1とcoupling filterの減衰は維持します。読込みだけでは再生しません。`sigma tests/audio/ym2149-play.fs -e "YM-DEMO-SETUP 16 FALSE YM-STREAM BYE"`は無音を送り、TRUEだけ生成音を送ります。実周辺機器やST/TOS完全互換は対象外で、Macでの実聴と中断の確認結果は、リンク先のモデル文書に記録しています。

語の一覧：[ADSR](../word-reference/WORD_REFERENCE.md#w-415544494f3a41445352), [`AUDIO?`](../word-reference/WORD_REFERENCE.md#w-415544494f3a415544494f3f), [PCM-CLOSE](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d434c4f5345), [PCM-OPEN](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d4f50454e), [PCM-QUEUED](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d515545554544), [PCM-STOP](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d53544f50), [PCM-UNDERRUNS](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d554e44455252554e53), [PCM-WAIT](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d57414954),
[PCM-WRITE](../word-reference/WORD_REFERENCE.md#w-415544494f3a50434d2d5752495445), [SFX](../word-reference/WORD_REFERENCE.md#w-415544494f3a534658), [`SND-PCM-CLOSE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d434c4f5345), [`SND-PCM-OPEN`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d4f50454e), [`SND-PCM-QUEUED`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d515545554544), [`SND-PCM-STOP`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d53544f50), [`SND-PCM-UNDERRUNS`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d554e44455252554e53), [`SND-PCM-WAIT`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d57414954),
[`SND-PCM-WRITE`](../word-reference/WORD_REFERENCE.md#w-415544494f3a534e442d50434d2d5752495445), [AUDIO](../word-reference/WORD_REFERENCE.md#w-464f5254483a415544494f), [REQUIRE-AUDIO](../word-reference/WORD_REFERENCE.md#w-53796e7461783a524551554952452d415544494f)

## 音源チップ

AUDIOの15個の `SND-CHIP-*` でYM2203とYM2608の合成ができます。`-Dymfm=false` または `-Daudio=false` のビルド（FORTH 2012プロファイルを含む）には、これらの語がありません。時刻は入力クロックの絶対tick、YM2203のPCMはモノラルS16LEで、音声デバイスとは独立です。以下の例は出力がバッファに収まります。大きな列は未処理イベントからRUNを再開しFIFOも取り出します。WRITE/READ/INPUTは4096フレームのFIFOにPCMを保持し、不足なら変更せず-528を返します。

音源はTHROW、ABORT、QUITを越えて残り、DESTROYかState終了で破棄されます。SAVEとSAVESYSは音源を保存しません。画像読込み後は音源を作り直し、保存されたハンドル変数を新しい番号で置き換えてください。

YM2608ではポート0/1に加え、2/3で上位アドレス/データを扱います。READのポート2は拡張ステータスを返し、IRQを更新します。レジスター0x29のビット7でFMの6チャンネルを有効にします。MEDでは24入力tickごとに内部標本を生成します。channels=2のS16LE（4バイト：左右のLE i16）か、channels=1のPARTS32（12バイト：FM左、FM右、SSGの生のLE i32）を選びます。ステレオ混合は各側でclip16((FM側 + SSG)/2)、除算は0方向への切り捨てです。それ以外の組合せは無効です。

8192バイトのリズムROMは利用者が用意し、プログラムでファイルをVMメモリーへ読み、`SND-CHIP-ROM ( addr u chip -- ior )`で渡します。ROMは同梱せず、読み込むまでは全バイト0です。ROMを渡すまで、リズム音源は無音です。リズムのキーオンの書込み（レジスター0x10）を無視するので、全バイト0のデータは復号されません。FM、SSG、ADPCMは通常どおり鳴ります。各音源は初期値0の256 KiBのADPCM-Bメモリーも持ち、ゲストがレジスター経由で書き込みます。RESETは両メモリーとモデル、形式を保持し、時刻と入力ピンを初期化します。STATEは副作用なしでポート0のステータスを読み、DEADLINEはタイマーの期限だけを返します。

```forth
REQUIRE-AUDIO ALSO AUDIO
CREATE EVENTS 0 , 0 , 0 , 8 ,  0 , 0 , 1 , 15 ,
CREATE PCM 96 ALLOT
SND-CHIP-YM2203 4000000 48000 1 SND-CHIP-S16LE SND-CHIP-CREATE THROW CONSTANT YM
48000 1 256 SND-PCM-OPEN THROW CONSTANT STREAM
EVENTS 2 4000 PCM 48 YM SND-CHIP-RUN THROW
DROP SWAP DROP PCM SWAP STREAM SND-PCM-WRITE THROW DROP
YM SND-CHIP-DESTROY THROW
1 1000 STREAM SND-PCM-STOP THROW DROP
STREAM SND-PCM-CLOSE THROW
```

SSGの外部入力は `SND-CHIP-INPUT` で設定します。lineは0がポートA、1がBで、作成とRESET直後の値は両方255です。入力設定のレジスター14・15の読取りだけに効き、出力設定ではラッチの値を読みます。同じtickのINPUT・WRITE・READは、タイマー、内部標本、PCMの処理後に呼出し順で効きます。音には影響しません。RUNのopcode 1は外部入力（portがline）、0はバス書込みです。

YM2203の`SND-CHIP-PARTS32`（2）は1フレーム16バイトで、FM、SSG A・B・Cの順にLE符号付き32ビット値を返します。ymfmの値をそのまま使い、音量調整や切り詰めはしません。時刻とフレーム数はS16LE（1）と同じで、容量とFIFOはどちらもフレーム単位です。RESETでも形式は保持します。混合とDC除去はプログラム側で行います。FMの3音とSSGの3音を最大の音量で鳴らした測定では、FMの値は-32768〜32767（ymfmが16ビットの範囲に制限します）、SSGの各値は0〜16382でした。SSGの値は負にならないので、直流分を含みます。

音源の中の標本は、作成とRESETの直後のtick 0から、YM2203では12 tickごと、YM2608では24 tickごとに作ります（ymfmのfidelityはMED）。同じtickでは、標本を作ってから書込みを行います。FMの計算は、tick 0からn×プリスケーラーtickごとに進みます。nはYM2203が12、YM2608が24です（既定のプリスケーラー6では、72 tickごとと144 tickごと）。プリスケーラー6、3、2のどれでも等間隔です。Timer Bの最初の期限は、実機の16分周が止まらずに回り続けることに合わせて、始動までにFMの計算が進んだ回数の下位4ビットの分だけ短くなります：期限 = 始動tick +（16×（256−Timer Bの値）−（回数 AND 15））×n×プリスケーラー。2回目からの周期と、Timer Aは変わりません。実機のRESET直後の位相を示す資料はなく、この位相は実機と照合していません。

`examples/ym2203.fs` は、FMの分散和音、SSGの分散和音、その両方を順に鳴らします。音源を1/50秒ずつ計算し、そのたびにPCMストリームへ渡します。`examples/ym2608.fs` は、YM2608で同じことをステレオで行います。FMを左、右、両側の順に鳴らし、SSGの音を鳴らし、最後にリズム音源を鳴らします。リズム音源は、利用者が用意したリズムROMが `emu/roms/ym2608/ym2608_adpcm_rom.bin` にあるときだけ鳴ります（このフォルダーはリポジトリに含まれません）。
