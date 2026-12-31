# VM の速度見直し前の基準測定

測定日：2026-11-29。対象は tque #1497、親は #1491。
HEAD は `7c26dcf8ee47320fa4a5da0ab1f669b93b441ae6`。
測定の前に `git status -sb` で作業ツリーがこのコミットのままであることを確かめた（Claude）。

## 測定の成立範囲

Windows の Sigma 18 カーネルと Arduboy 3 回、プロファイル 1 回を測定した。
最初の測定（codex、3千万回）では、sandbox の制限で WSL が起動できず（`Wsl/Service/CreateInstance/E_ACCESSDENIED`）、分離ビルドも失敗した（`manifest_create AccessDenied`）。
この2つは、続けて Claude が sandbox の外で行った（「基準の確定」の節）。gforth のソースは読んでいない。

## 基準の確定（2026-11-29、Claude が追加）

HEAD `7c26dcf` のソースから次のコマンドでビルドした実行ファイルは、測定に使った `.work/arduboy/fast/bin/sigma.exe` と SHA256 が一致した（`a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f`）。したがって、この文書の値は HEAD のソースの基準として扱う。

```powershell
zig build -Doptimize=fast --prefix .work/vm-speed/fast
```

Windows の CPU 時間は 15.625 ms 刻みなので、3千万回では差の小さい比較に向かない（変数の測定で1刻みが約7%）。そのため、Sigma は1億5千万回で測り直した。以後の比較は、この1億5千万回の値を基準にする。

```powershell
python scripts/benchmark-runtime.py --sigma "sigma=D:\home\source\zig\forthz\.work\vm-speed\fast\bin\sigma.exe" --iterations 150000000 --rounds 7 --output .work/vm-speed/sigma-baseline-150m.json
```

gforth 1.0.2 と gforth-fast 1.0.2 は、WSL（Ubuntu）で3千万回、7回で測った。Linux の子プロセスの CPU 時間で測るので、Windows との環境の差は残る。比べる目安としてだけ使う。18 カーネルはすべて gforth でも動き、チェックサムは全回一致した。

```powershell
wsl -e bash -lc 'cd /mnt/d/home/source/zig/forthz && python3 scripts/benchmark-runtime.py --gforth gforth=gforth --gforth gforth-fast=gforth-fast --iterations 30000000 --rounds 7 --output .work/vm-speed/gforth-baseline.json'
```

ns/回は外側の回数で割った値である（Sigma は1億5千万回、gforth は3千万回）。

| カーネル | Sigma 最小 ms | Sigma 中央 ms | Sigma 中央 ns/回 | gforth 中央 ns/回 | gforth-fast 中央 ns/回 | Sigma / gforth-fast |
|---|---:|---:|---:|---:|---:|---:|
| arithmetic | 1546.9 | 1562.5 | 10.42 | 2.34 | 0.98 | 10.6 |
| stacks | 1921.9 | 1953.1 | 13.02 | 3.56 | 0.84 | 15.4 |
| calls | 2234.4 | 2250.0 | 15.00 | 7.53 | 4.34 | 3.5 |
| variables | 1234.4 | 1250.0 | 8.33 | 1.78 | 0.55 | 15.1 |
| loops | 1109.4 | 1125.0 | 7.50 | 2.01 | 0.46 | 16.4 |
| plus-loop | 625.0 | 656.2 | 4.38 | 1.31 | 0.28 | 15.9 |
| extended | 1828.1 | 1859.4 | 12.40 | 3.50 | 0.97 | 12.8 |
| float | 2109.4 | 2140.6 | 14.27 | 4.66 | 4.64 | 3.1 |
| empty-loop | 171.9 | 171.9 | 1.15 | 1.19 | 0.31 | 3.6 |
| execute | 1062.5 | 1078.1 | 7.19 | 2.35 | 2.13 | 3.4 |
| value-fetch | 1078.1 | 1125.0 | 7.50 | 1.84 | 0.45 | 16.7 |
| value-to | 1031.2 | 1031.2 | 6.88 | 1.78 | 0.49 | 14.0 |
| value-plus-to | 1187.5 | 1187.5 | 7.92 | 1.77 | 0.55 | 14.5 |
| locals-read | 4500.0 | 4640.6 | 30.94 | 4.18 | 1.29 | 24.0 |
| locals-uninitialized | 5296.9 | 5328.1 | 35.52 | 5.81 | 1.74 | 20.4 |
| variable-traffic | 2531.2 | 2640.6 | 17.60 | 3.50 | 0.91 | 19.4 |
| constant-literal | 953.1 | 968.8 | 6.46 | 1.37 | 0.38 | 17.0 |
| emulator-like | 21078.1 | 21203.1 | 141.35 | 33.30 | 6.14 | 23.0 |

読み取れること：
- 空のループ（DO LOOP だけ）は gforth と同じ程度（1.15 ns と 1.19 ns）だが、ループの中で命令を実行すると差が開く。1命令ごとの費用が大きいと考えられる（※推測）。
- 局所変数（24倍、20倍）、変数の出し入れ（19倍）、エミュレーターに近い形（23倍）が、gforth-fast との差が最も大きい。
- calls、float、execute は差が小さい（3〜3.5倍）。

以下の「VM の結果」の節は、最初の3千万回の測定の記録として残す。

## 実行環境

- CPU：AMD Ryzen 7 7700 8-Core Processor
- OS：Windows-11-10.0.26300-SP0
- Python：3.14.3
- Zig：0.17.1
- バイナリ：`.work/arduboy/fast/bin/sigma.exe`
- SHA256：`a341ee9e6b1a979c487d3dfe4eb7d4cc1ac0dc1850189fb84eae702dfe552e8f`
- 記録されたビルド設定：`-Doptimize=fast`。その他のオプションの実際の指定は、確認できない（記録が残っていない）。
- `build.zig` は `standardOptimizeOption` を使用し、fast/small の既定は strip 有効である。
- CPU 固定なし。実際のアフィニティは JSON に保存した。

CPU はレジストリ、OS は Python の platform から取得した。CIM による取得はアクセス拒否だった。
`src/` と `zig-out/` は変更していない。新規ビルドの出力先・キャッシュ先は `.work/vm-speed/` 内に指定した。

## カーネルと測り方

従来の arithmetic、stacks、calls、variables、loops、plus-loop、extended、float の定義は維持した。
VALUE 読み出し、TO、+TO、入力局所変数の読み出し、`|` の後の局所変数、変数の @ / ! / +!、定数とリテラル、EXECUTE、空ループ、変数処理の多い模擬処理を追加した。
`+TO` は標準語ではなく、依頼に含まれた拡張語である。ほかの追加カーネルは共通の Forth 構文で記述したが、gforth での実行確認は残っている。
`|` の後の局所変数は、読み出す前に TO で設定する。初期値には依存しない。
模擬処理は独立した 4 変数、4 回の内側 DO ループ、CASE を使う。実際のエミュレーターの処理や動作全体を再現する測定ではない。

各カーネルは外側 30,000,000 回、予備実行 1 回、記録 7 回とした。
最終系列では Sigma の測定後に Arduboy を順に実行し、両測定を重ねなかった。
各回は新しい子プロセスで実行する。コンパイル後の READY から DONE までの子プロセス CPU 時間を使い、起動・コンパイルを除外する。境界の入出力は含む。
同じカーネルのチェックサムが全回一致することをスクリプトで検査した。
別途、18 カーネルを各 10 回実行し、終了コード 0 と、チェックサムを表示した後の DEPTH 0 を確認した。
単一エンジンでも測定できるようにした。JSON は LF で保存する。

最初の 3,000,000 回では短い標本の CPU 時間が 0 となり中断したため、30,000,000 回に増やした。
Windows の値には 15.625 ms 刻みが見られる。とくに空ループの小さい値や数刻みの差を高精度の差として扱わない。
最小値・中央値は記録 7 回から算出した。安定性の保証や、一般のアプリケーション全体の速度差ではない。
ns/回は CPU 時間を外側の回数で割った値で、個々の Forth 語の時間ではない。
plus-loop は従来の定義のまま 2 +LOOP なので、本体は外側指定回数の半分だけ実行する。

## VM の結果

時間は ms、ns/回は外側の指定回数で正規化した。gforth の未測定欄は時間・ns/回の両方が未取得である。

| カーネル | Sigma 最小 ms | Sigma 中央 ms | Sigma 最小 ns/回 | Sigma 中央 ns/回 | gforth 時間・ns/回 | gforth-fast 時間・ns/回 |
|---|---:|---:|---:|---:|---|---|
| arithmetic | 312.500 | 312.500 | 10.417 | 10.417 | 未測定 | 未測定 |
| stacks | 390.625 | 390.625 | 13.021 | 13.021 | 未測定 | 未測定 |
| calls | 437.500 | 453.125 | 14.583 | 15.104 | 未測定 | 未測定 |
| variables | 234.375 | 250.000 | 7.812 | 8.333 | 未測定 | 未測定 |
| loops | 218.750 | 218.750 | 7.292 | 7.292 | 未測定 | 未測定 |
| plus-loop | 125.000 | 125.000 | 4.167 | 4.167 | 未測定 | 未測定 |
| extended | 359.375 | 375.000 | 11.979 | 12.500 | 未測定 | 未測定 |
| float | 187.500 | 187.500 | 6.250 | 6.250 | 未測定 | 未測定 |
| empty-loop | 31.250 | 31.250 | 1.042 | 1.042 | 未測定 | 未測定 |
| execute | 218.750 | 218.750 | 7.292 | 7.292 | 未測定 | 未測定 |
| value-fetch | 218.750 | 234.375 | 7.292 | 7.812 | 未測定 | 未測定 |
| value-to | 203.125 | 218.750 | 6.771 | 7.292 | 未測定 | 未測定 |
| value-plus-to | 234.375 | 250.000 | 7.812 | 8.333 | 未測定 | 未測定 |
| locals-read | 921.875 | 968.750 | 30.729 | 32.292 | 未測定 | 未測定 |
| locals-uninitialized | 1062.500 | 1078.125 | 35.417 | 35.938 | 未測定 | 未測定 |
| variable-traffic | 515.625 | 531.250 | 17.188 | 17.708 | 未測定 | 未測定 |
| constant-literal | 187.500 | 187.500 | 6.250 | 6.250 | 未測定 | 未測定 |
| emulator-like | 4171.875 | 4234.375 | 139.062 | 141.146 | 未測定 | 未測定 |

生の 7 標本、最大値、経過時間、プロセス全体の CPU 時間とチェックサムは `.work/vm-speed/sigma-baseline.json` に保存した。

## Arduboy の結果

`speed.fs` は 1943.hex をロードし、160,000 サイクルを要求する。
表示された実行サイクル数は各回 160,001、PC は 13,349 だった。
時間は speed.fs 内の UTIME 差であり、VM 小測定の子プロセス CPU 時間とは区別する。

| 回 | cycles | us | c/s | PC |
|---|---:|---:|---:|---:|
| 1 | 160001 | 5320701 | 30071 | 13349 |
| 2 | 160001 | 5310649 | 30128 | 13349 |
| 3 | 160001 | 5309605 | 30134 | 13349 |

プロファイルは別の 1 実行で取得した。SELF 操作数順の上位 30 語を `.work/vm-speed/arduboy-profile-baseline.txt`、全出力を `.work/vm-speed/arduboy-profile-full.txt` に保存した。
PROFILE: 2453055947 OPERATIONS。

プロファイルの操作数は CPU 時間の割合ではない。プロファイル実行の速度を上の通常実行の基準には混ぜない。

## 親タスクにあった過去の varbench.fs

以下は #1491 のメモにある 2026-11-29 の既存値であり、今回の再実行結果ではない。
各 3,000,000 回・3 回、単位 ms。入力ファイル・測定方式・バイナリの照合は今回していないため、今回の 30,000,000 回の表とは直接比較しない。

| エンジン | 何もしない | 変数 | 局所変数 | VALUE | スタック |
|---|---:|---:|---:|---:|---:|
| Sigma fast | 51–55 | 150–163 | 140–149 | 137–146 | 74–80 |
| gforth 1.0.2 | 8.9–10.2 | 28.5–31.9 | 18.8–20.8 | 23.9–26.5 | 17.4–18.4 |
| gforth-fast 1.0.2 | 6.9–7.0 | 8.1 | 7.6 | 7.7 | 7.6–8.2 |

## 実行コマンドと再測定

作業ディレクトリは `D:\home\source\zig\forthz`。Windows のエンジンには絶対パスを渡した。

```powershell
python scripts/benchmark-runtime.py --sigma sigma=D:\home\source\zig\forthz\.work\arduboy\fast\bin\sigma.exe --iterations 30000000 --rounds 7 --output .work/vm-speed/sigma-baseline.json
```

次を通常実行として 3 回実行した。

```powershell
.work/arduboy/fast/bin/sigma.exe .work/arduboy/smoke/speed.fs
```

次を別に 1 回実行した。標準出力と標準エラーの両方を保存した。

```powershell
.work/arduboy/fast/bin/sigma.exe --profile .work/arduboy/smoke/speed.fs
```

バイナリのハッシュ確認。

```powershell
Get-FileHash .work/arduboy/fast/bin/sigma.exe -Algorithm SHA256
```

codex の sandbox では、分離ビルドとして次を試したが、`manifest_create AccessDenied` で失敗した（sandbox の外では成功した。「基準の確定」の節）。出力先・キャッシュ先を絶対パスにしても同じ結果だった。
Zig 0.17.1 のこのリポジトリでは、ReleaseFast の指定は `fast` を使う。

```powershell
zig build -Doptimize=fast --prefix .work/vm-speed/fast --cache-dir .work/vm-speed/zig-cache --global-cache-dir .work/vm-speed/zig-global-cache
```

WSL の確認に試したコマンド。WSL 自体が起動できなかった。

```powershell
wsl -e bash -lc 'gforth --version; gforth-fast --version; python3 --version; uname -a'
```

WSL での比較のコマンドは次のとおり（「基準の確定」の節で実行した）。

```powershell
wsl -e bash -lc 'cd /mnt/d/home/source/zig/forthz && python3 scripts/benchmark-runtime.py --gforth gforth=gforth --gforth gforth-fast=gforth-fast --iterations 30000000 --rounds 7 --output .work/vm-speed/gforth-baseline.json'
```

再測定では HEAD とソースの状態、ビルド設定、バイナリの SHA256 をそろえ、通常の小測定と Arduboy を順番に実行する。
分離ビルドに成功した場合は、Sigma の実行ファイルを `.work/vm-speed/fast/bin/sigma.exe` に置き換えて記録する。
今回の失敗内容は `.work/vm-speed/blocked-commands.txt`、短い動作確認は `.work/vm-speed/kernel-smoke.json`、環境情報は `.work/vm-speed/environment.json` に保存した。
