"""Quick-state continuation, restart, input handlers, and failure isolation for mappers 0..4.

Run at the repository root: python emu/nes/tests/test_state.py SIGMA
All generated data stays under emu/nes/build-state.
"""
import argparse
import hashlib
import json
import random
import struct
import subprocess
import time
import zlib
import zipfile
from pathlib import Path

from compare_rom import program

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'emu/nes/build-state/state-tests'
WORKER = 'INCLUDE emu/nes/tests/state-worker.fs'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('sigma')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    report = {'cases': []}

    def relative(path):
        return path.relative_to(ROOT).as_posix()

    def run(code, expect=0):
        completed = subprocess.run([args.sigma, '-e', WORKER, '-e', f': RUN-STATE-TEST {code} ; RUN-STATE-TEST'], cwd=ROOT,
                                   capture_output=True, text=True, timeout=90)
        if completed.returncode != expect:
            raise AssertionError(completed.stdout + completed.stderr)
        return completed.stdout

    def load(path):
        return f'S" {relative(path)}" LOAD-GAME '

    def save(path):
        return f'S" {relative(path)}" NES-STATE-SAVE '

    def restore(path):
        return f'S" {relative(path)}" NES-STATE-LOAD '

    # Exercise two programs per mapper, including CHR RAM and ROM, MMC1/MMC3 IRQ/bank switching,
    # DMC, sprite DMA, controller latches, and partial APU samples from the existing random ROM maker.
    for mapper in range(5):
        for sample in range(2):
            seed = 950000 + mapper * 100 + sample
            rom = OUT / f'mapper{mapper}-{sample}.nes'
            rom.write_bytes(program(random.Random(seed), mapper))
            start = OUT / f'mapper{mapper}-{sample}.nss'
            forward = OUT / f'mapper{mapper}-{sample}-forward.nss'
            resumed = OUT / f'mapper{mapper}-{sample}-resumed.nss'
            restarted = OUT / f'mapper{mapper}-{sample}-restarted.nss'
            source_hash = hashlib.sha256(rom.read_bytes()).hexdigest()
            code = load(rom) + '5 STATE-FRAMES ' + save(start)
            # Different input after the save, then exactly the same input after restoration.
            continuation = '165 BUTTONS ! 90 BUTTONS CELL+ ! 8 STATE-FRAMES '
            code += continuation + save(forward)
            code += 'RAM 32768 204 FILL CHR-RAM? @ IF CHR 8192 85 FILL THEN ' + restore(start)
            code += continuation + save(resumed) + 'DEPTH 0= ASSERT BYE'
            run(code)
            raw_rom = rom.read_bytes()
            prg_at = 16 + (512 if raw_rom[6] & 4 else 0)
            expected_id = zlib.crc32(raw_rom[:16] + raw_rom[prg_at:prg_at + raw_rom[4] * 16384 + raw_rom[5] * 8192])
            assert struct.unpack_from('<I', start.read_bytes(), 16)[0] == expected_id
            assert forward.read_bytes() == resumed.read_bytes(), (mapper, sample, 'same-process')
            run(load(rom) + restore(start) + continuation + save(restarted) + 'DEPTH 0= ASSERT BYE')
            assert forward.read_bytes() == restarted.read_bytes(), (mapper, sample, 'restart')
            assert source_hash == hashlib.sha256(rom.read_bytes()).hexdigest()
            report['cases'].append({'mapper': mapper, 'sample': sample, 'passed': True,
                                    'state_bytes': start.stat().st_size})
            print(f'PASS mapper {mapper}, program {sample}: same-process and separate-process continuation')

    # Generate malformed files, resealing CRCs where structural/range validation is the point.
    start = OUT / 'mapper4-0.nss'
    base = start.read_bytes()

    def seal(data):
        struct.pack_into('<I', data, 8, len(data))
        struct.pack_into('<I', data, 12, zlib.crc32(data[64:]))
        return data

    bad = {'short': base[:20], 'truncated': base[:-1], 'trailing': base + b'x',
           'crc': base[:-1] + bytes([base[-1] ^ 1])}
    version = bytearray(base)
    version[7] = ord('9')
    bad['version'] = version
    identity = bytearray(base)
    identity[16] ^= 1
    bad['rom-id'] = identity
    layout = bytearray(base)
    struct.pack_into('<I', layout, 36, 1)
    bad['layout'] = layout
    register = bytearray(base)
    struct.pack_into('<q', register, 64, 256)
    bad['register'] = seal(register)
    maps_at = len(base) - struct.unpack_from('<I', base, 28)[0] * 1024 - 4096
    bad_map = bytearray(base)
    struct.pack_into('<Q', bad_map, maps_at, 99 << 32)
    bad['map-region'] = seal(bad_map)
    rom_write = bytearray(base)
    struct.pack_into('<Q', rom_write, maps_at + 256 * 8, 2 << 32)
    bad['rom-write-map'] = seal(rom_write)
    too_long = OUT / 'bad-too-large.nss'
    with too_long.open('wb') as stream:
        stream.truncate(8388609)
    for name, data in bad.items():
        (OUT / f'bad-{name}.nss').write_bytes(data)

    code = load(OUT / 'mapper4-0.nes') + restore(start)
    for name in bad:
        code += f'S" {relative(OUT / ("bad-" + name + ".nss"))}" STATE-EXPECT-FAIL '
        code += save(OUT / f'after-{name}.nss')
    code += f'S" {relative(too_long)}" STATE-EXPECT-FAIL ' + save(OUT / 'after-too-large.nss')
    code += f'S" {relative(OUT / "missing.nss")}" STATE-EXPECT-FAIL '
    code += save(OUT / 'after-missing.nss') + 'DEPTH 0= ASSERT BYE'
    run(code)
    for name in [*bad, 'missing', 'too-large']:
        assert base == (OUT / f'after-{name}.nss').read_bytes(), name
    # Wrong game must leave its CPU, memory, mapper, and audio unchanged.
    before = OUT / 'wrong-game-before.nss'
    after = OUT / 'wrong-game-after.nss'
    run(load(OUT / 'mapper4-1.nes') + '4 STATE-FRAMES ' + save(before) +
        f'S" {relative(start)}" STATE-EXPECT-FAIL ' + save(after) + 'DEPTH 0= ASSERT BYE')
    assert before.read_bytes() == after.read_bytes()
    print('PASS malformed states and wrong ROM: current machine unchanged')
    # Load an unrelated cartridge first: ROM allocations and cartridge generation differ.
    changed_layout = OUT / 'different-allocation-order.nss'
    run(load(OUT / 'mapper3-0.nes') + load(OUT / 'mapper4-0.nes') + restore(start) +
        '165 BUTTONS ! 90 BUTTONS CELL+ ! 8 STATE-FRAMES ' + save(changed_layout) + 'BYE')
    assert changed_layout.read_bytes() == (OUT / 'mapper4-0-forward.nss').read_bytes()
    print('PASS restored state after a different cartridge/allocation history')

    # Failed state writes must not replace the ROM or existing state, and must release buffers.
    rom = OUT / 'mapper4-0.nes'
    digest = hashlib.sha256(rom.read_bytes()).hexdigest()
    code = load(rom) + restore(start)
    code += f'S" {relative(rom)}" STATE-EXPECT-SAVE-FAIL '
    code += f'S" {relative(OUT)}" STATE-EXPECT-SAVE-FAIL '
    code += save(OUT / 'after-write-failure.nss') + 'DEPTH 0= ASSERT BYE'
    run(code)
    assert base == (OUT / 'after-write-failure.nss').read_bytes()
    assert hashlib.sha256(rom.read_bytes()).hexdigest() == digest
    assert not Path(str(OUT) + '.tmp').exists()
    print('PASS failed writes: ROM and current state unchanged')

    # Battery files represent the actual disk contents, not the snapshot's old disk baseline.
    battery = OUT / 'battery.nes'
    data = bytearray((OUT / 'mapper0-0.nes').read_bytes())
    data[6] |= 2
    battery.write_bytes(data)
    battery_save = battery.with_suffix('.sav')
    battery_save.write_bytes(bytes([0x11]) * 8192)
    battery_state = battery.with_suffix('.nss')
    code = load(battery) + '34 SAVE-RAM C! ' + save(battery_state)
    code += '51 SAVE-RAM C! SAVE-STORE ' + restore(battery_state)
    code += 'SAVE-RAM C@ 34 = ASSERT SAVED-RAM C@ 51 = ASSERT SAVE-CARTRIDGE @ CARTRIDGES @ = ASSERT '
    code += f'S" {relative(battery_save)}" STATE-EXPECT-SAVE-FAIL SAVE-STORE DEPTH 0= ASSERT BYE'
    run(code)
    assert battery_save.read_bytes()[0] == 34
    assert battery.read_bytes() == data
    print('PASS battery save ownership and restored RAM persistence')

    archive = OUT / 'game.zip'
    with zipfile.ZipFile(archive, 'w', compression=zipfile.ZIP_DEFLATED) as output:
        output.writestr('folder/game.nes', (OUT / 'mapper0-1.nes').read_bytes())
        output.writestr('readme.txt', 'Test fixture')
    archive_hash = hashlib.sha256(archive.read_bytes()).hexdigest()
    code = load(archive) + '3 STATE-FRAMES STATE-NAME S" ' + relative(OUT / 'game.nss') + '" COMPARE 0= ASSERT '
    code += save(OUT / 'zip-start.nss') + '2 STATE-FRAMES ' + save(OUT / 'zip-forward.nss')
    code += restore(OUT / 'zip-start.nss') + '2 STATE-FRAMES ' + save(OUT / 'zip-restored.nss') + 'BYE'
    run(code)
    assert (OUT / 'zip-forward.nss').read_bytes() == (OUT / 'zip-restored.nss').read_bytes()
    assert hashlib.sha256(archive.read_bytes()).hexdigest() == archive_hash
    print('PASS ZIP cartridge identity, default path, and state round trip')

    text = run(load(OUT / 'mapper0-0.nes') + 'STATE-TEST-UI DEPTH 0= ASSERT BYE')
    print(text, end='')
    # Exercise the actual CLI parser and startup restore with scripted host hooks; no window opens.
    cli_rom = OUT / 'mapper4-0.nes'
    cli_code = 'SCRIPT-HOST QUIT-KEY SCRIPT-KEY ! PLAY-ARGUMENT CYCLES @ . STILL @ . NEXT-STEP @ . STATE-NAME TYPE CR BYE'
    completed = subprocess.run([args.sigma, '-e', WORKER, '-e', cli_code, relative(cli_rom),
                                '--load-state', relative(start)], cwd=ROOT,
                               capture_output=True, text=True, timeout=30)
    assert completed.returncode == 0, completed.stdout + completed.stderr
    scalar_count = struct.unpack_from('<I', base, 36)[0]
    values = struct.unpack_from('<' + 'q' * scalar_count, base, 64)
    names = [part.strip() for part in (ROOT / 'emu/nes/state.fs').read_text().split('CREATE STATE-VARS\n', 1)[1].split('HERE STATE-VARS', 1)[0].split(',') if part.strip()]
    expected_line = f'{values[names.index("CYCLES")]} {values[names.index("STILL")]} {values[names.index("NEXT-STEP")]} {relative(start)}'
    assert ' '.join(completed.stdout.splitlines()[-1].split()) == expected_line, completed.stdout
    print('PASS CLI startup restore: CPU clock, audio filter/phase, and quick-state path')
    report['passed'] = True
    report['ended'] = time.strftime('%Y-%m-%dT%H:%M:%S')
    (OUT.parent / 'state-validation.json').write_text(json.dumps(report, indent=2), encoding='utf-8')


if __name__ == '__main__':
    main()
