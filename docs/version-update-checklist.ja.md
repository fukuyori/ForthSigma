# バージョン更新チェックリスト

[English](version-update-checklist.md) · 日本語 · [目次](README.ja.md)

製品バージョンの基準値はルートの `VERSION` ファイルです。`build.zig` はこの値を実行ファイルに埋め込み、起動時の表示（`FORTH/Sigma 版番号  MIT License`）に使います。`scripts/build-installer.ps1` はこの値を読み、Inno Setupの製品情報と出力名へ渡します。`scripts/build-zip.ps1` と `scripts/build-zip.sh` も、ZIPの名前にこの値を使います。配布物の版番号を別の値に変える引数はありません（実行ファイルの版番号と食い違わないようにするため）。

## 更新対象ファイル

- `VERSION`: 製品バージョンの基準値。
- `README.md`、`README.ja.md`: 起動時の表示とリリースタグの例。
- `docs/manual/USER_MANUAL.md`、`docs/manual/USER_MANUAL.ja.md`: 起動時の表示例と、ログの例の `start` の行（`"version"`）。
- `docs/manual/DEBUGGING.md`、`docs/manual/DEBUGGING.ja.md`: 起動時の表示例と、ログの例の `start` の行（`"version"`）。
- `src/core/debug_log.zig`: 先頭のコメントにあるログの例の `start` の行。
- `CHANGELOG.md`: その版の見出し（`## [版番号] - 日付`）と、末尾のリンク。
- `docs/plans/DEVELOPMENT_SCHEDULE.md`: 今回の版番号更新と変更内容の記録。
- `docs/development/HANDOFF.md`、`docs/development/HANDOFF.ja.md`: 現在の版番号と更新状況。過去の検証対象の版番号は保持する。

過去の変更履歴や実測値に付けた版番号は、その時点の記録として残す。`build.zig`、インストーラー、リリーススクリプトは `VERSION` を参照するため、固定の版番号を追加しない。

- `docs/measurements/SIZE_SPEED_MEASUREMENT.md`: 測定対象の版番号。過去の実測記録として保持し、バージョン更新時には書き換えない。
- `docs/measurements/2026-11-17-size-speed.json`: 上の測定の生データに記録した測定対象の版番号。過去の実測記録として保持し、バージョン更新時には書き換えない。
- `tests/scripts/debug-outputs/macos.json`、`tests/scripts/debug-outputs/windows.json`、`tests/scripts/debug-outputs/linux.json`: 各OSで記録したデバッグ機能の出力。起動時の表示とログの `start` の行に、記録したときの版番号が入っている。記録として保持し、バージョン更新時には書き換えない。記録し直すときは、3つを同じコミットのビルドで記録する。
- `tests/scripts/debug-outputs/README.md`、`tests/scripts/debug-outputs/README.ja.md`: 上の3つを記録したときのOSと版番号の表。記録し直したときだけ、表の版番号を合わせる。

- `docs/measurements/2026-11-20-size-speed.json`: 測定当時の版番号を含む履歴。過去の測定値なので、将来の版へ書き換えない。
- `docs/measurements/2026-11-20-snes-dsp-native.json`: SNES DSPの本体計算の測定で保存した`check-docs.py`の出力に、測定当時の版番号が入っている。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2026-11-22-macos-zip-acceptance.json`: macOS ZIP受け入れ時の版番号。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2026-11-22-linux-zip-acceptance.json`: Linux ZIP受け入れ時の版番号。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2026-11-22-apple2-audio-macos-acceptance.json`: Apple II音源のMac受け入れ時の版番号を含む測定記録。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2026-11-28-size-speed.json`: 0.13.0のサイズ・速度の測定で記録した測定対象の版番号。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2026-12-08-size-speed.json`: 0.14.0のサイズ・速度の測定。過去の測定記録なので、将来の版へ書き換えない。READMEの速さの表も、測り直した時だけ直す。
- `docs/measurements/2026-12-09-size-speed.json`: 0.15.0のサイズ・速度の測定。過去の測定記録なので、将来の版へ書き換えない。READMEの大きさと速さの表も、測り直した時だけ直す。
- `docs/measurements/2026-12-22-size-speed.json`: 0.15.7のサイズ・速度の測定。過去の測定記録なので、将来の版へ書き換えない。
- `docs/measurements/2027-01-02-size-speed.json`: 0.16.1のサイズ・速度の測定（READMEの大きさと速さの表はこの値）。過去の測定記録なので、将来の版へ書き換えない。READMEの表も、測り直した時だけ直す。
- `docs/manual/FORTH_STYLE.md`、`docs/manual/FORTH_STYLE.ja.md`: 速さの表を測った版番号。測り直した時だけ直す。
- `docs/emu/6502/README.md`、`docs/emu/6502/README.ja.md`: 速さを測った版番号。測り直した時だけ直す。
- `docs/measurements/EMULATOR_CPU_RESULTS.md`、`experiments/fusion/README.md`、`experiments/constant-literal/README.md`、`experiments/slow-words/README.md`、`docs/design/DECISIONS.md`: 測った版番号。過去の記録として保持し、書き換えない。
- `docs/emu/nes/README.md`、`docs/emu/nes/README.ja.md`: 速さを測った版番号。測り直した時だけ直す。
- `docs/plans/EMULATOR_CPU_PLAN.md`: 試作を測った版番号と、`EXECUTE`を比べた版番号。過去の記録なので、将来の版へ書き換えない。
- `docs/design/LOGO_TURTLE_STUDY.md`、`docs/plans/MEMORY_AND_GRAPHICS_PLAN.md`、`docs/validation/TASK_CONTROL_CONFIG_MATRIX.md`、`docs/measurements/VM_MEMORY_ACCESS_INVESTIGATION.md`、`docs/measurements/VM_STACK_CHECK_INVESTIGATION.md`: 2026-12-31に動作や生成コードを確かめた版番号。過去の記録なので、将来の版へ書き換えない。
- `docs/development/IMPLEMENTATION.md`、`src/fma/README.md`: 書いてある 0.16.0 は Zig の版番号。Sigma の版番号ではないので、書き換えない。

## リリース時

- [ ] `VERSION` の値を公開する版番号へ更新する。
- [ ] `python scripts/check-docs.py` を実行し、`findings: 0` を確かめる。前のタグの後に加えた組み込み語（HELP と互換性の一覧）とオプション（利用者マニュアルと変更履歴）、すべての組み込み語（利用者マニュアルの本文と「登録済みワード一覧」）、英語版と日本語版の構成、版番号を書いている箇所を、ソースと照合する。
- [ ] 利用者マニュアルの「登録済みワード一覧」の語数を、`sigma -e "WORDS BYE"` が示す語の数と合わせる。「未実装の機能」に、実装した語が残っていないことを確かめる。
- [ ] 機能を除くビルドのオプション（`-Ddebug=false` など）の説明、試験のファイルの一覧、表の行の名前のように、仲間を列挙している文を検索して読み直す（スクリプトは見ない）。除いた版の説明は、その版をビルドして実行で確かめる。
- [ ] 公開する版番号とタグ名を決める。タグ作成・pushは別途明示された場合だけ行う。
- [ ] `scripts/build-installer.ps1` で作ったインストーラー名と製品情報を確認する。
- [ ] Windowsの全部入り版のZIPとインストーラーに `SDL3.dll` と `SDL3-LICENSE.txt` があり、FORTH 2012版にはないことを確認する。SDLの版を変える時は、`scripts/install-gamepad-runtime.ps1` の版とSHA256、`THIRD_PARTY_NOTICES.md` を直す。
- [ ] 署名付き配布物を作る場合は `CODESIGN_CERT` を確認し、`scripts/build-installer.ps1 -Sign` を使う。署名にはタイムスタンプが付く（既定のサーバーは `http://timestamp.digicert.com`、`CODESIGN_TIMESTAMP_URL` で変更できる）。署名した実行ファイルの `Get-AuthenticodeSignature` で `TimeStamperCertificate` があることを確かめる。
- [ ] 公開前にREADME、変更履歴、互換性情報に版固有の変更があれば反映する。
- [ ] `v` に `VERSION` の値を付けたタグ（例: `v0.1.0`）を作ってプッシュする。タグのプッシュで GitHub Actions の Release が動く。手動起動（Actions > Release > Run workflow）もでき、各OSのZIPは実行の成果物（artifact）から取る。タグで起動したときは、タグと `VERSION` が違うとビルドは失敗する。
- [ ] VERSIONと一致するタグの全ジョブ成功後、CIがGitHub Releaseを作り、Linux x86_64向けの2つのZIP（全部入りとFORTH 2012プロファイル）、amd64の2つのDebianパッケージ（`sigma_版番号_amd64.deb` と `sigma-forth2012_版番号_amd64.deb`）とSHA256ファイルを公開する。ほかの対象向けZIPとarm64のDebianパッケージはActionsのartifactに残る。Windows版2つ（`sigma-版番号-windows-x86_64.zip` と `sigma-版番号-windows-x86_64-forth2012.zip`）は、`scripts/build-zip.ps1 -Sign` で作った署名付きZIPを添付する（CIの成果物のWindows版は署名なし）。`build-zip.ps1` は `VERSION` の値から名前を作る。
- [ ] macOS では、先に `scripts/build-release.sh` でビルドし（ZIP と PKG の両方がこのビルドを使う）、`scripts/sign-and-notarize-macos.sh` で、署名と公証を済ませた arm64 の PKG（`dist/pkg/sigma-版番号-macos-arm64.pkg`）を作り、リリースに加える。このスクリプトも `VERSION` の値を使い、`--version` で上書きできる。最後に Gatekeeper の確認（`spctl`）で `Notarized Developer ID` と出ることを確かめる。
- [ ] Linux の Debian パッケージは CI が `scripts/build-deb.sh` で作る。手元で作る場合も同じスクリプトを使う（`dist/deb/sigma_版番号_アーキテクチャ.deb` と `dist/deb/sigma-forth2012_版番号_アーキテクチャ.deb`）。このスクリプトも `VERSION` の値を使い、パッケージの中のコマンドが示す版番号が `VERSION` と違うと失敗する。
- [ ] 更新後のソースと生成物の版番号が一致することを確認する（引数なしで起動したときの1行目を含む）。

## バージョン情報を新しいファイルへ追加した場合

- [ ] 本チェックリストを更新し、追加した固定バージョン箇所を列挙する。
- [ ] `VERSION`、`README.md`、`installer/sigma.iss`、リリースビルドスクリプトとの値の受け渡しを確認する。
