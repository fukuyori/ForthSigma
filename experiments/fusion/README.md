# Fused operations: prototype (1770)

`fusion.patch` is a prototype against the source of 0.14.0. It is not in the product. The operation loop runs three kinds of
common sequences as one operation: a number and an operator (`255 AND`), a table address and the fetch (`CELLS TABLE + @`,
`+ C@`), and a comparison with the branch after it (`< IF`). Programs do not change and there are no new words.

Build the source twice, with and without the patch (`git apply experiments/fusion/fusion.patch` in a copy), then compare from
the repository root with `speed.py` and `scripts/benchmark-runtime.py`. The results are in `docs/measurements/EMULATOR_CPU_RESULTS.md`.

Known limit: the native code prototype (off by default) does not know the fused operations and leaves such words to the VM.
