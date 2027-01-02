# 設計書

[総合目次](../README.ja.md) · [English](README.md)

機能別の設計、採用理由、インターフェース、制約

[全般](#group-0) · [サウンド](#group-1) · [Forth 互換性](#group-2) · [タスク制御](#group-3) · [仮想マシン](#group-4)

<a id="group-0"></a>

## 全般

- [本体の機能拡張：共通の取り決め（段階0）](ASYNC_COMMON_RULES.ja.md) · [English](ASYNC_COMMON_RULES.md)
- [非ブロッキングI/Oの詳細設計（639 / 1093）](ASYNC_IO_DESIGN.ja.md) · [English](ASYNC_IO_DESIGN.md)
- [613 詳細設計の判断記録](CORE_EXTENSION_DESIGN_DECISIONS.ja.md) · [English](CORE_EXTENSION_DESIGN_DECISIONS.md)
- [613 本体機能拡張の詳細設計](CORE_EXTENSION_DETAILED_DESIGN.ja.md) · [English](CORE_EXTENSION_DETAILED_DESIGN.md)
- [FORTH/Σ移植の決定事項と保留事項](DECISIONS.ja.md) · [English](DECISIONS.md)
- [638 イベントキューの詳細設計](EVENT_QUEUE_DESIGN.ja.md) · [English](EVENT_QUEUE_DESIGN.md)
- [652 実行制御の詳細設計](EXECUTION_CONTROL_DESIGN.ja.md) · [English](EXECUTION_CONTROL_DESIGN.md)
- [1056 語群基盤と1036 OS判別](EXTENSION_GROUP_DESIGN.ja.md) · [English](EXTENSION_GROUP_DESIGN.md)
- [ファイル入力の期限待機（1078）](FILE_INPUT_WAIT_DESIGN.ja.md) · [English](FILE_INPUT_WAIT_DESIGN.md)
- [646 ファイルシステム拡張の詳細設計](FILESYSTEM_DESIGN.ja.md) · [English](FILESYSTEM_DESIGN.md)
- [Unicode書記素境界（640）詳細設計](GRAPHEME_DESIGN.ja.md) · [English](GRAPHEME_DESIGN.md)
- [LOGOのタートルグラフィックスの検討](LOGO_TURTLE_STUDY.ja.md) · [English](LOGO_TURTLE_STUDY.md)
- [Forth の語を機械語にコンパイルする設計案 — tque 1560](NATIVE_CODE_DESIGN.ja.md) · [English](NATIVE_CODE_DESIGN.md)
- [ネイティブウィンドウの検討（Windows・macOS・Linux）](NATIVE_WINDOW_STUDY.ja.md) · [English](NATIVE_WINDOW_STUDY.md)
- [物理キーの詳細設計（997）](PHYSICAL_KEY_DESIGN.ja.md) · [English](PHYSICAL_KEY_DESIGN.md)
- [子プロセス管理の詳細設計（643 / 1097）](PROCESS_MANAGEMENT_DESIGN.ja.md) · [English](PROCESS_MANAGEMENT_DESIGN.md)
- [保存アプリの起動基盤：1067 詳細設計案](SAVED_APPLICATION_STARTUP_DESIGN.ja.md) · [English](SAVED_APPLICATION_STARTUP_DESIGN.md)
- [SAVESYS の実行ファイルを最適化するツールの検討](SAVESYS_OPTIMIZER_STUDY.ja.md) · [English](SAVESYS_OPTIMIZER_STUDY.md)
- [637 ターミナル制御の設計と実装](TERMINAL_CONTROL_DESIGN.ja.md) · [English](TERMINAL_CONTROL_DESIGN.md)
- [変数の新しい仕組み（案1〜4）の検討（tque 1505）](VARIABLE_MECHANISMS_STUDY.ja.md) · [English](VARIABLE_MECHANISMS_STUDY.md)
- [1704 ZIP を読み書きするワードの設計](ZIP_DESIGN.ja.md) · [English](ZIP_DESIGN.md)

<a id="group-1"></a>

## サウンド

- [MMLに音色の命令を足すかの検討（1186）](MML_COMMANDS_STUDY.ja.md) · [English](MML_COMMANDS_STUDY.md)
- [PCMストリームの採用設計（998）](PCM_STREAM_DESIGN.ja.md) · [English](PCM_STREAM_DESIGN.md)
- [998 PCMストリーム：設計提案（レビュー前）](PCM_STREAM_DESIGN_PROPOSAL.ja.md) · [English](PCM_STREAM_DESIGN_PROPOSAL.md)
- [S-DSP native frame kernel design (task 1183)](SNES_DSP_NATIVE_DESIGN.md)（英語）
- [時刻付きレジスター操作・PCM生成の共通音源API — 設計提案](SOUND_CHIP_API_DESIGN.ja.md) · [English](SOUND_CHIP_API_DESIGN.md)
- [本体のサウンド機能の設計検討（1184）](SOUND_CORE_DESIGN_STUDY.ja.md) · [English](SOUND_CORE_DESIGN_STUDY.md)
- [サウンド機能の調査と仕様の整理](SOUND_RESEARCH.ja.md) · [English](SOUND_RESEARCH.md)

<a id="group-2"></a>

## Forth 互換性

- [Gforth実装から参照するVM設計](GFORTH_VM_REFERENCE.ja.md) · [English](GFORTH_VM_REFERENCE.md)

<a id="group-3"></a>

## タスク制御

- [タスク制御01-A：方式比較と採用基準](TASK_CONTROL_METHOD_COMPARISON.ja.md) · [English](TASK_CONTROL_METHOD_COMPARISON.md)
- [タスク制御01-D（1357）：方式の判断案](TASK_CONTROL_METHOD_DECISION.ja.md) · [English](TASK_CONTROL_METHOD_DECISION.md)
- [タスク制御06-C：公開APIの決定（1379）](TASK_CONTROL_PUBLIC_API_PROPOSAL.ja.md) · [English](TASK_CONTROL_PUBLIC_API_PROPOSAL.md)
- [タスク制御03-A（1368）：待機登録の設計](TASK_CONTROL_WAIT_REGISTRATION.ja.md) · [English](TASK_CONTROL_WAIT_REGISTRATION.md)

<a id="group-4"></a>

## 仮想マシン

- [高速ループの設計（E2-1 / tque 1514）](VM_FAST_LOOP_DESIGN.ja.md) · [English](VM_FAST_LOOP_DESIGN.md)
