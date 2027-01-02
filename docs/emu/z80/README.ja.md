# Z80（Forthで書いたCPU）

NMOSのZ80です。全部の命令があります。前置きCB・ED・DD・FD・DD CB・FD CBの命令、非公式の命令、フラグのビット5と3、内部のレジスターWZ（MEMPTR）も入っています。Forthだけで書いてあり、Sigma本体には手を加えていません。ZX Spectrumのエミュレーターに使うCPUです。計画は[ZX_SPECTRUM_EMULATOR_PLAN.md](../../plans/ZX_SPECTRUM_EMULATOR_PLAN.md)です。

メモリーの読み書きの1回ごとに、命令の中での時刻（Tステート）があります。メモリーを使わないTステートにも、1つずつ時刻があります。このため機種の側で、その時にバスに出ている番地に応じて、待ち時間を足せます。ZX SpectrumのULAが起こす待ち（メモリーの競合）は、これで作ります。

## 使い方

リポジトリのルートから読み込みます。語は語彙`Z80`に入ります。メモリーは[6502](../6502/README.ja.md)と同じページの表（`emu/6502/bus.fs`）です。

```forth
INCLUDE emu/z80/z80.fs
ALSO Z80
$3E RAM C!  $2A RAM 1+ C!     \ 0番地に LD A,$2A
POWER-ON  CYCLES @ 1+ RUN     \ 1命令
R.A @ .                       \ 42
```

| 語 | 働き |
|---|---|
| `POWER-ON` `RESET` | 電源を入れる（AFとSPは$FFFF、ほかのレジスターは0）、リセットする（PC・I・R・IFF1・IFF2を0、IM 0） |
| `RUN ( cycle -- )` | `CYCLES`（Tステート）がこの値に届くまで、命令と割り込みを動かす。命令の途中では止まらない |
| `R.A` `R.F` `R.BC` `R.DE` `R.HL` `R.IX` `R.IY` `R.SP` `R.PC` `R.I` `R.IM` `R.WZ` | レジスター。対のレジスターは16ビットの値 |
| `R.AF'` `R.BC'` `R.DE'` `R.HL'` | 裏のレジスター |
| `AF@` `AF!` `R-REG` `R-REG!` | AFを1つの値として読み書きする。レジスターR |
| `IFF1` `IFF2` `HALTED` | 割り込みの許可。HALTの後で待っている間は`HALTED`が1 |
| `MAP-RAM` `MAP-ROM` `MAP-IO` `IO-READ-XT` `IO-WRITE-XT` | メモリーと、メモリーに置いたI/O。6502と同じ。`IO-CYCLE`はその読み書きの2つ目のTステート |
| `CONTEND-PAGES` | ページごとに1バイト、256バイト。0でないページでは`CONTEND-XT`が動く |
| `CONTEND-XT` | `( address -- )`。印を付けたページの番地がバスに出る時に動く。メモリーの読み書きの始めと、メモリーを使わない1Tステートごと。`CYCLES`にTステートを足してよい |
| `PORT-IN-XT` `PORT-OUT-XT` | INとOUTの語`( port -- byte )`と`( byte port -- )`。I/Oの読み書きの始めに、16ビットのポート番号で呼ぶ。待ち時間を`CYCLES`に足してよい。その後でCPUが4Tステートを足す |
| `INT-SET ( from until -- )` | INTの線を、Tステート`from`から`until`の直前まで有効にする |
| `NMI-SET ( cycle -- )` | このTステートで、またはその後の最初の命令の終わりでNMI |
| `BUS-BYTE` | IM 0とIM 2で割り込みを受けた時に、データバスから読む値。`POWER-ON`の後は255 |

### 割り込み

Fuseと同じく、CPUは命令の終わりごとにINTの線を見ます。線が有効な間に終わった命令の後で、割り込みに入ります。ただし、その命令がEIの時は入りません。IM 1は13Tステート、IM 2は19、NMIは11かかります。INTでスタックに積む前の7Tステートには、待ちを足しません。NMIは、まずPCから命令を読んで捨て（4Tステート、待ちあり）、次の1TステートはバスにIRを出します。RETNとRETIはIFF2をIFF1に写します。EIと違って、すぐ後に割り込みが来られます。FuseとMAMEと同じです。HALTの後、PCは次のバイトを指します。CPUは割り込みが来るまで、4Tステートごとにそこから命令を読むふりをして、Rを数えます。メモリーは読みません。

LD A,IとLD A,Rの直後に割り込みが来ると、その命令のフラグP/Vは0になります。NMOSのチップと同じです。

## 制限

- IM 0では、データバスにあるRSTだけを実行します（バスの値と$38のANDが飛び先）。ほかの値の時、`RUN`はエラー -4590 で止まります。
- HALTの間の読み込みは、メモリーに置いたI/Oに伝えません。

## 速さ

2026-12-10、i7-8700K（Linux）、`zig build -Doptimize=ReleaseFast -Dcpu=native`。3.5 MHzのCPUの20秒分を動かした時間が、20秒の何%かを示します。5回の中央値です。プログラムは試作と同じもので、1秒に50回の割り込みを加えました（`emu/z80/bench/mix.fs`）。待ち時間はありません。**画面と音の処理は入っていません。**

| 動かしたもの | i7-8700K（Linux） |
|---|---:|
| 計算、サブルーチン、ブロックの写し、割り込み（`mix`） | 9.9% |

読み書きごとの時刻と割り込みのない試作は、5.1%でした。CPUは、Sigmaのコード領域65,535 opのうち、約13,000 opを使います。

## 試験

```sh
sigma emu/z80/tests/run.fs                       # 割り込み、HALT、待ち時間、実行の繰り返し
python3 emu/z80/tests/public.py SIGMA FOLDER      # 下の公開データ
sigma emu/z80/tests/cpm.fs -e "S\" zexdoc.com\" CPM-RUN BYE"
sigma emu/z80/bench/mix.fs -e "ALSO Z80 20 MIX-TIME BYE"
```

- `public.py`は、[SingleStepTests/z80](https://github.com/SingleStepTests/z80)のデータ（MITライセンス、コミット`ebe1875`、このリポジトリには入れない。FOLDERは`v1`の1,604ファイル）を動かします。160万4千件の全部で、すべてのレジスター（WZ、SCFとCCFが使う内部のQ、EIの直後とLD A,Iの直後の状態を含む）、メモリー、すべてのTステートのバス（番地、データ、読み書きの種類。メモリーを使わないTステートも）が一致します。命令を読んだ後のリフレッシュの番地は、CPUがその読み込みの時に出すIとRを使います。このデータには、割り込みと、何もしないEDの命令は入っていません。
- `run.fs`：データにないものを、手で計算した61項目で確かめます。
- `cpm.fs`は、BDOSでだけ文字を出すCP/Mのプログラムを動かします。Frank D. Cringleのzexdocとzexall（GPL 2、このリポジトリには入れない）など。zexdocとzexallは、67項目すべてOKです。どちらも46,800,001,974 Tステート、i7-8700Kで約22分でした。
