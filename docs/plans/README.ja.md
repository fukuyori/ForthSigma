# 開発計画

[総合目次](../README.ja.md) · [English](README.md)

開発日程、機能拡張の計画、受け入れ計画

[全般](#group-0) · [サウンド](#group-1) · [Forth 互換性](#group-2) · [タスク制御](#group-3) · [仮想マシン](#group-4) · [データと補助ファイル](#group-5)

<a id="group-0"></a>

## 全般

- [TUI・非同期実行基盤の対応方法](ASYNC_CORE_PLAN.md)
- [非同期・TUI実行基盤とエディタ拡張の企画](ASYNC_OVERVIEW.md)
- [本体の機能拡張の全体](CORE_EXTENSION_PLAN.md)
- [FORTH/Σ Zig版 開発スケジュール](DEVELOPMENT_SCHEDULE.md)
- [レトロPCエミュレータ向け拡張の対応方法](EMULATOR_CORE_PLAN.md)
- [CPU エミュレーターの共通の土台：6502 とファミコンの画面の試作](EMULATOR_CPU_PLAN.md)
- [1057：613全体の統合受け入れ計画](INTEGRATION_ACCEPTANCE_PLAN_1057.ja.md) · [English](INTEGRATION_ACCEPTANCE_PLAN_1057.md)
- [文芸的プログラミング・ソース内ヘルプ・ソース内テストの構想](LITERATE_PROGRAMMING_CONCEPT.md)
- [メモリ上限の緩和とグラフィックス拡張の計画](MEMORY_AND_GRAPHICS_PLAN.md)
- [SAVESYSで保存したアプリの起動基盤](SAVED_APPLICATION_STARTUP_PLAN.md)

<a id="group-1"></a>

## サウンド

- [ファミコンを遊べるようにする計画](NES_PLAN.md)
- [ZX Spectrum 128K のエミュレーターの計画](ZX_SPECTRUM_128K_PLAN.md)
- [YM2413 と音源の状態の保存の計画（issue 19）](YM2413_SOUND_CHIP_PLAN.md)
- [ZX Spectrum 48K のエミュレーターの計画（1793）](ZX_SPECTRUM_EMULATOR_PLAN.md)

<a id="group-2"></a>

## Forth 互換性

- [Gforth未対応ワードの実装フェーズ](GFORTH_WORD_PHASES.md)

<a id="group-3"></a>

## タスク制御

- [1382 Windows・Linux受け入れ測定計画 v8（2026-11-26固定）](TASK_CONTROL_ACCEPTANCE_PLAN.md)
- [1383 タスク制御 06-G macOS 実機受入れ計画 v6](TASK_CONTROL_ACCEPTANCE_PLAN_MACOS.md)
- [1048 システムのタスク制御：詳細計画](TASK_CONTROL_DETAILED_PLAN.md)
- [システムのタスク制御の補完計画](TASK_CONTROL_PLAN.md)

<a id="group-4"></a>

## 仮想マシン

- [速度改善の追加対策の選定](VM_ADDITIONAL_MEASURES_SELECTION.md)
- [隣接命令の計数と単独試作の選定（#867）](VM_ADJACENT_PAIR_PLAN.md)
- [組込み語呼出し特殊化の選定（2026-11-16）](VM_BUILTIN_SPECIALIZATION_SELECTION.md)
- [追加対策の再順位付け（#806・#807）](VM_CANDIDATE_REPRIORITIZATION.md)
- [セル型local読込みの単独実験計画（#849）](VM_CELL_LOCAL_FETCH_PLAN.md)
- [部分採用評価の継続方針（#880）](VM_PARTIAL_ADOPTION_CONTINUATION_PLAN.md)
- [セル型local・VALUEの部分採用評価案（#870）](VM_PARTIAL_ADOPTION_EVALUATION_PLAN.md)
- [VM実行速度の改善計画](VM_PERFORMANCE_PLAN.md)
- [短い実例の反復計時入力（#877）](VM_SHORT_WORKLOAD_TIMING_PLAN.md)
- [速度改善3候補の独立評価（#863）](VM_THREE_CANDIDATES_PLAN.md)
- [Windows API/ETW残差の対照診断計画（#862）](VM_WINDOWS_ETW_CONTROL_PLAN.md)

<a id="group-5"></a>

## データと補助ファイル

- [gforth-word-plan.tsv](gforth-word-plan.tsv)
