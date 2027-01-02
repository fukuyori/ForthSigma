# Common timed-register / PCM sound-chip API — design proposal

English is primary; [Japanese](SOUND_CHIP_API_DESIGN.ja.md) has the same content. Task 3422 / issue 12. This is a proposal, not an implementation or acceptance report. All recommendations below require design review. The supplied issue text is the source for its measurements and requested steps; those measurements were not reproduced here. No unfinished prototype file is an API dependency.

## 1. Evidence and policy

The one user decision relevant here is: “Sound functionality is part of Sigma; placing sound computation in the core does not conflict with the 2026-11-19 decision that emulators are external Forth scripts” ([DECISIONS.md](DECISIONS.md), final section, lines 1212–1218). That section explicitly leaves ymfm adoption, names, stack contracts and image handling open. CPU, machine I/O, memory, display and interrupt-controller integration remain Forth responsibilities.

Read precedents: [SNES_DSP_NATIVE_DESIGN.md](SNES_DSP_NATIVE_DESIGN.md) defines synchronous borrowed VM state, validation before effects and complete-frame interruption; [SOUND_CORE_DESIGN_STUDY.md](SOUND_CORE_DESIGN_STUDY.md), section 12, distinguishes measured kernels from estimates for generic smaller operations; [AUDIO_TARGET_AUDIT.md](../reviews/AUDIO_TARGET_AUDIT.md) distinguishes PCM transport, chip models, machine integration and OS acceptance. None establishes ymfm speed or equivalence.

Repository evidence: `words_audio.zig` registers SND words in AUDIO and dispatches PCM/SNES to separate modules. `words_pcm.zig` validates parameters and VM ranges and uses owner-checked stream IDs. `words_snes_dsp.zig` validates five disjoint buffers and commits complete frames. WORD_REFERENCE entries for SND-PCM-*, SND-SNES-FRAMES and STYLE describe these separate layers. `image_encoder.zig` encodes VM memory and typed objects; `image_restore.zig:12–28` refuses full restoration while a PCM handle is live. `host_saved_image.zig` validates executable image framing; it is not a chip serializer.

Verified ymfm header facts (local paths and line numbers, not claims about silicon):

- `src/ymfm/ymfm_opn.h:419–466`: YM2203 class, reset, save_restore, status/data/offset reads, address/data/offset writes and batched generate. Lines 423–426 expose multiple output components, not an already mixed 48 kHz stream.
- `ymfm_opn.h:442–450`: sample_rate returns input clock divided by 24, 12 or 4 according to fidelity; `:452` separately defines effective SSG clock. `:266–300` discusses OPN prescaling/resampling. A single rounded integer rate must not silently define guest time.
- `src/ymfm/ymfm.h:511–539`: mode/IRQ synchronization hooks, two timer callbacks in chip clocks, cancellation for negative duration, and host-maintained BUSY deadline. `:544–548` reports IRQ changes through a separate callback.
- `ymfm_opn.h:60–66,126–130,196–205`: mode/timer fields, Timer A/B status bits 1/2, BUSY 0x80, STATUS_IRQ=0 and CSM field accessor. `ymfm_fm.h:439–440` declares timer expiry. These declarations do not prove precise expiry/CSM/sample ordering.
- `src/ymfm/LICENSE` contains BSD-3-Clause conditions and disclaimer. Exact upstream revision of this local copy has not been verified. C++14 support and upstream revision 7c14828549bcfc0fde5347aa32518eb25386d68b are supplied issue information, not independently established here.

## 2. Vocabulary and stack contract decision

Options: machine-specific words, extending MML, or a separate chip-neutral family. Recommend ordinary non-parsing SND-CHIP-* words in AUDIO, using existing REQUIRE-AUDIO. No IMMEDIATE words or new syntax. The backend model identifier is data; it does not select a computer. Recommend these candidate names and complete success effects:

| Word | Stack effect |
| --- | --- |
| SND-CHIP-YM2203 | `( -- model )` |
| SND-CHIP-S16LE | `( -- format )` |
| SND-CHIP-CREATE | `( model clock-hz rate channels format -- chip ior )` |
| SND-CHIP-RESET | `( chip -- ior )` |
| SND-CHIP-DESTROY | `( chip -- ior )` |
| SND-CHIP-WRITE | `( value port tick chip -- ior )` |
| SND-CHIP-READ | `( port tick chip -- value ior )` |
| SND-CHIP-RUN | `( events event-count target pcm capacity chip -- events-done frames-done reached ior )` |
| SND-CHIP-TIME | `( chip -- tick ior )` |
| SND-CHIP-STATE | `( chip -- status irq ior )` |
| SND-CHIP-DEADLINE | `( chip -- deadline pending ior )` |

First profile: YM2203, positive integer input clock fitting u32, 48000 Hz, one channel, S16LE. Other configurations return -24; additional profiles are future work. RESET preserves configuration and identity, resets time to zero and clears pending PCM/timers/resampler history. DESTROY invalidates identity. Constants remain model-neutral in use; actual numeric IDs must be allocated during implementation review.

READ/WRITE use chip bus ports rather than arbitrary internal register access: proposed YM2203 profile port 0 address-write/status-read, port 1 data-write/data-read. This preserves separate address/data operations and prescaler access. This mapping is a proposed wrapper contract requiring implementation verification, not inferred silicon behaviour. Direct words advance to tick before I/O, retaining generated PCM in a bounded FIFO. If advancing would overflow it, return -528 without advancing or doing I/O; drain through RUN. No blocking on audio output.

RUN event layout version 1: four little-endian 64-bit numeric cells per event `(tick, opcode, port, value)`, 32 bytes, opcode 0=write only. Inputs sorted by nondecreasing tick, from current time through target inclusive; values 0..255 and valid ports. Reads split a batch and use READ; no hidden asynchronous read results. RUN consumes a prefix only, returns its count, writes frames to pcm and returns actual reached tick. Caller resubmits the suffix. This supports bulk I/O without a per-sample Forth boundary. Zero capacity is permitted; zero events does not dereference events.

The stack contracts in this table, the 32-byte event format, the way errors are returned, and returning the completed part when the PCM capacity runs out were decided by the user on 2026-12-21 (see "サウンド機能は Sigma の一部である" in [DECISIONS.md](DECISIONS.md)). STATE returns three values instead of the seven first proposed (status busy timer-a timer-b csm irq ior).

STATE is a non-advancing snapshot at TIME. status has the same value as the chip's status register: on the YM2203, bit 0 is the Timer A latch, bit 1 the Timer B latch (not running flags) and bit 7 is BUSY. irq is the IRQ pin as a boolean (0/-1). The CSM mode is not returned. DEADLINE returns earliest active A/B absolute expiry and pending= -1, or 0/0 if none. IRQ is not extracted from a nonexistent YM2203 status IRQ bit. Timer start/clear and CSM are controlled by timed register writes; no parallel timer-control API. Other models must define supported fields explicitly before addition.

## 3. Time and scheduling decision

Options: OS time, output sample time or chip clocks. Recommend absolute input-clock ticks, signed 64-bit nonnegative range 0..2^63-1 (one Sigma cell), integer Hz fixed at creation. No wrap or implicit epoch rebasing. Reject backwards time and checked-add/multiply overflow with -24 before effects. Convert CPU cycles in Forth with a persistent rational remainder. Audio callbacks and OS clocks never advance the chip.

Total order at a tick (decided by the user on 2026-12-21, see [DECISIONS.md](DECISIONS.md)): advance synthesis to the boundary; process due timer A then B (including resulting mode/CSM/IRQ work); produce any PCM frame due at that boundary; then execute submitted bus operations in input order. Later same-time calls append after earlier ones. The order inside a real YM2203 has not been compared; comparing PCM with the Forth implementation is the check. On 2026-12-22 FM7emu and PC8001emu, asked in issue 12, both answered that this order and the S16LE mix may be fixed as they are: neither found a mismatch that the order causes, and both mix the parts of `SND-CHIP-PARTS32` themselves. headers alone do not verify the internal FM edge alignment. An already processed boundary is never processed again. If callback rescheduling produces further same-tick work, finish it in stable insertion order before the next bus operation; detect impossible non-progress as backend failure.

Required invariant: identical initial configuration and ordered timed operations produce identical semantic state and concatenated PCM bytes whether one RUN or arbitrarily many RUN/READ/WRITE calls are used. Keep timer deadlines, native sample phase, output rational phase and pending PCM across calls; never reset these at a batch boundary. Preflight failures change none of them. A target containing events does not defer those events to the next call. Capacity-limited progress must never mark an unapplied event done.

## 4. PCM and progress decision

Options: expose raw ymfm components, hide conversion in device playback, or synchronous canonical PCM. Recommend signed 16-bit little-endian mono, frames as capacity/count units (two bytes/frame). PCM is generated independently of an audio device and can be passed to SND-PCM-WRITE; its partial acceptance remains the caller's responsibility. Neither API owns the other's handle.

Decided by the user on 2026-12-21 (see [DECISIONS.md](DECISIONS.md)): OPN fidelity is fixed at the minimum (input clock /24), and the mix stays as in the prototype (FM and SSG each added at 1/4) until it is compared with the Forth implementation. "Maximum" and "/4" below are the original proposal and were not adopted. On 2026-12-22 the user changed the fidelity to the medium setting (input clock /12 for the YM2203, /24 for the YM2608), so that Timer B and the IRQ keep the same time with prescaler 3 (issue 12). On the same day the user fixed the mix at its prototype values (YM2203: FM and the three SSG outputs added and divided by 4; YM2608: each FM side and SSG added and divided by 2): FM7emu and PC8001emu compared their Forth implementations, both take the parts with `SND-CHIP-PARTS32` and mix them themselves, and nothing called for other values.

Proposed deterministic baseline: fixed maximum OPN fidelity, exact rational native cadence (input clock /4 per the header), zero-order hold to 48 kHz, persistent phase. Output frame k (k starts at 1) is due at ceil(k*clock-hz/48000); reset starts with zero held output. At coincident edges process native generation before output selection. Use wide checked arithmetic. Mix native components in signed wide integer arithmetic with versioned integer gains, then saturate once to S16. No floating-point drift or per-call rounding. This is a proposed wrapper resampler, not a claim that ymfm generates this output directly.

Unverified and blocking adoption: FM/SSG component scaling, their chosen integer gains, and edge alignment inside generate. Do not invent unity gains or claim analog fidelity: the prototype must document and freeze a version-1 mixing table and test vectors before adoption. ZOH aliasing is a known design tradeoff; filtered resampling is a separate future profile, never a silent replacement.

Recommend fixed 4096-frame host FIFO per chip and at most 65536 events / 65536 output frames per RUN; these are proposed bounds. Drain pending PCM first. Advance in complete scheduler boundaries; reserve enough FIFO space for the whole boundary before processing it. When capacity and FIFO prevent progress, return success with prefix counts/reached time; even if capacity fills, finish target if no further output needs storage. No samples are dropped. Capacity zero can advance only while storage permits it. Retry with space; input exhaustion is not failure. Target equal to current time can drain PCM and process unapplied same-time events.

Validate the entire submitted batch before draining or mutating anything. Normal capacity exhaustion is partial success. Poll cancellation between committed boundaries: return -28 as ior with committed counts and reached tick, preserving complete PCM/state; caller may then THROW. Unexpected backend failure returns -265 with committed prefix and poisons the chip; only DESTROY is then permitted. Allocation for CREATE fails with -265 and chip=0. No C++ exceptions may cross the C ABI. Catchable VM argument errors occur before effects; normal calls do not THROW after partial work.

## 5. Safety, ownership and task decision

Decision (decided by the user on 2026-12-21, see [DECISIONS.md](DECISIONS.md)): a chip lives until `SND-CHIP-DESTROY` or until Sigma exits. Neither a caught THROW nor an error that returns to the top level, ABORT or QUIT destroys it. "Destroy all chips of that State on an uncaught error, ABORT or QUIT" below is the original proposal and was not adopted. Refusing calls from tasks other than the main one, and -521 for an invalid handle, stay as proposed.

Options: raw pointers, Forth-owned ymfm object layout, or checked runtime IDs. Recommend positive opaque IDs checked against a per-State registry, owner identity and generation; zero invalid. Never encode a host address in a Forth cell. IDs must not be reused within a process; exhaustion fails creation. Proposed registry limit: 16 chips per State. Cross-owner, stale and double-destroy operations return -521. No sharing across TASK snapshots or workers; all new words are main-State only and must be rejected by worker admission and execution checks before effects. Worker expansion is separate work, not automatic permission from pure-computation status.

Use VM memoryAddress range validation and checked byte products for events and PCM; reject input/output overlap (-24), invalid VM ranges (-9), negative counts (-24), invalid opcode/order/port/value/configuration (-24). Validate stack result capacity before effects. Unaligned buffers are allowed by explicit little-endian loads/stores. Empty ranges need no address access. Borrow buffers only for the synchronous call; retain no VM address or pointer. Notify VM byte writes using existing bulk-memory conventions. Pending PCM and ymfm objects are host-owned.

Recommend operation-scoped unwinding: a caught THROW keeps previously created valid chips; in-flight temporaries are released. Uncaught error at the top-level/ABORT/QUIT destroys all chips owned by that State, as do BYE and State teardown. A returned nonzero ior alone does not destroy other chips. This explicit cleanup differs from task lifetimes documented in the index and needs dedicated runtime hooks, not an assumption that existing PCM hooks suffice.

## 6. Saved-image decision

Decision (decided by the user on 2026-12-21, see [DECISIONS.md](DECISIONS.md)): SAVE, SAVESYS and LOAD work while chips are alive. Chips are not saved. After a restore that replaces the dictionary and memory, and when an application made by SAVESYS starts, there are no chips, and the program creates them again with `SND-CHIP-CREATE` when it starts. A load that adds words (LOAD-DICTIONARY) does not destroy running chips. A handle number from before the save stays in its variable, so the program replaces it with the new one. "Refuse with -528" below is the original proposal and was not adopted.

Options: serialize backend internals, recreate silently, or require no live chips at image boundaries. Recommend the last initially: SAVE, LOAD/full restore and SAVESYS fail with -528 while any chip is live, before file/dictionary effects. Apply the same guard to append/import LOAD paths to avoid ambiguous handle ownership. This is stricter than existing PCM SAVE behaviour and must be reviewed.

Save ordinary Forth code, numeric configuration and user-authored register sequences only; do not serialize registry, FIFO, timers, resampler, C++ object, callback or host pointer. On fresh start registry is empty; application startup explicitly creates and initializes chips and replaces its handle variables. Arbitrary numeric copies of retired IDs can remain in VM memory; process-instance-qualified allocation must ensure they never regain authority after restart or image import. This requires a reviewed cross-process identity scheme; random IDs alone are not a proof. If that cannot be provided, typed tracked handle slots or explicit image sanitization become an implementation prerequisite. No promise of seamless emulator checkpointing.

ym2203::save_restore exists in the header; it does not prove portable/version-stable Sigma serialization or coverage of wrapper timers and PCM. No native object rebuild from opaque saved bytes in version 1. Builtin/feature ABI signatures must account for the new words; test incompatible images reject cleanly rather than assume appended IDs preserve compatibility.

## 7. Error and feature decisions

Decision (decided by the user on 2026-12-21, see [DECISIONS.md](DECISIONS.md)): the build option is `-Dymfm`, and it needs `-Daudio`. It was off by default at first; on 2026-12-22 the user decided that its default follows `-Daudio` (on in the full build). A build without it has no `SND-CHIP-*` words. `-Dsound-chips` and the stubs that return -275 below are the original proposal and were not adopted. The error numbers stay as proposed.

Options: new error namespace or existing audio conventions. Recommend -9 invalid address, -24 number/contract error, -21 unavailable host capability, -265 backend/allocation failure, -275 feature unavailable, -28 interruption (`defs.zig:1316–1328`). Keep structural VM failures as THROW, before effects. For operational results use trailing ior like PCM: -521 invalid handle, -528 busy/resource boundary, -534 unusable/poisoned state, 0 success (`words_pcm.zig`). Numeric-result outputs are zero on operational failure without progress; RUN reports the committed prefix on runtime failure. STATE/DEADLINE are read-only.

Recommend build option `-Dsound-chips=false` by default, requiring audio=true when enabled. Options: follow audio default-on, independent always-on, or explicit opt-in; opt-in limits the initial C++/image surface. This option is proposed, not verified existing build functionality. With audio=true and chips=false retain the family as stubs returning -275 in ior (constants still available); with audio=false use existing AUDIO loading exclusion, REQUIRE-AUDIO throws -275. Test word/image feature handling for both. Simulation must not require device callbacks; -21 is reserved for missing required runtime services, not absent speakers.

## 8. Layer and build decisions

Options: merge with MML/STYLE or keep independent synchronous synthesis. Recommend separate registry and deterministic timed API: MML/STYLE express notes and timbre, not guest bus timing. SND-PCM-* transports already generated samples; it does not drive timers. SND-SNES-FRAMES keeps explicit chip state in five borrowed Forth buffers; this design instead owns an opaque C++ object because exposing its private layout would bind Forth and saved images to C++ internals. No conversion of existing SNES or Forth chip APIs is proposed.

Options: system shared ymfm, vendored static C++ or a subprocess. Recommend pinned vendored source, small C-compatible opaque wrapper and separate Sigma glue. Existing build.zig demonstrates C-source integration; it does not establish C++ three-OS linkage. Enable only required YM2203 dependency translation units, selecting by link evidence rather than header names. Configure C++14 and Zig's target libc++ plus required ABI support for Windows/Linux/macOS; do not expose C++ ABI or rely on an installed system libstdc++. Require inspection of actual binary dependencies to prove static C++ linkage on each OS. OS libraries may remain dynamic. Exact compiler flags/runtime support remain unverified; do not present proposed settings as tested.

Retain upstream copyright, conditions and disclaimer in every vendored source and preserve LICENSE. Distributions must include the BSD-3-Clause notice/conditions/disclaimer, plus notices required by the selected libc++/ABI runtime. No endorsement claim. Record revision and local changes separately; source and binary distributions both need review. No ROMs, firmware or copied proprietary register sequences are required.

## 9. Test and acceptance decision

Decision (decided by the user on 2026-12-21, see [DECISIONS.md](DECISIONS.md)): the acceptance criteria of the implementation are the six under "受入れの基準" in DECISIONS.md. Comparing with the Forth implementation (item 3 below) and listening to real output are separate tasks, not part of acceptance. Speed is measured and reported, with no pass mark.

Options: benchmark first or contract tests before performance adoption. Recommend the issue's five gates, with recorded inputs, expected results and independent oracles; nothing here reports a pass.

1. Minimal optional build; original ROM-free FM/SSG/timer/IRQ register streams. Verify C boundary, reset/destroy and feature-off cases. Capture local ymfm provenance and mixing profile.
2. Exact same-time I/O order, prescaler changes, BUSY boundaries, CSM, A/B expiry/reload/cancel/clear, simultaneous deadlines and IRQ transitions. Compare monolithic with randomized partitions, zero calls, tiny capacities, rational phase and sample counts. Include rejected batches (no effects), interrupted prefix resumption, poisoned state, invalid/foreign/stale handles, buffer overflow/overlap, cleanup and worker denial. Compare semantic backend state and pending conversion state, not object padding/pointers.
3. Compare Forth and native timed reads, status, IRQ, timer deadlines and all PCM bytes where models coincide. Record mismatches, model/scaling/resampling reasons and explicit acceptance criteria; do not assume bit identity between different synthesis algorithms. Partition invariance within one backend remains byte-exact. Resolve header-unproven timing with pinned implementation inspection and vectors before adoption.
4. Measure sound-only and CPU/display total separately, same environment and multiple runs: elapsed distributions, whole-system CPU use, effective frequency, call/copy/validation/resampling overhead and sample counts/drops. No speed prediction from the issue's Forth figures; real-time headroom threshold requires user approval after the prototype evidence.
5. After functional/performance judgement, verify standalone SAVESYS startup, image refusal/compatibility, actual window/audio and distribution notices/dependencies on Windows, Linux and macOS separately. Test stop/restart and error cleanup with real output. Windows performance is not Linux/macOS acceptance. No build or test was run for this design document.

Out of scope: CPU and complete PC-8001mkIISR emulator, machine interrupt controller, other chips, analog accuracy claims, new MML syntax, worker audio support, live backend snapshots, changes to existing SNES contracts and proof of whole-machine real time.

## 10. Decisions for the user

- Public family/constant names, AUDIO placement and port-based versus direct-register vocabulary.
- Stack contracts: creation profile; RUN record layout, counts and partial progress; state/deadline fields; trailing ior versus THROW.
- Observable timing order and baseline PCM quality/mixing profile, after prototype evidence resolves the open details.
- Lifetime policy across caught THROW, top-level abort and tasks.
- Saved-image policy: reject all boundaries while live versus serialize/rebuild; handling retired IDs and startup recreation.
- Optional feature default off versus on and disabled-word behaviour.
- Functional mismatch acceptance and required performance margin after measurements, before adoption.

Unverified: pinned provenance of the local ymfm copy, exact internal timer/CSM/prescaler edge alignment, component gain table, cross-process handle strategy and three-OS static libc++ configuration. These are review/prototype prerequisites, not established behaviour. External links in the issue were not fetched; no repository-external data was needed for this proposal.

## 11. Prototype findings (2026-12-21, tque 3420 and 3421)

The prototype words have been replaced by the decided eleven `SND-CHIP-*` words (YM2203 only). Measurements below describe the earlier prototype.

These results come from the prototype in the repository (`-Dymfm`, the words `SND-YMFM-*`). They replace the matching "not verified" notes above. Windows only; Linux and macOS are not tested.

- Source: the files in `src/ymfm/` were fetched from upstream revision 7c14828549bcfc0fde5347aa32518eb25386d68b and are unmodified.
- Language level: with `-std=c++14` the debug build does not link (`fm_operator<...>::EG_MAX` is undefined). The prototype compiles ymfm with `-std=c++17`, `-fno-exceptions` and `-fno-rtti`, and links Zig's libc++ statically.
- Time: YM2203 at 4 MHz, 48 kHz mono, 300 frames (234288 samples, 700 register writes), release build, AMD Ryzen 7 7700, seven runs each. One call for everything: median 70.6 ms. One call per frame (300 calls): median 51.3 ms. The PCM byte sum is the same in all runs and in both forms.
- Size: the executable grows from 2,634,240 to 2,800,640 bytes.
- Differences from this proposal: the prototype used `OPN_FIDELITY_MIN` (clock/24; `OPN_FIDELITY_MED`, clock/12, since 2026-12-22), not the maximum recommended in section 4; its gain is 1/4 for FM and for each SSG output; its build option is `-Dymfm`, not `-Dsound-chips`; its status word advances time and discards the PCM in between. None of these is decided.
- Not measured: the higher fidelity settings, a comparison of PCM and state with the Forth YM2203 core, and the total with CPU and drawing.
