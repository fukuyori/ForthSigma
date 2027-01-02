# 開発・実装資料

[総合目次](../README.ja.md) · [English](README.md)

実装ノート、機能別の変更内容と作業記録

[バージョン更新チェックリスト](../version-update-checklist.ja.md)

[全般](#group-0) · [サウンド](#group-1) · [Forth 互換性](#group-2) · [タスク制御](#group-3)

<a id="group-0"></a>

## 全般

- [非ブロッキングI/Oの実装・検証（639）](ASYNC_IO_IMPLEMENTATION.ja.md) · [English](ASYNC_IO_IMPLEMENTATION.md)
- [613 実装・検証の記録](CORE_EXTENSION_IMPLEMENTATION.ja.md) · [English](CORE_EXTENSION_IMPLEMENTATION.md)
- [652 実行制御の実装・検証](EXECUTION_CONTROL_IMPLEMENTATION.ja.md) · [English](EXECUTION_CONTROL_IMPLEMENTATION.md)
- [1078 ファイル入力待機の実装記録](FILE_INPUT_WAIT_IMPLEMENTATION.ja.md) · [English](FILE_INPUT_WAIT_IMPLEMENTATION.md)
- [646 ファイルシステム拡張の実装・検証記録](FILESYSTEM_IMPLEMENTATION.ja.md) · [English](FILESYSTEM_IMPLEMENTATION.md)
- [Unicode書記素境界640の実装・検証記録](GRAPHEME_IMPLEMENTATION.ja.md) · [English](GRAPHEME_IMPLEMENTATION.md)
- [ForthSigma 作業引き継ぎ](HANDOFF.ja.md) · [English](HANDOFF.md)
- [Zig implementation notes](IMPLEMENTATION.md)（英語）
- [Terminal SHOW output activity (tque698)](OUTPUT_ACTIVITY_FIX.md)（英語）
- [997 物理キーの実装・受け入れ記録](PHYSICAL_KEY_IMPLEMENTATION.ja.md) · [English](PHYSICAL_KEY_IMPLEMENTATION.md)
- [アルファ付きPNG保存（1309）](PNG_ALPHA_SAVE.ja.md) · [English](PNG_ALPHA_SAVE.md)
- [子プロセス管理の実装記録（643）](PROCESS_MANAGEMENT_IMPLEMENTATION.ja.md) · [English](PROCESS_MANAGEMENT_IMPLEMENTATION.md)
- [保存アプリ起動基盤：実装と検証](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.ja.md) · [English](SAVED_APPLICATION_STARTUP_IMPLEMENTATION.md)

<a id="group-1"></a>

## サウンド

- [Apple II／II+の内蔵スピーカーとMockingboardのForth音源（1179）](APPLE2_AUDIO_FORTH.ja.md) · [English](APPLE2_AUDIO_FORTH.md)
- [CHIP-8 / SUPER-CHIP / XO-CHIPの音源モデル（1164）](CHIP8_AUDIO_FORTH.ja.md) · [English](CHIP8_AUDIO_FORTH.md)
- [NES APUのForth試作（NTSC 4声、1134）](NES_APU_FORTH.ja.md) · [English](NES_APU_FORTH.md)
- [NES DMCと5声のForth試作（1135）](NES_DMC_FORTH.ja.md) · [English](NES_DMC_FORTH.md)
- [Paula のForthレジスタモデル（1137）](PAULA_FORTH.ja.md) · [English](PAULA_FORTH.md)
- [PCM03 音声ホストの停止・回収（1127）](PCM_HOST_LIFETIME_IMPLEMENTATION.ja.md) · [English](PCM_HOST_LIFETIME_IMPLEMENTATION.md)
- [PCM公開語の実装・Windows/Linux検証（1128 / 1129）](PCM_PUBLIC_IMPLEMENTATION.ja.md) · [English](PCM_PUBLIC_IMPLEMENTATION.md)
- [PCMストリーム：内部実装と検証（998 / 1125・1126）](PCM_STREAM_IMPLEMENTATION.ja.md) · [English](PCM_STREAM_IMPLEMENTATION.md)
- [Forth音源の試作と測定（999 / 1131）](PCM_SYNTH_PROTOTYPE.ja.md) · [English](PCM_SYNTH_PROTOTYPE.md)
- [C64 SID のForthモデル（1136、1141/1142）](SID_FORTH.ja.md) · [English](SID_FORTH.md)
- [SNES標準S-DSPのForth音源（1174）](SNES_DSP_AUDIO_FORTH.ja.md) · [English](SNES_DSP_AUDIO_FORTH.md)
- [Atari ST YM2149：既存対応の監査とForthモデル（1138）](YM2149_FORTH.ja.md) · [English](YM2149_FORTH.md)
- [ZX Spectrum48K/128KのForth音源（1169）](ZX_SPECTRUM_AUDIO_FORTH.ja.md) · [English](ZX_SPECTRUM_AUDIO_FORTH.md)

<a id="group-2"></a>

## Forth 互換性

- [P02 数値演算・数値入出力の実装記録](P02_IMPLEMENTATION.ja.md) · [English](P02_IMPLEMENTATION.md)
- [P03 メモリーとデータ配置の実装記録](P03_IMPLEMENTATION.ja.md) · [English](P03_IMPLEMENTATION.md)
- [P04 implementation and validation](P04_IMPLEMENTATION.md)（英語）
- [P05 implementation and validation](P05_IMPLEMENTATION.md)（英語）
- [P06 implementation and validation](P06_IMPLEMENTATION.md)（英語）
- [P07 implementation and validation](P07_IMPLEMENTATION.md)（英語）
- [P08 implementation and validation](P08_IMPLEMENTATION.md)（英語）
- [P09 diagnostics and development support](P09_IMPLEMENTATION.md)（英語）
- [P10 実施記録](P10_IMPLEMENTATION.ja.md) · [English](P10_IMPLEMENTATION.md)

<a id="group-3"></a>

## タスク制御

- [タスク1359：明示Snapshot内部APIの本番実装](TASK_CONTROL_IMPL_1359.ja.md) · [English](TASK_CONTROL_IMPL_1359.md)
- [タスク制御05-C 許可検査の実装（1360）](TASK_CONTROL_IMPL_1360.ja.md) · [English](TASK_CONTROL_IMPL_1360.md)
- [タスク1361：入力・結果の転送（レビュー修正）](TASK_CONTROL_IMPL_1361.ja.md) · [English](TASK_CONTROL_IMPL_1361.md)
- [タスク1362：1件の仕事のVM寿命](TASK_CONTROL_IMPL_1362.ja.md) · [English](TASK_CONTROL_IMPL_1362.md)
- [タスク1364：タスク台帳とハンドル](TASK_CONTROL_IMPL_1364.ja.md) · [English](TASK_CONTROL_IMPL_1364.md)
- [タスク1365：結果と診断の所有バッファ](TASK_CONTROL_IMPL_1365.ja.md) · [English](TASK_CONTROL_IMPL_1365.md)
- [タスク制御02-D：投入キューと完了領域（1366）](TASK_CONTROL_IMPL_1366.ja.md) · [English](TASK_CONTROL_IMPL_1366.md)
- [タスク制御02-E：状態の再現試験（1367）](TASK_CONTROL_IMPL_1367.ja.md) · [English](TASK_CONTROL_IMPL_1367.md)
- [タスク制御03-B（1369）実装記録](TASK_CONTROL_IMPL_1369.ja.md) · [English](TASK_CONTROL_IMPL_1369.md)
- [タスク1370：描画完了の共通Wake接続](TASK_CONTROL_IMPL_1370.ja.md) · [English](TASK_CONTROL_IMPL_1370.md)
- [タスク1371：タスク制御03-D スケジューリング](TASK_CONTROL_IMPL_1371.ja.md) · [English](TASK_CONTROL_IMPL_1371.md)
- [タスク制御03-E（1372）：待機の再現試験](TASK_CONTROL_IMPL_1372.ja.md) · [English](TASK_CONTROL_IMPL_1372.md)
- [タスク1373：タスク制御04-A 取消しの実装](TASK_CONTROL_IMPL_1373.ja.md) · [English](TASK_CONTROL_IMPL_1373.md)
- [タスク1374：終了時の回収（1375統合後）](TASK_CONTROL_IMPL_1374.ja.md) · [English](TASK_CONTROL_IMPL_1374.md)
- [タスク1375：停止不能時の扱いと1374の統合](TASK_CONTROL_IMPL_1375.ja.md) · [English](TASK_CONTROL_IMPL_1375.md)
- [タスク制御04-D（1376）：回収の再現試験](TASK_CONTROL_IMPL_1376.ja.md) · [English](TASK_CONTROL_IMPL_1376.md)
- [タスク制御06-C：公開語と文書の実装（1379）](TASK_CONTROL_IMPL_1379.ja.md) · [English](TASK_CONTROL_IMPL_1379.md)
- [タスク制御06-D：利用例と結合試験（1380）](TASK_CONTROL_IMPL_1380.ja.md) · [English](TASK_CONTROL_IMPL_1380.md)
- [タスク制御06-E：構成試験（1381）](TASK_CONTROL_IMPL_1381.ja.md) · [English](TASK_CONTROL_IMPL_1381.md)
- [タスク1382：Windows・Linux実機受け入れの準備](TASK_CONTROL_IMPL_1382.ja.md) · [English](TASK_CONTROL_IMPL_1382.md)
- [1383 タスク制御 06-G macOS 実機受入れの準備](TASK_CONTROL_IMPL_1383.ja.md) · [English](TASK_CONTROL_IMPL_1383.md)
- [タスク1384：W1の通常経路への影響を減らす改良](TASK_CONTROL_IMPL_1384.ja.md) · [English](TASK_CONTROL_IMPL_1384.md)
- [タスク1387：タスク制御03-F スケジュールの結合](TASK_CONTROL_IMPL_1387.ja.md) · [English](TASK_CONTROL_IMPL_1387.md)
- [tque 1390：単一VM A/A'/B 比較の準備](TASK_CONTROL_IMPL_1390.ja.md) · [English](TASK_CONTROL_IMPL_1390.md)
- [tque 1391・1392・1393：単一VM実行時間の本測定と判定](TASK_CONTROL_IMPL_1391.ja.md) · [English](TASK_CONTROL_IMPL_1391.md)
- [1394：タスクのネイティブ描画と資源の終了](TASK_CONTROL_IMPL_1394.ja.md) · [English](TASK_CONTROL_IMPL_1394.md)
- [tque 1396：待ち滞留の計測端点](TASK_CONTROL_IMPL_1396.ja.md) · [English](TASK_CONTROL_IMPL_1396.md)
- [tque 1397：Windowsでの追加題材の実機確認](TASK_CONTROL_IMPL_1397.ja.md) · [English](TASK_CONTROL_IMPL_1397.md)
- [tque 1398：Linuxでの追加題材の実機確認](TASK_CONTROL_IMPL_1398.ja.md) · [English](TASK_CONTROL_IMPL_1398.md)
- [tque 1399：macOSでの追加題材の実機確認](TASK_CONTROL_IMPL_1399.ja.md) · [English](TASK_CONTROL_IMPL_1399.md)
- [AC-28：タスク除外の検査（1400）](TASK_CONTROL_IMPL_1400.ja.md) · [English](TASK_CONTROL_IMPL_1400.md)
- [課題1401: 埋め込みテキストの再現性](TASK_CONTROL_IMPL_1401.ja.md) · [English](TASK_CONTROL_IMPL_1401.md)
- [tque 1402：単一VMの配置変種](TASK_CONTROL_IMPL_1402.ja.md) · [English](TASK_CONTROL_IMPL_1402.md)
- [tque 1403：Windows PDBによる単一VM配置検査](TASK_CONTROL_IMPL_1403.ja.md) · [English](TASK_CONTROL_IMPL_1403.md)
- [tque 1406：Linux X11描画のまとめ送り](TASK_CONTROL_IMPL_1406.ja.md) · [English](TASK_CONTROL_IMPL_1406.md)
- [tque 1407：Windowsのネイティブ描画の組の測り直し](TASK_CONTROL_IMPL_1407.ja.md) · [English](TASK_CONTROL_IMPL_1407.md)
- [tque 1408：TASK-SUBMIT の遅延測定](TASK_CONTROL_IMPL_1408.ja.md) · [English](TASK_CONTROL_IMPL_1408.md)
- [タスク1352：W1取消し経路の試作](TASK_CONTROL_PROTO_1352.ja.md) · [English](TASK_CONTROL_PROTO_1352.md)
- [タスク1353：最小隔離の試作・レビュー修正](TASK_CONTROL_PROTO_1353.ja.md) · [English](TASK_CONTROL_PROTO_1353.md)
- [1354：明示Snapshotの試作（レビュー修正）](TASK_CONTROL_PROTO_1354.ja.md) · [English](TASK_CONTROL_PROTO_1354.md)
- [タスク1355：W1の通常ビルド影響の比較](TASK_CONTROL_PROTO_1355.ja.md) · [English](TASK_CONTROL_PROTO_1355.md)
- [タスク1356：タスク制御01-C5 時間の測定](TASK_CONTROL_PROTO_1356.ja.md) · [English](TASK_CONTROL_PROTO_1356.md)
