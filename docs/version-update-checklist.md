# Version update checklist

English · [日本語](version-update-checklist.ja.md) · [Index](README.md)

The root `VERSION` file is the authoritative product version. `build.zig` embeds it in the executable for the startup banner (`FORTH/Sigma version  MIT License`). `scripts/build-installer.ps1` reads it and passes it to Inno Setup for the product information and output name. `scripts/build-zip.ps1` and `scripts/build-zip.sh` use it to name ZIP files. These packaging scripts have no independent version argument, keeping the packages consistent with the executable.

## Files to update

- `VERSION` holds the authoritative product version.
- `README.md` and `README.ja.md` show examples of the startup banner and release tag.
- `docs/manual/USER_MANUAL.md` and `docs/manual/USER_MANUAL.ja.md` show the startup banner and the `start` line (`"version"`) in the sample log.
- `docs/manual/DEBUGGING.md` and `docs/manual/DEBUGGING.ja.md` show the startup banner and the `start` line (`"version"`) in the sample log.
- `src/core/debug_log.zig` contains the `start` line in the sample log in the opening comment.
- `CHANGELOG.md` needs a heading for the version (`## [version] - date`) and a link at the end.
- `docs/plans/DEVELOPMENT_SCHEDULE.md` records the version update and the changes made.
- `docs/development/HANDOFF.md` and `docs/development/HANDOFF.ja.md` record the current version and update status. Preserve the version numbers of earlier test targets.

Preserve version numbers in historical change records and measurements. The installer, release scripts and `build.zig` read `VERSION`, so avoid adding hardcoded versions.

- `docs/measurements/SIZE_SPEED_MEASUREMENT.md` records the measured version. Preserve it during version updates.
- `docs/measurements/2026-11-17-size-speed.json` records the same version in the raw measurement data. Keep this historical value unchanged.
- `tests/scripts/debug-outputs/macos.json`, `tests/scripts/debug-outputs/windows.json` and `tests/scripts/debug-outputs/linux.json` contain captured debugging output from each OS. The startup banner and `start` log line include the version at capture time. Preserve it during version updates. When capturing again, use builds from the same commit for all 3 platforms.
- `tests/scripts/debug-outputs/README.md` and `tests/scripts/debug-outputs/README.ja.md` list the OS and version used for each of those 3 captures. Update the versions in these tables only when repeating the captures.

- `docs/measurements/2026-11-20-size-speed.json` includes the version at measurement time. Keep the historical value unchanged.
- `docs/measurements/2026-11-20-snes-dsp-native.json` contains the version in `check-docs.py` output saved when measuring native SNES DSP computation. Keep the measured version unchanged.
- `docs/measurements/2026-11-22-macos-zip-acceptance.json` records the version used for macOS ZIP acceptance. Keep it unchanged.
- `docs/measurements/2026-11-22-linux-zip-acceptance.json` records the version used for Linux ZIP acceptance. Keep it unchanged.
- `docs/measurements/2026-11-22-apple2-audio-macos-acceptance.json` records the version used for Apple II audio acceptance on Mac. Keep it unchanged.
- `docs/measurements/2026-11-28-size-speed.json` records size and speed measurements for 0.13.0. Keep this historical version unchanged.
- `docs/measurements/2026-12-08-size-speed.json` records size and speed measurements for 0.14.0. Keep this historical version unchanged. Update the README speed table only after repeating the measurements.
- `docs/measurements/2026-12-09-size-speed.json` records size and speed measurements for 0.15.0. Keep this historical version unchanged. Update the README size and speed tables only after repeating the measurements.
- `docs/measurements/2026-12-22-size-speed.json` records size and speed measurements for 0.15.7. Keep this historical version unchanged.
- `docs/measurements/2027-01-02-size-speed.json` records size and speed measurements for 0.16.1, the source of the README size and speed tables. Keep this historical version unchanged. Update the README tables only after repeating the measurements.
- `docs/manual/FORTH_STYLE.md` and `docs/manual/FORTH_STYLE.ja.md` record the version used for the performance tables. Update it only after repeating the measurements.
- `docs/emu/6502/README.md` and `docs/emu/6502/README.ja.md` record the version used for timing. Update it only after repeating the measurements.
- `docs/measurements/EMULATOR_CPU_RESULTS.md`, `experiments/fusion/README.md`, `experiments/constant-literal/README.md`, `experiments/slow-words/README.md` and `docs/design/DECISIONS.md` record the versions measured. Preserve these historical values.
- `docs/emu/nes/README.md` and `docs/emu/nes/README.ja.md` record the version used for timing. Update it only after repeating the measurements.
- `docs/plans/EMULATOR_CPU_PLAN.md` records the versions used to measure the prototype and compare `EXECUTE`. Preserve these historical values.
- `docs/design/LOGO_TURTLE_STUDY.md`, `docs/plans/MEMORY_AND_GRAPHICS_PLAN.md`, `docs/validation/TASK_CONTROL_CONFIG_MATRIX.md`, `docs/measurements/VM_MEMORY_ACCESS_INVESTIGATION.md` and `docs/measurements/VM_STACK_CHECK_INVESTIGATION.md` record the versions used to check behavior or generated code on 2026-12-31. Preserve these historical values.
- `docs/development/IMPLEMENTATION.md` and `src/fma/README.md` refer to Zig version 0.16.0. Leave this version unchanged when updating Sigma.

## At release time

- [ ] Set `VERSION` to the version number to publish.
- [ ] Run `python scripts/check-docs.py` and verify `findings: 0`. The script checks the source against documentation for builtins added since the previous tag (HELP and the compatibility list), new options (user manual and changelog), all builtins (user manual text and registered word list), the structure of the English and Japanese editions and the locations of version numbers.
- [ ] Match the count in the user manual's registered word list to the count from `sigma -e "WORDS BYE"`. Check that the section on unimplemented features no longer lists words already implemented.
- [ ] Search for and reread passages listing related items, such as descriptions of build flags that disable features (`-Ddebug=false` and similar options), lists of test files and table row names. The script skips these checks. Verify each description of a reduced build by building and running it.
- [ ] Decide on the public version number and tag name. Create and push the tag only when explicitly requested separately.
- [ ] Check the installer name and product information produced by `scripts/build-installer.ps1`.
- [ ] Check that the full Windows ZIP and installer include `SDL3.dll` and `SDL3-LICENSE.txt` and that the FORTH 2012 packages omit both. When changing the SDL version, update the version and SHA256 in `scripts/install-gamepad-runtime.ps1` and revise `THIRD_PARTY_NOTICES.md`.
- [ ] For signed packages, check `CODESIGN_CERT` and use `scripts/build-installer.ps1 -Sign`. The signature includes a timestamp. The default server is `http://timestamp.digicert.com`, configurable with `CODESIGN_TIMESTAMP_URL`. Run `Get-AuthenticodeSignature` on the signed executable and verify that `TimeStamperCertificate` is present.
- [ ] Before publication, update the README, changelog and compatibility information for any version-specific changes.
- [ ] When explicitly requested, create and push a tag consisting of `v` followed by the value of `VERSION`, for example `v0.1.0`. Pushing the tag triggers the Release workflow in GitHub Actions. You can also start it manually via Actions > Release > Run workflow. Download each OS's ZIP from the workflow artifacts. A tag-triggered build fails if the tag disagrees with `VERSION`.
- [ ] After all jobs for a tag matching VERSION pass, CI creates the GitHub Release and publishes 2 Linux x86_64 ZIPs (full and FORTH 2012 profiles), 2 amd64 Debian packages (`sigma_version_amd64.deb` and `sigma-forth2012_version_amd64.deb`) and a SHA256 file. ZIPs for other targets and the arm64 Debian packages remain in the Actions artifacts. For the 2 Windows editions (`sigma-version-windows-x86_64.zip` and `sigma-version-windows-x86_64-forth2012.zip`), attach the signed ZIPs produced with `scripts/build-zip.ps1 -Sign`. The Windows artifacts from CI are unsigned. `build-zip.ps1` derives the filenames from `VERSION`.
- [ ] On macOS, build first with `scripts/build-release.sh`. Both the ZIP and PKG use this build. Use `scripts/sign-and-notarize-macos.sh` to create a signed and notarized arm64 PKG (`dist/pkg/sigma-version-macos-arm64.pkg`) and add it to the release. This script also reads `VERSION` and accepts an override via `--version`. Finally, check that Gatekeeper (`spctl`) reports `Notarized Developer ID`.
- [ ] CI builds Linux Debian packages with `scripts/build-deb.sh`. Use the same script locally to produce `dist/deb/sigma_version_architecture.deb` and `dist/deb/sigma-forth2012_version_architecture.deb`. The script also reads `VERSION` and fails if the packaged command reports a different version.
- [ ] Verify that the updated source and generated artifacts agree on the version number, including the first line shown when starting without arguments.

## When adding version information to another file

- [ ] Update this checklist to list the new hardcoded version locations.
- [ ] Check how the value passes between `VERSION`, `README.md`, `installer/sigma.iss` and the release build scripts.
