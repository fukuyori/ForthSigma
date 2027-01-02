# Comparison snapshot, version 2

English · [日本語](STATE_FORMAT.ja.md) · [Index](../README.md)

Integers use little-endian byte order. The snapshot is for comparison only. There is no API for restoring it to the machine. It excludes host pointers, padding, the decode cache, bus traces and xt values. If the buffer is too small, AB-SNAPSHOT reports -4307 before synchronizing or writing.

The fixed size is **189038 bytes** with no USB records.

| offset | Field | Bytes |
| ---: | --- | ---: |
| 0 | version=2 | 4 |
| 4 | PC | 2 |
| 6 | SP | 2 |
| 8 | SREG | 1 |
| 9 | sleep | 1 |
| 10 | stop (1 when stopped) | 1 |
| 11 | cycle | 8 |
| 19 | R0..31 | 32 |
| 51 | I/O data[0020..00FF] | 224 |
| 275 | SRAM data[0100..0AFF] | 2560 |
| 2835 | flash | 32768 |
| 35603 | EEPROM | 1024 |
| 36627 | GDDRAM | 1024 |

## Tag 1 (header offset 37651, payload 38 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@STATE-START`: 8 bytes.
- `AB@STATE-OPCODE`: 8 bytes.
- `AB@STATE-DELAY`: 8 bytes.
- `AB@STATE-STOP`: 8 bytes (signed 64-bit stop reason).
- `AB@STATE-DIRTY`: 1 byte.
- `AB@STATE-SEED`: 4 bytes.
- `AB@STATE-BUTTONS`: 1 byte.

## Tag 2 (header offset 37695, payload 64 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@IRQ-LAST`: 8 bytes.
- `AB@IRQ-CLK-WINDOW`: 8 bytes.
- `AB@IRQ-WDT-WINDOW`: 8 bytes.
- flags[20], masks[20]. Each entry is a u8 with 1 for true. Use the source order in section 4.3 of the specification. Version 2 adds entries 18 and 19 for Timer1 CAPT and Timer3 CAPT.

## Tag 3 (header offset 37765, payload 544 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- Store 17 u64 values per timer in Timer0/1/3/4 order. The fields are count, prescaler remainder, descending, compare suppression, active OCR A/B/C(D), buffer A/B/C(D), dirty mask, ICR/TOP, high-write, high-read, output latch, TOP buffer and pending-wrap.

## Tag 4 (header offset 38315, payload 7 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@ADC-RANDOM`: 4 bytes.
- `AB@ADC-LATCH`: 1 byte.
- `AB@ADC-LOCK`: 1 byte.
- `AB-AUTO-SEED`: 1 byte.

## Tag 5 (header offset 38328, payload 131128 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@SPI-COUNT`: 8 bytes.
- `AB@SPI-DEADLINE`: 8 bytes.
- `AB@SPI-BYTE`: 8 bytes.
- `AB@SPI-CS`: 8 bytes.
- `AB@SPI-DC`: 8 bytes.
- `AB@SPI-PINS`: 8 bytes.
- `AB@SPI-READ-FLAGS`: 8 bytes.
- 4096 slots in slot number order. Each holds four u64 values for completion-cycle, byte, CS and DC. Unused slots contain zeros. Select a slot with the cumulative count AND 4095.

## Tag 6 (header offset 169462, payload 48 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@EE-ACTIVE`: 8 bytes.
- `AB@EE-WINDOW`: 8 bytes.
- `AB@EE-DEADLINE`: 8 bytes.
- `AB@EE-ADDRESS`: 8 bytes.
- `AB@EE-BYTE`: 8 bytes.
- `AB@EE-MODE`: 8 bytes.

## Tag 7 (header offset 169516, payload 200 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- 25 u64 values: mode, column, page, column-start, column-end, page-start, page-end, start-line, offset, on, invert, segment-remap, COM-reverse, all-on, contrast, pump, clock, precharge, COM-pins, VCOMH, command, remaining-arguments, argument-index, argument0, reserved zero.

## Tag 8 (header offset 169722, payload 6 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@GPIO-LEDS`: 1 byte.
- Effective PIN B/C/D/E/F, one u8 each. LED bits 0 through 4 represent R, G, B, TX and RX in that order. A set bit means lit.

## Tag 9 (header offset 169734, payload 19288 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- `AB@SOUND-LAST`: 8 bytes.
- `AB@SOUND-PHASE`: 8 bytes.
- `AB@SOUND-AREA`: 8 bytes.
- `AB@SOUND-LEVEL`: 8 bytes.
- `AB@SOUND-GENERATED`: 8 bytes.
- `AB@SOUND-DRAINED`: 8 bytes.
- `AB@SOUND-HASH`: 8 bytes.
- `AB@SOUND-MAX`: 8 bytes.
- `AB@SOUND-FULL`: 8 bytes.
- `AB@SOUND-UNDERRUNS`: 8 bytes.
- `AB@SOUND-COUNT`: 8 bytes.
- Final 19200 bytes — s16LE queue in read order with zero-filled unused slots. Omit the physical head. AREA and LEVEL are two’s complement s64 values. Other counters are u64. FULL counts automatic drains of full chunks. UNDERRUNS is always 0 in headless mode. DRAINED and HASH cover only automatically drained data (FNV-1a32 in s16LE byte order). The caller owns samples taken by AB-PCM-READ.

## Tag 10 (header offset 189028, payload 4 bytes)

The u16 tag and u32 length precede these fields in the order shown.

- USB transmission count (u32), followed by cycle (u64), endpoint (u8) and byte (u8) for each record. At this stage USB transmission was planned for a later task, so count=0 and length=4. Preserve this order and these widths in later implementations.

Field widths and order are fixed within a version. An unknown or duplicate tag, invalid length or trailing bytes cause a comparison error. The initial stop field is a u8 flag (0/1). Tag 1 stores the specific stop reason as s64. The test independently decodes and re-encodes the wire image to check a round trip. Saving and restoring machine state is a separate operation.

Unless explicitly encoded as 0/1, Forth flags use 0/FF for u8 and 0/FFFFFFFFFFFFFFFF for u64. Signed 64-bit values use two’s complement. All other values are unsigned within their field width.

## 1487 — Integrating USB transmission records

The implementation now uses the format defined in version 1, tag 10. With count=0 the size is 189034 bytes in version 1 and 189038 bytes in version 2.
Each transmission adds 10 bytes for cycle (u64LE), endpoint (u8) and byte (u8).
Required capacity is 189038 + 10 × count. A short buffer triggers -4307 before writing.
The existing data region stores USB state registers. The implementation creates no actual endpoint banks or FIFOs.

## Tag 11 (1700, only with FX memory, 332-byte payload)

This tag follows tag 10 and adds 338 bytes. Without FX, the size and contents remain unchanged.

- `AB@FX-COMMAND`, `AB@FX-N`, `AB@FX-ADDRESS`, `AB@FX-BUSY`, `AB@FX-WEL`, `AB@FX-SLEEP`, `AB@SPI-FX`, `AB@SPI-FX-BYTE`, `AB@SPI-MISO`: 8 bytes each. COMMAND is s64 (-1 = awaiting a command, -2 = ignoring input).
- FNV-1a32 of the numbers and contents of modified 4 KiB sectors, 4 bytes.
- `AB@FX-PAGE`: 256 bytes.
