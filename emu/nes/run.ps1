[CmdletBinding()]
param(
    [string]$Game,
    [string]$State,
    [string]$LoadState,
    [string]$Sigma = 'sigma',
    [switch]$Help
)
$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$sigmaExecutable = (Get-Command $Sigma -ErrorAction Stop).Source
$arguments = [Collections.Generic.List[string]]::new()
$arguments.Add('emu/nes/play.fs')
if ($Help) {
    $arguments.Add('--help')
} else {
    if (-not $Game) { throw 'Specify -Game FILE.nes (or FILE.zip), or use -Help.' }
    $arguments.Add([IO.Path]::GetFullPath($Game, (Get-Location).Path))
    foreach ($entry in @(@('--state', $State), @('--load-state', $LoadState))) {
        if ($entry[1]) {
            $arguments.Add($entry[0])
            $arguments.Add([IO.Path]::GetFullPath($entry[1], (Get-Location).Path))
        }
    }
}
Push-Location $repositoryRoot
try {
    & $sigmaExecutable @arguments
    if ($LASTEXITCODE -ne 0) { throw "NES exited with code $LASTEXITCODE" }
} finally { Pop-Location }
