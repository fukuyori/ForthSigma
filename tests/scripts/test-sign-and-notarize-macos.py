#!/usr/bin/env python3
"""Exercise the macOS packaging flow with local stand-ins for signing/build tools."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
MOCK = r'''import json, os
from pathlib import Path
import shutil, sys
import xml.etree.ElementTree as ET
name = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ['MOCK_LOG'], 'a') as log:
    log.write(json.dumps([name, *args]) + '\n')
def option(key):
    return args[args.index(key) + 1]
if name == 'zig':
    binary = Path(option('--prefix')) / 'bin/sigma'
    binary.parent.mkdir(parents=True, exist_ok=True)
    # The second command is the library check: it answers only when started through
    # the link of the package, from another directory, with `include` beside the
    # file the link names.
    binary.write_text('#!/bin/bash\n'
                      'if [[ "$#" == 2 && "$1" == -e && "$2" == "REQUIRE msx-sound.fs .( LIBRARY-OK) BYE" ]]; then\n'
                      '    [[ -L "$0" && ! -e include && -z "${MOCK_LIBRARY_FAIL:-}" ]] || exit 8\n'
                      '    here=$(cd "$(dirname "$0")/$(dirname "$(readlink "$0")")" && pwd)\n'
                      '    [[ -f "$here/include/msx-sound.fs" ]] || exit 8\n'
                      '    printf "LIBRARY-OK"; exit 0\n'
                      'fi\n'
                      # The gamepad check, which the script makes on a Mac that has SDL3.
                      'if [[ "$#" == 2 && "$1" == -e && "$2" == "REQUIRE-GRAPHICS ALSO GRAPHICS GAMEPAD-POLL . BYE" ]]; then\n'
                      '    printf "0 "; exit 0\n'
                      'fi\n'
                      '[[ "$#" == 2 && "$1" == -e && "$2" == "1 2 + . BYE" ]] || exit 9\n'
                      'printf "3 "\nexit "${MOCK_SMOKE_EXIT:-0}"\n')
    binary.chmod(0o755)
elif name == 'lipo':
    if args[0] == '-archs':
        print('arm64 x86_64')
    else:
        shutil.copy2(args[1], option('-output'))
elif name == 'uname':
    print({'-s': 'Darwin', '-m': 'arm64'}[args[0]])
elif name == 'security':
    print('1) ABC "Developer ID Application: Test"')
    print('2) DEF "Developer ID Installer: Test"')
elif name == 'pkgbuild':
    if os.environ.get('MOCK_PKG_FAIL'):
        sys.exit(1)
    root = Path(option('--root'))
    files = sorted(str(p.relative_to(root)) for p in root.rglob('*') if p.is_file())
    command = 'sigma-forth2012' if option('--identifier').endswith('.forth2012') else 'sigma'
    if os.environ['MOCK_CHECK_MODES'] == '1':
        assert (root / f'usr/local/bin/{command}').stat().st_mode & 0o777 == 0o755
    examples = root / f'usr/local/share/doc/{command}/examples'
    library = root / f'usr/local/lib/{command}'
    if command == 'sigma':
        assert examples.is_dir()
        # The command is a relative link to the executable beside `include`.
        assert os.readlink(root / 'usr/local/bin/sigma') == '../lib/sigma/sigma'
        assert not (library / 'sigma').is_symlink()
        if os.environ['MOCK_CHECK_MODES'] == '1':
            assert examples.stat().st_mode & 0o777 == 0o755
            assert all(p.stat().st_mode & 0o777 == 0o644 for p in examples.glob('*.fs'))
            for p in (library / 'include').rglob('*'):
                assert p.stat().st_mode & 0o777 == (0o755 if p.is_dir() else 0o644), p
    else:
        assert not examples.exists()
        assert not library.exists()
        assert not (root / f'usr/local/bin/{command}').is_symlink()
    Path(args[-1]).write_text(json.dumps({'files': files, 'version': option('--version')}))
elif name == 'productbuild':
    distribution = ET.parse(option('--distribution')).getroot()
    ref = distribution.find('pkg-ref')
    component = Path(option('--package-path')) / ref.text
    manifest = json.loads(component.read_text())
    manifest['architectures'] = distribution.find('options').attrib['hostArchitectures']
    assert manifest['version'] == ref.attrib['version']
    Path(args[-1]).write_text(json.dumps(manifest))
elif name == 'xcrun':
    if args == ['--sdk', 'macosx', '--show-sdk-path']:
        print(os.environ['TMPDIR'])
    elif args[:2] == ['notarytool', 'history']:
        if os.environ.get('MOCK_HISTORY_FAIL') or option('--keychain-profile') != 'sigma':
            print('Network or authentication error', file=sys.stderr)
            sys.exit(1)
    elif args[:2] == ['notarytool', 'submit']:
        print(json.dumps({'id': 'test-submission', 'status': os.environ.get('MOCK_NOTARY_STATUS', 'Accepted')}))
    elif args[:2] == ['notarytool', 'log']:
        print('Test rejection log')
    elif args[:2] != ['stapler', 'staple']:
        sys.exit('Unexpected xcrun call')
elif name == 'cp':
    # macOS cp -X is not available on Linux, where these stand-in tests also run.
    assert args.pop(0) == '-X'
    destination = Path(args[-1])
    for source in args[:-1]:
        shutil.copyfile(source, destination / Path(source).name if destination.is_dir() else destination)
'''


class PackageTests(unittest.TestCase):
    def setUp(self):
        workspace = ROOT / '.work'
        workspace.mkdir(exist_ok=True)
        temporary = tempfile.TemporaryDirectory(prefix='pkg-test-', dir=workspace)
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / 'repository with spaces'
        (self.root / 'scripts').mkdir(parents=True)
        (self.root / 'docs/manual').mkdir(parents=True)
        for filename in ['scripts/sign-and-notarize-macos.sh', 'scripts/build-release.sh', 'scripts/release-builds.sh', 'build.zig', 'scripts/sigma-macos.entitlements', 'VERSION', 'LICENSE',
                         'THIRD_PARTY_NOTICES.md', 'README.md', 'docs/manual/USER_MANUAL.md', 'scripts/emu-files.txt']:
            shutil.copy2(ROOT / filename, self.root / filename)
        shutil.copytree(ROOT / 'examples', self.root / 'examples')
        # The libraries and the emulators of the full package: include/*.fs and the
        # files the patterns of scripts/emu-files.txt name.
        self.libraries = [f'include/{p.name}' for p in (ROOT / 'include').glob('*.fs')]
        patterns = (ROOT / 'scripts/emu-files.txt').read_text().split()
        self.emulators = [str(p.relative_to(ROOT)) for pattern in patterns for p in ROOT.glob(pattern)]
        self.assertTrue(self.libraries and self.emulators)
        for filename in self.libraries + self.emulators:
            (self.root / filename).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ROOT / filename, self.root / filename)
        self.script = self.root / 'scripts/sign-and-notarize-macos.sh'
        self.tools = self.root / 'tools'
        self.tools.mkdir()
        mock = self.tools / 'mock'
        mock.write_text(f'#!{sys.executable}\n' + MOCK)
        mock.chmod(0o755)
        # WSL's Windows mounts may not store POSIX permission bits.
        check_modes = mock.stat().st_mode & 0o777 == 0o755
        for name in ['zig', 'lipo', 'uname', 'security', 'pkgbuild', 'productbuild',
                     'codesign', 'pkgutil', 'xattr', 'xcrun', 'spctl', 'cp']:
            (self.tools / name).symlink_to(mock.name)
        self.log = self.root / 'calls.jsonl'
        self.tmp = self.root / 'tmp'
        self.tmp.mkdir()
        self.env = {key: value for key, value in os.environ.items() if not key.startswith('SIGMA_')}
        self.env.update(PATH=str(self.tools) + os.pathsep + os.environ['PATH'],
                        MOCK_LOG=str(self.log), TMPDIR=str(self.tmp),
                        MOCK_CHECK_MODES='1' if check_modes else '0')
        # The packaging script takes the builds of build-release.sh.
        (self.root / 'src').mkdir()
        (self.root / 'src/main.zig').write_text('')
        self.build_release()
        self.built = self.calls('zig')
        # For the packages with x86_64, which the default build leaves out.
        self.build_release('--platform', 'macos-x86_64')
        self.log.unlink()

    def build_release(self, *args):
        subprocess.run(['bash', str(self.root / 'scripts/build-release.sh'), *args], cwd=self.root,
                       env=self.env, check=True, capture_output=True, timeout=30)

    def run_script(self, *args, cwd=None, **env):
        return subprocess.run(['bash', str(self.script), *args], cwd=cwd or self.root,
                              env={**self.env, **env}, text=True, capture_output=True, timeout=30)

    def calls(self, name=None):
        calls = [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []
        # The SDK probe precedes every build; notarization assertions concern only
        # the notarytool/stapler calls.
        return [call for call in calls if (name is None or call[0] == name)
                and call[1:] != ['--sdk', 'macosx', '--show-sdk-path']]

    def test_signed_packages_for_both_variants(self):
        result = self.run_script('--arch', 'universal', '--variant', 'both', '--skip-notarize')
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        packages = sorted((self.root / 'dist/pkg').glob('*.pkg'))
        self.assertEqual(len(packages), 2)
        for package in packages:
            manifest = json.loads(package.read_text())
            command = 'sigma-forth2012' if package.stem.endswith('-forth2012') else 'sigma'
            docs = f'usr/local/share/doc/{command}'
            examples = ([f'{docs}/examples/{p.name}' for p in (ROOT / 'examples').glob('*.fs')]
                        if command == 'sigma' else [])
            self.assertEqual(manifest['architectures'], 'arm64,x86_64')
            # The full package: the executable beside `include`, where the default
            # FPATH looks, with the libraries and include/emu.
            library = ([f'usr/local/lib/sigma/sigma',
                        *(f'usr/local/lib/sigma/{name}' for name in self.libraries),
                        *(f'usr/local/lib/sigma/include/{name}' for name in self.emulators)]
                       if command == 'sigma' else [])
            self.assertEqual(manifest['files'], sorted([
                f'usr/local/bin/{command}', f'{docs}/LICENSE',
                f'{docs}/README.md', f'{docs}/THIRD_PARTY_NOTICES.md',
                *examples, *library]))
            if command == 'sigma':
                self.assertIn('usr/local/lib/sigma/include/msx-sound.fs', manifest['files'])
                self.assertIn('usr/local/lib/sigma/include/emu/nes/play.fs', manifest['files'])
        self.assertEqual(self.calls('zig'), [])
        self.assertEqual(len(self.calls('codesign')), 4)
        self.assertTrue(all('--timestamp' in call for call in self.calls('productbuild')))
        self.assertEqual(self.calls('xcrun'), [])
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_notarization_and_gatekeeper(self):
        result = self.run_script('--arch', 'arm64', '--variant', 'full')
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        calls = self.calls('xcrun')
        self.assertEqual([call[1:3] for call in calls], [
            ['notarytool', 'history'], ['notarytool', 'history'],
            ['notarytool', 'submit'], ['stapler', 'staple']])
        self.assertIn('sigma', calls[2])
        self.assertEqual(len(self.calls('spctl')), 1)

    def test_profile_probe_failures_stop_before_build(self):
        result = self.run_script(MOCK_HISTORY_FAIL='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('no notarization credentials', result.stderr)
        self.assertEqual(self.calls('zig'), [])
        self.assertEqual(len(self.calls('xcrun')), 3)

    def test_rejected_submission_fetches_log_without_stapling(self):
        result = self.run_script('--profile', 'test-profile', MOCK_NOTARY_STATUS='Invalid')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual([call[1:3] for call in self.calls('xcrun')], [
            ['notarytool', 'submit'], ['notarytool', 'log']])
        self.assertEqual(self.calls('spctl'), [])

    def test_missing_option_values_fail_clearly(self):
        for option in ['--version', '--arch', '--variant', '--identity', '--installer-identity',
                       '--profile', '--apple-id', '--team-id', '--password']:
            for tail in [[], [''], ['--skip-notarize']]:
                with self.subTest(option=option, tail=tail):
                    result = self.run_script(option, *tail)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(f'{option} needs a value', result.stderr)
        self.assertEqual(self.calls(), [])

    def test_nonzero_smoke_exit_prevents_packaging_even_with_matching_output(self):
        result = self.run_script('--skip-notarize', MOCK_SMOKE_EXIT='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('signed binary does not run', result.stderr)
        self.assertEqual(self.calls('pkgbuild'), [])

    def test_missing_libraries_prevent_packaging(self):
        result = self.run_script('--variant', 'full', '--skip-notarize', MOCK_LIBRARY_FAIL='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('does not find its libraries', result.stderr)
        self.assertEqual(self.calls('pkgbuild'), [])
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_unmatched_emulator_pattern_prevents_packaging(self):
        with open(self.root / 'scripts/emu-files.txt', 'a') as patterns:
            patterns.write('emu/none/*.fs\n')
        result = self.run_script('--variant', 'full', '--skip-notarize')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no file matches 'emu/none/*.fs'", result.stderr)
        self.assertEqual(self.calls('pkgbuild'), [])

    def test_package_failure_removes_staging_root(self):
        result = self.run_script('--skip-notarize', MOCK_PKG_FAIL='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(self.calls('pkgbuild')), 1)
        self.assertEqual(self.calls('productbuild'), [])
        self.assertEqual(list(self.tmp.iterdir()), [])

    def test_other_architecture_skips_execution_check(self):
        result = self.run_script('--arch', 'x86_64', '--variant', 'full', '--skip-notarize', MOCK_SMOKE_EXIT='1')
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn('Skipping execution check', result.stdout)
        self.assertEqual(self.calls('zig'), [])

    def test_release_build_covers_the_packages(self):
        targets = [next(a for a in call if a.startswith('-Dtarget=')) for call in self.built]
        # Two profiles for packaging, then the same in dist/release; arm64 only.
        self.assertEqual(targets, ['-Dtarget=aarch64-macos.11.0'] * 4)
        self.assertTrue(all('--sysroot' in call for call in self.built))
        # The default package needs no x86_64 build.
        for directory in (self.root / 'dist/build').glob('macos-x86_64*'):
            shutil.rmtree(directory)
        result = self.run_script('--skip-notarize')
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertEqual(sorted(p.name.split('-macos-')[1] for p in (self.root / 'dist/pkg').glob('*.pkg')),
                         ['arm64-forth2012.pkg', 'arm64.pkg'])

    def assert_stops_before_signing(self, message, **env):
        result = self.run_script('--skip-notarize', **env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr)
        self.assertIn('build-release.sh', result.stderr)
        self.assertEqual(self.calls('codesign'), [])

    def test_missing_build_stops(self):
        shutil.rmtree(self.root / 'dist/build/macos-arm64-forth2012')
        self.assert_stops_before_signing('there is no build in dist/build/macos-arm64-forth2012')

    def test_build_older_than_a_source_stops(self):
        later = (self.root / 'dist/build/macos-arm64/build-target').stat().st_mtime + 100
        os.utime(self.root / 'src/main.zig', (later, later))
        self.assert_stops_before_signing('src/main.zig is newer than the build')

    def test_build_for_another_macos_stops(self):
        self.assert_stops_before_signing('not aarch64-macos.12.0', SIGMA_MACOS_MIN='12.0')

    def test_help_from_scripts_directory(self):
        result = subprocess.run(['bash', './sign-and-notarize-macos.sh', '--help'],
                                cwd=self.script.parent, env=self.env,
                                text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('--skip-notarize', result.stdout)
        self.assertIn('dist/pkg/sigma-', result.stdout)


if __name__ == '__main__':
    unittest.main()
