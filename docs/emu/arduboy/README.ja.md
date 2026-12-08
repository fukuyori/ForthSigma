# Sigma の Arduboy エミュレーター

Forth で書いた Arduboy のエミュレーターです。普通の Arduboy のゲームと
Arduboy FX のゲームを、窓と音を付けて遊べます。セーブもできます。
ゲームは入っていません。

**多くのゲームは実機より遅く動き**、その間は音が途切れます。
「[速さ](#速さ)」を見てください。

## 遊び方

全部入りの ZIP と Windows の全部入りインストーラーには、このエミュレーターが入っています
（`include/emu`）。macOS のパッケージ（`.pkg`）には入っていません。
`sigma` に `PATH` が通っていれば、どのフォルダーからでも遊べます。

```sh
sigma emu/arduboy/arduboy.fs path/to/game.hex
```

ソースから使う時は、先に速い Sigma を作ります。Zig 0.17.1 が要ります
（[全体の README](https://github.com/fukuyori/ForthSigma/blob/main/README.ja.md) を見てください）。
ただの `zig build` で作ると、ずっと遅くなります。この後の命令はこの形で書いてあります。
リリースの Sigma では、`zig-out/bin/sigma` を `sigma` に読み替えてください。

```sh
zig build -Doptimize=fast
zig-out/bin/sigma emu/arduboy/arduboy.fs path/to/game.hex
```

リポジトリの一番上のフォルダーで実行します。Windows では `zig-out\bin\sigma.exe` です。
0.13.1 以前の Sigma では動きません（新しい ZIP のワードを使うため）。
ゲームのファイルを1つ渡します。`.hex`、`.arduboy`、`.zip` を使えます。
`.arduboy` と ZIP は、広げずにそのまま渡せます。

| キー | 動作 |
|---|---|
| 矢印 | 方向ボタン |
| Z | A ボタン |
| X | B ボタン |
| F5 | ゲームをリセット |
| Esc、または窓を閉じる | セーブして終わる |

### 単独の実行ファイルを作る

```sh
zig-out/bin/sigma emu/arduboy/build-app.fs
```

今のフォルダーの下に `.work/arduboy/app/arduboy`（Windows では `arduboy.exe`）ができます。この1つの
ファイルだけをどこへでも写せます。Sigma もソースも要りません。
`arduboy game.arduboy` のように使います。

## セーブ

ゲームの隣に、ゲームの名前で作ります。`game.hex`、`game.arduboy`、`game.zip` なら、
次の名前です。

| ファイル | 中身 |
|---|---|
| `game.eep` | ゲームが Arduboy 本体に保存したもの（EEPROM、1024バイト） |
| `game.fxs` | FX のゲームが FX のメモリーに保存したもの |

- Esc か窓を閉じて終わった時に書きます。ゲームが何も変えていなければ書きません。
  F5 では書きません。
- エラーで止まった時は、最後のデータを保存せず、警告を出します。前のセーブは残ります。
- 決まった場所や場面でだけセーブするゲームもあります。初めからになる時は、
  そのゲームのセーブの仕方を見てください。
- ゲームの名前や場所を変える時は、セーブも同じように変えてください。
- 同じフォルダーの同じ名前のゲーム（`game.hex` と `game.zip` など）は、同じセーブを使います。
- 同じゲームを同時に2つ動かさないでください。

保存の途中で止まると、`.tmp` か `.bak` で終わるファイルが残ることがあります。
片付けるまで、そのゲームは始まりません。エミュレーターを終わらせてから、次のようにします。

1. `.tmp` と `.bak` のファイルを別のフォルダーへ移します。消さないでください。
2. セーブ（`game.eep` か `game.fxs`）がなくなっていたら、`.bak` のファイルを、
   その名前でゲームの隣へ写します。1つ前の完全なセーブです。

`.tmp` には新しいデータが入っていることがありますが、書きかけのこともあります。

## FX のゲーム

FX のデータが入った `.arduboy` と ZIP は、そのまま動きます。この時、ZIP の隣に置いた
データは使いません。

`.hex` の時は、同じフォルダーにデータを置きます。次の順に探し、最初に見つけたものを使います。

1. `game.bin`
2. `game-fx.bin`
3. `fxdata.bin`。`fxsave.bin` もあれば、最初のセーブとして読みます

`fxdata.bin` にはゲームの名前が付かないので、ゲームごとにフォルダーを分けてください。
データのファイルは読むだけで、書き換えません。

## ZIP の中のゲームの選び方

`info.json` にプログラムの一覧があれば、Arduboy 用か Arduboy FX 用の最初のものを使います。
Arduboy Mini 用には対応していません。一覧がなければ、ZIP の中の `.hex` は
1つだけでなければなりません。

## 速さ

実機を100%とした値です。ゲームによって大きく違います。

| パソコン | ゲーム | 速さ |
|---|---|---|
| Core i7-8700K、Linux | 普通のゲーム20本、窓なし | 22〜106% |
| Core i7-8700K、Linux | 1943 と Bangi、窓と音あり | 66%、83% |
| Core i7-8700K、Linux | FX のゲーム2本、窓なし | 20%、24% |
| Ryzen 7 7700、Windows | 1943 と Bangi、窓なし | 129%、145% |
| Apple M5、macOS | 1943、窓なし | 176% |

遊んでいる間に、よく使う命令の並びを Forth の語に変えて速くします。設定は要りません。

間に合わないゲームは、場面を飛ばさずにゆっくり動きます。十分に速いゲームは、
実機の速さに合わせます。

## 設定

設定ファイルはありません。ゲームを始める前に Forth で指定します。

```sh
zig-out/bin/sigma emu/arduboy/arduboy.fs -e 'ALSO ARDUBOY 6 AB-SCALE ! TRUE AB-MUTE ! CHAR a 4 AB-KEY! S" path/to/game.hex" AB-PLAY BYE'
```

| ワード | 意味 |
|---|---|
| `AB-SCALE` | 窓の大きさ。128×64 の1〜16倍で、最初は4。窓はマウスでも広げられます |
| `AB-MUTE` | `TRUE` で音を出しません |
| `AB-KEY!` ( key button -- ) | ボタンのキーを変えます。0 上、1 下、2 左、3 右、4 A、5 B |

## できないこと

- LED は表示しません。
- ゲームパッド、USB の接続、ゲームの途中の状態の保存には対応していません。
- まだまねていない部品の機能を使うゲームは、`ARDUBOY error` で始まる文を出して止まります。
  ゲームのファイルが壊れているという意味ではありません。

普通のゲームは Linux と Windows で動かしました。FX のゲーム5本と、そのほかの
`.arduboy` 2本は、窓なしでゲームの中の30秒を動かし、結果が Linux と Windows で
同じでした。そのうち `.arduboy` の FX のゲーム1本は Windows と Linux で、
HEX の FX のゲーム1本は Linux で、画面・キー・音も確かめました。セーブした内容は、次の起動で読まれました。
Mac での画面・キー・音は、確かめていません。

## 詳しい資料

- [仕様書](https://github.com/fukuyori/ForthSigma/blob/main/docs/emu/arduboy/SPECIFICATION.md)と、`docs/emu/arduboy/` の記録
- [参照元と通知](CREDITS.md)、[参照した Rust 版のライセンス](../../../emu/arduboy/LICENSE-MIT-RUST.txt)
