# FORTH/Σ for Zig

Japanese version: [CATALOG.ja.md](CATALOG.ja.md). This English version is the primary one.
- [Event queue design](design/EVENT_QUEUE_DESIGN.md) — Input deadlines, partial reads, mouse data, paste and input switching.
- [Terminal control design](design/TERMINAL_CONTROL_DESIGN.md) — Display requests, input boundaries and restoration on Windows, Linux and macOS.

For the project overview, how to build, the current features, the differences from standard Forth, and the sources and the license, see the [README of the repository](../README.md).

- [FORTH/Σ specification](spec/SPEC.md): the specification compiled from the magazine sources, and where it comes from
- [User manual](manual/USER_MANUAL.md): starting Sigma, the language and basic operations, extension introductions, and registered words
- [Complete word reference](word-reference/WORD_REFERENCE.md): individual stack effects and descriptions for all current words, syntax, standard keys and library helpers; [reading guide and checked examples](word-reference/WORD_REFERENCE_GUIDE.md)
- [Debugging guide](manual/DEBUGGING.md): how to find what is wrong with a program, from the command line and for agents (backtrace, trace, single steps, watching memory, profile, coverage, lint, formatter, the log as JSON Lines)
- [Graphics and sound manual](manual/GRAPHICS_AND_SOUND.md): the graphics words (drawing, text, Tcl/Tk, keys, the mouse, animation) and the sound words (MSX BASIC's PLAY, the standard sound and its instruments, the chip libraries, recorded sound, modules, PCM streams)
- [Extension manual](manual/EXTENSION.md): terminals, events, nonblocking file I/O, child processes, filesystem utilities, execution limits, tasks, combined waits, saved applications, and ZIP files
- [Graphics modes](manual/GRAPHICS_MODES.md): where `SHOW` shows the image (terminal, Sixel, window, Tk window), the number of colors, and the size it is shown at
- [Sound research](design/SOUND_RESEARCH.md): the sound chips of the MSX, the Atari ST, the C64, the NES, and the Amiga, MSX BASIC's sound, and the audio output of each system, with the sources
- [Native windows on Windows, macOS, and Linux: a study](design/NATIVE_WINDOW_STUDY.md): proposed shared criteria for `SHOW` and macOS/Linux backends, dependencies, and validation criteria (under consideration)
- [Linux physical hotplug recorder](validation/LINUX_DISPLAY_HOTPLUG_VALIDATION.md): cable unplug/replug procedure, DRM/X11 evidence, recorder checks, and pending physical acceptance (tque 1336/1345; in Japanese).
- [LOGO turtle graphics: a study](design/LOGO_TURTLE_STUDY.md): interpreting LOGO programs and drawing turtle graphics in Forth on Sigma without changing Sigma itself; approach, items to decide, and problems (under consideration)
- [Implementation notes](development/IMPLEMENTATION.md): the structure of the Zig port, implementation decisions, features not implemented
- [Forth 2012 word status](spec/forth2012-word-status.tsv): each glossary entry of the Forth 2012 standard and whether the full build provides it (checked 2026-11-17; summary in the top-level README)
- [Size and speed measurement](measurements/SIZE_SPEED_MEASUREMENT.md): sizes of the Windows and Linux builds and CPU times against 0.15.0 and Gforth 1.0.2 (2026-12-22), with the earlier measurements (in Japanese)
- [Extending the core: the whole plan](plans/CORE_EXTENSION_PLAN.md): shared infrastructure and OS identification, TUI and async I/O, sound and drawing, game display, task control, dependencies, and stages 0–E (tque 613; common foundation and terminal controls accepted on Mac, event-queue Windows/Linux acceptance completed with native Mac acceptance pending). [Implementation and validation log](development/CORE_EXTENSION_IMPLEMENTATION.md)
- [Unicode grapheme design](design/GRAPHEME_DESIGN.md) and [implementation evidence](development/GRAPHEME_IMPLEMENTATION.md): Unicode 18.0.0 boundaries, validation scope and complexity, tests and remaining Mac acceptance
- [Filesystem design](design/FILESYSTEM_DESIGN.md) and [implementation evidence](development/FILESYSTEM_IMPLEMENTATION.md): path utilities, metadata, synchronization, review decisions and remaining Mac acceptance
- [ZIP design](design/ZIP_DESIGN.md): words that read and make ZIP files, compression in memory, limits, errors and tests
- [Core extension handoff (2026-11-19)](archive/CORE_EXTENSION_HANDOFF_2026-11-19.md): current core extension state, Git/tque state and validation (in Japanese)
- [Word groups and OS identification](design/EXTENSION_GROUP_DESIGN.md): extension selection/loading, HOST-OS, excluded builds, and image contracts (1056/1036)
- [Saved application startup plan](plans/SAVED_APPLICATION_STARTUP_PLAN.md): SAVESYS startup, application arguments, lifecycle, image integration and acceptance (1066 under 1003). LOGO remains an external Forth application (in Japanese)
- [Core extension detailed design](design/CORE_EXTENSION_DETAILED_DESIGN.md): allocation to the core and optional word groups, proposed APIs, internal structure, ownership, failure, cancellation, restore, and validation. [Design decisions](design/CORE_EXTENSION_DESIGN_DECISIONS.md), [State isolation audit](reviews/CORE_EXTENSION_WORKER_STATE_AUDIT.md) (in Japanese; proposals, not implemented)
- [Detailed design review response](reviews/CORE_EXTENSION_REVIEW_RESPONSE.md): responses to Claude Code's [initial review](reviews/CORE_EXTENSION_CLAUDE_REVIEW.md) and [follow-up](reviews/CORE_EXTENSION_CLAUDE_FOLLOWUP.md), with remaining adoption gates. [Review request](reviews/CORE_EXTENSION_REVIEW_REQUEST.md) (in Japanese)
- [Task control plan](plans/TASK_CONTROL_PLAN.md): execution models, state and results, combined waits, cancellation, cleanup, VM isolation, and use without debug features (tque 1048; in Japanese; model undecided, not implemented)
- [1048 detailed task control plan](plans/TASK_CONTROL_DETAILED_PLAN.md): current-source checks, model comparison and prototype gates, child-task deliverables, isolation, cancellation, combined waits, validation, measurements, and adoption decisions (proposal; in Japanese)
- [Extending the core: the common rules](design/ASYNC_COMMON_RULES.md): proposed stage 0 contracts and the scope of the minimal internal infrastructure: clocks, waits, deadlines and interrupts, queues, limited execution, resource ownership, dictionary images, and word groups; remaining details are to be checked during implementation (not implemented)
- [TUI and asynchronous execution: how to proceed](plans/ASYNC_CORE_PLAN.md): the seven items of the extension module, what exists in Sigma and gforth, and the approach for each, with the decisions of 2026-11-17 (in Japanese; not implemented)
- [For emulators of old computers: how to proceed](plans/EMULATOR_CORE_PLAN.md): the five items to add to the sound and graphics words, the approach for each, the review by Codex, and the decisions of 2026-11-18 (in Japanese; not implemented)
- [CPU emulator plan](plans/EMULATOR_CPU_PLAN.md): the approved plan for a 6502 and the NES picture written in Forth, and what other CPUs would need (2026-12-08, in Japanese)
- [VM performance improvement plan](plans/VM_PERFORMANCE_PLAN.md): proposed experiments to reduce interpreter overhead while preserving CATCH safety; not implemented when the plan was written (in Japanese)
- [VM performance design review](reviews/VM_PERFORMANCE_REVIEW.md): Claude Code and Antigravity reviews, corrections, decisions and bounded acceptance criteria (in Japanese)
- [Gforth VM implementation reference](design/GFORTH_VM_REFERENCE.md): fixed-version sources and applicable design principles; no engine or GPL code migration
- [Word compatibility list](spec/COMPATIBILITY.md): the words published in the book and their current implementation status
- [Gforth word implementation phases](plans/GFORTH_WORD_PHASES.md): implementation order, acceptance criteria, and tque tasks for 380 priority A–C words and dictionary registration of four existing syntax words, prioritizing Forth 2012 words (in Japanese)
- [P00 specification and reference cases](spec/GFORTH_P00_SPEC.md): compatibility decisions, address relocation design, and reproducible Gforth comparisons
- [Decisions and open issues](design/DECISIONS.md): the division between the specification of the original sources and the porting decisions
- [Memory and graphics plan](plans/MEMORY_AND_GRAPHICS_PLAN.md): the plan for setting the memory limits at start-up and at build time, and for the GUI, sprite, and image words modeled on the MSX, the NES, and the Amiga (in Japanese)
- [Development schedule](plans/DEVELOPMENT_SCHEDULE.md): the record of the work (in Japanese)
- [Version update checklist](version-update-checklist.md): what to update when the version changes, and the release steps

- [S01 review and validation](reviews/S01_REVIEW.md): Claude Code findings, fixes, and measured comparisons (Japanese).

- [P01 review and validation](reviews/P01_REVIEW.md): Claude Code findings, documentation fixes, and measured return-stack differences (Japanese).

- [Async tasks and event queue overview](plans/ASYNC_OVERVIEW.md): proposal, three issues to resolve before implementation, and open design questions; details undecided (in Japanese).

- [P02 numeric extensions](development/P02_IMPLEMENTATION.md): integer, floating-point, conversion/output and random semantics, reference differences, and validation (Japanese).

- [P02 review and validation](reviews/P02_REVIEW.md): Claude Code findings, fixes, and targeted comparisons (Japanese).

- [P03 memory implementation](development/P03_IMPLEMENTATION.md): P03a widths, alignment, endian conversion, and validation; relocation and heap stages remain pending (Japanese).

- [SIGIMG45/46/47 image format](spec/IMAGE_FORMAT45.md)

- [Saved application startup: implementation, validation and Mac procedure (Japanese)](development/SAVED_APPLICATION_STARTUP_IMPLEMENTATION.md)

- [PCM stream design, source audit and internal component validation (Japanese)](development/PCM_STREAM_IMPLEMENTATION.md)

- [Audio host shutdown, rollback and lifecycle verification (Japanese)](development/PCM_HOST_LIFETIME_IMPLEMENTATION.md)

- [Public PCM implementation and validation](development/PCM_PUBLIC_IMPLEMENTATION.md): ownership, waits, image boundaries, Windows/Linux automation and pending Mac checks.

- [Forth synthesis prototype](development/PCM_SYNTH_PROTOTYPE.md): original four-voice workload, PCM streaming, Windows/Linux measurements and limits.

- [NES APU Forth prototype](development/NES_APU_FORTH.md): NTSC four-channel registers, scheduled writes, reference/batch equivalence and measured scope.

- [NES DMC Forth model](development/NES_DMC_FORTH.md): five-voice sample reader/DAC/IRQ behavior, own memory map and workload measurements.

- [C64 SID Forth model](development/SID_FORTH.md): declared three-voice digital model, integer filter proxy, independent verification and scope limits.

- [Paula Forth register model](development/PAULA_FORTH.md): declared stereo DMA/manual/IRQ/attachment model, independent validation and pending Mac acceptance.

- [YM2149/ST Forth model and audit](development/YM2149_FORTH.md): existing/native gaps, fixed-zero mute correction, timestamped registers/virtual ports/bus, independent PCM tests and measurements.

- [Eight-target audio coverage audit](reviews/AUDIO_TARGET_AUDIT.md): source-backed gaps, declared model boundaries and per-machine/OS follow-up tasks; final adoption remains separate.

- [SNES S-DSP audio model](development/SNES_DSP_AUDIO_FORTH.md): declared8voice/BRR/envelope/noise/PMON/echoFIR model, independent validation and limits (Japanese).
- [ZX Spectrum 48K/128K audio model](development/ZX_SPECTRUM_AUDIO_FORTH.md): Forth beeper/AY synthesis, independent port/PCM validation and declared limits.
- [Apple II/II+ speaker and Mockingboard audio model](development/APPLE2_AUDIO_FORTH.md): Forth speaker toggle and two AY-3-8910 through 6522 ports, independent bus/PCM validation and declared limits.
- [CHIP-8 and XO-CHIP Forth audio](development/CHIP8_AUDIO_FORTH.md): declared60Hz timer, portable buzzer, copied128-bit pattern and integer pitch/phase model; CPU and OS acceptance are separate.
- [Arduboy emulator](emu/arduboy/README.md): playing Arduboy and Arduboy FX games (`.hex`, `.arduboy`, `.zip`), keys, saves, speed, and settings.
- [CHIP-8 interpreter](emu/chip8/README.md) and [LOGO with turtle graphics](emu/logo/README.md): running them, keys, and limits.
- [6502](emu/6502/README.md): the CPU of the NES written in Forth: words, limits, speed and tests.
- [NES picture and CPU](emu/nes/README.md): a prototype in Forth without sound and window: words, limits, speed and tests.
- [Writing Forth for Sigma](manual/FORTH_STYLE.md): which ways of writing are fast, with measurements.

- [S-DSP native frame kernel](design/SNES_DSP_NATIVE_DESIGN.md): Design and review decisions for synchronous borrowed buffers after measured Forth shortfall.

- [Common timed-register / PCM sound-chip API proposal](design/SOUND_CHIP_API_DESIGN.md): chip-neutral words, timing, PCM, lifetime, saved images and acceptance gates (tque 3422; design only).

## Computation tasks

For interactive G1 pathfinding, T1 search and ordered I1 checksums, see the
[task examples](../tests/task/TASK_EXAMPLES.md) and [1380 integration report](development/TASK_CONTROL_IMPL_1380.md).

EXTENSION task operations run on the main thread. This example returns the copied input and prints `abc`.

```forth
REQUIRE-EXTENSION ALSO EXTENSION
: TC-ECHO ;  \ ( input-addr input-u -- result-addr result-u )
CREATE TC-OUT 32 ALLOT
TASK-SNAPSHOT THROW CONSTANT TC-SNAP
TC-SNAP S" TC-ECHO" S" abc" TASK-I1 0 TASK-SUBMIT THROW CONSTANT TC-JOB
TC-JOB -1 TASK-WAIT THROW 2DROP
TC-JOB TC-OUT 32 TASK-RESULT THROW DROP
TC-OUT SWAP TYPE CR
TC-JOB TASK-RELEASE THROW
TC-SNAP TASK-SNAPSHOT-RELEASE THROW
```

Release task and snapshot IDs separately. Inputs/results are copied; results are non-consuming. Cancellation requests differ from cancelled outcomes; WAIT timeouts do not cancel tasks. REPL errors, ABORT and QUIT retain tasks; BYE and owner exit reap them. There is one worker, 16 ledger entries and 3 live snapshots. Each word’s worker field and entry validation restrict worker execution. extension=false omits public words; files=false rejects I/O waits and graphics=false rejects paint waits. Paint kind=5 uses id=0 for the host native window (other IDs: TASK-E-HANDLE -300), arg0=the one-cell shown from GFX-WINDOW-FRAMES, arg1=0 (otherwise THROW -24). Invalid/unsubmitted/old-window targets: HANDLE; Tk, AUTO selecting Tk, no native window or graphics=false: NO-CAPABILITY -311. Close after registration: RELEASED; backend completion: PAINTED, not physical presentation. The window generation and target remain fixed. id may expand for multiple displays; arg1 is reserved for a future two-cell target.

[Public API, values and limits](design/TASK_CONTROL_PUBLIC_API_PROPOSAL.md), [usage conditions](manual/TASK_CONTROL_USAGE_CONDITIONS.md), [implementation and validation status](development/TASK_CONTROL_IMPL_1379.md).
