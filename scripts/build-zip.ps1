[CmdletBinding()]
param(
    [string] $OutputDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) 'dist\zip'),
    # Both makes the full ZIP and the Forth 2012 profile ZIP; either can be selected.
    [ValidateSet('Both', 'Full', 'Forth2012')]
    [string] $Variant = 'Both',
    [switch] $Sign
)

# Builds the Windows x86_64 ZIPs that .github/workflows/release.yml makes,
# sigma-VERSION-windows-x86_64.zip and sigma-VERSION-windows-x86_64-forth2012.zip, and
# signs the executables with -Sign. The full ZIP also holds the example programs
# (examples\*.fs), some of which use graphics or audio, and SDL3.dll for gamepads, which
# the CI ZIP does not hold.

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
# The version is always VERSION's, which the executable is built with too, so that the
# names of the packages and the executable inside them agree.
$versionFile = Join-Path $repositoryRoot 'VERSION'
$Version = (Get-Content -LiteralPath $versionFile -Raw).Trim()
if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid version '$Version' in $versionFile. Expected MAJOR.MINOR.PATCH."
}

if ($Sign -and [string]::IsNullOrWhiteSpace($env:CODESIGN_CERT)) {
    throw 'Set CODESIGN_CERT to the signing certificate subject before using -Sign.'
}

$releaseDirectory = Join-Path $repositoryRoot '.work\zip-release'
$forth2012ReleaseDirectory = Join-Path $repositoryRoot '.work\zip-release-forth2012'
$outputPath = [IO.Path]::GetFullPath($OutputDirectory, (Get-Location).Path)
$releaseScript = Join-Path $PSScriptRoot 'build-release.ps1'

# SDL3.dll reads the gamepads. It goes beside the executable of the full version, unchanged
# and with its license; the Forth 2012 profile has no gamepad words. The script checks the
# SHA256 of the official archive. It comes first, so that a failed download stops early.
$sdlDirectory = Join-Path $repositoryRoot '.work\sdl3-runtime'
if ($Variant -ne 'Forth2012') {
    & (Join-Path $PSScriptRoot 'install-gamepad-runtime.ps1') -Architecture x64 -DestinationDirectory $sdlDirectory | Out-Null
    foreach ($name in 'SDL3.dll', 'SDL3-LICENSE.txt') {
        if (-not (Test-Path -LiteralPath (Join-Path $sdlDirectory $name) -PathType Leaf)) {
            throw "The SDL runtime file is missing: $name"
        }
    }
}

# The same target as the CI build.
$releaseParameters = @{
    OutputDirectory        = $releaseDirectory
    Forth2012OutputDirectory = $forth2012ReleaseDirectory
    Target                 = 'x86_64-windows-gnu'
    Variant                = $Variant
}
if ($Sign) {
    $releaseParameters.Sign = $true
}
& $releaseScript @releaseParameters | Out-Null

$packages = @()
if ($Variant -ne 'Forth2012') {
    $packages += @{ Name = "sigma-$Version-windows-x86_64"; Directory = $releaseDirectory; Examples = $true; Sdl = $true }
}
if ($Variant -ne 'Full') {
    $packages += @{ Name = "sigma-$Version-windows-x86_64-forth2012"; Directory = $forth2012ReleaseDirectory; Examples = $false; Sdl = $false }
}

$examplesDirectory = Join-Path $repositoryRoot 'examples'
$exampleFiles = @(Get-ChildItem -LiteralPath $examplesDirectory -Filter '*.fs' -File | Sort-Object Name)
if ($exampleFiles.Count -eq 0) {
    throw "No example programs in $examplesDirectory"
}
# The libraries (include\*.fs) go in every ZIP: they hold words, not demos.
$includeDirectory = Join-Path $repositoryRoot 'include'
$includeFiles = @(Get-ChildItem -LiteralPath $includeDirectory -Filter '*.fs' -File | Sort-Object Name)
if ($includeFiles.Count -eq 0) {
    throw "No libraries in $includeDirectory"
}

New-Item -ItemType Directory -Path $outputPath -Force | Out-Null
$stagingRoot = Join-Path $repositoryRoot '.work\zip-staging'
foreach ($package in $packages) {
    $executablePath = Join-Path $package.Directory 'bin\sigma.exe'
    if (-not (Test-Path -LiteralPath $executablePath -PathType Leaf)) {
        throw "Windows release executable is missing: $executablePath"
    }

    # The ZIP holds one folder with the executable and the same documents as the CI ZIP.
    $packageName = $package.Name
    $packageDirectory = Join-Path $stagingRoot $packageName
    if (Test-Path -LiteralPath $stagingRoot) {
        Remove-Item -LiteralPath $stagingRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $packageDirectory -Force | Out-Null
    $files = @(
        $executablePath,
        (Join-Path $repositoryRoot 'LICENSE'),
        (Join-Path $repositoryRoot 'THIRD_PARTY_NOTICES.md'),
        (Join-Path $repositoryRoot 'README.md')
    )
    if ($package.Sdl) {
        $files += (Join-Path $sdlDirectory 'SDL3.dll'), (Join-Path $sdlDirectory 'SDL3-LICENSE.txt')
    }
    foreach ($file in $files) {
        Copy-Item -LiteralPath $file -Destination $packageDirectory
    }
    # The example programs go in a folder examples, as README.md names them
    # (sigma.exe examples\hopper.fs).
    if ($package.Examples) {
        $packageExamples = Join-Path $packageDirectory 'examples'
        New-Item -ItemType Directory -Path $packageExamples -Force | Out-Null
        foreach ($example in $exampleFiles) {
            Copy-Item -LiteralPath $example.FullName -Destination $packageExamples
        }
    }

    if ($package.Examples) {
        $packageInclude = Join-Path $packageDirectory 'include'
        New-Item -ItemType Directory -Path $packageInclude -Force | Out-Null
        foreach ($library in $includeFiles) {
            Copy-Item -LiteralPath $library.FullName -Destination $packageInclude
        }
        # The emulators go there too: FPATH finds emu/... from any directory.
        foreach ($pattern in (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'emu-files.txt'))) {
            $emulatorFiles = @(Get-ChildItem -Path (Join-Path $repositoryRoot $pattern) -File)
            if ($emulatorFiles.Count -eq 0) {
                throw "No files for $pattern"
            }
            $packageEmulator = Join-Path $packageInclude (Split-Path -Parent $pattern)
            New-Item -ItemType Directory -Path $packageEmulator -Force | Out-Null
            foreach ($emulatorFile in $emulatorFiles) {
                Copy-Item -LiteralPath $emulatorFile.FullName -Destination $packageEmulator
            }
        }
    }

    $zipPath = Join-Path $outputPath "$packageName.zip"
    Compress-Archive -LiteralPath $packageDirectory -DestinationPath $zipPath -Force
    Remove-Item -LiteralPath $stagingRoot -Recurse -Force

    $hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
    Write-Output $zipPath
    Write-Output "SHA256 $hash"
}
