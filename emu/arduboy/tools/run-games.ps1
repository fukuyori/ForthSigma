# Run sequentially from repository root. AVR execution and framebuffer capture are Forth.
param(
 [ValidateSet('survey','core')][string]$Mode='survey',
 [string]$Output='.work/arduboy/1487/after',
 [string]$Collection='emu/roms/ArduboyCollection',
 [long]$Cycles=48000000,
 [switch]$Resume
)
$ErrorActionPreference='Stop'
if (![IO.Path]::GetFullPath($Output).StartsWith([IO.Path]::GetFullPath('.work/arduboy/1487/'),[StringComparison]::OrdinalIgnoreCase)) { throw 'Output must be under .work/arduboy/1487/' }
New-Item -ItemType Directory -Force $Output | Out-Null
$utf8=[System.Text.UTF8Encoding]::new($false)
function Write-LfText([string]$Path,[string]$Text) {
 [IO.File]::WriteAllText($Path,$Text.Replace("`r`n","`n"),$utf8)
}
# Refuse resume against a different emulator or runner.
function Get-RunFingerprint {
 ((@(Get-ChildItem emu/arduboy -Recurse -Filter *.fs) + @(Get-Item emu/arduboy/tools/run-games.ps1,emu/arduboy/tools/core-set.json,.work/arduboy/fast/bin/sigma.exe)) | Sort-Object FullName | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }) -join "`n"
}
$fingerprint=Get-RunFingerprint
if (Test-Path "$Output/fingerprint.txt") {
 if (!$Resume) { throw 'Output already used; choose a new directory or use -Resume' }
 if ([IO.File]::ReadAllText("$Output/fingerprint.txt") -ne $fingerprint) { throw 'Forth sources changed; choose a new output directory' }
} else { [IO.File]::WriteAllText("$Output/fingerprint.txt",$fingerprint,$utf8) }
if ($Mode -eq 'survey') {
 $items=@(Get-ChildItem -LiteralPath $Collection -Recurse -Filter *.hex | Sort-Object FullName | ForEach-Object {
  $title=$_.BaseName
  $ini=Join-Path $_.DirectoryName game.ini
  if (Test-Path -LiteralPath $ini) {
   foreach ($line in (Get-Content -LiteralPath $ini -Encoding utf8)) {
    if ($line.StartsWith('title=')) { $title=$line.Substring(6); break }
   }
  }
  [pscustomobject]@{path=[IO.Path]::GetRelativePath((Get-Location).Path,$_.FullName).Replace('\','/');title=$title;source=$Collection}
 })
} else {
 $items=@(Get-Content -Raw -Encoding utf8 emu/arduboy/tools/core-set.json | ConvertFrom-Json)
 $Cycles=160000000
}
foreach ($item in $items) {
 $item | Add-Member -NotePropertyName rom_sha256 -NotePropertyValue (Get-FileHash -LiteralPath $item.path -Algorithm SHA256).Hash
}
$settings=(ConvertTo-Json -InputObject ([ordered]@{mode=$Mode;cycles=$Cycles;items=$items}) -Depth 6).Replace("`r`n","`n")
if (Test-Path "$Output/settings.json") {
 if ([IO.File]::ReadAllText("$Output/settings.json") -ne $settings) { throw 'Run settings changed; choose a new output directory' }
} else { Write-LfText "$Output/settings.json" $settings }
Write-LfText "$Output/manifest.json" ((ConvertTo-Json -InputObject $items -Depth 5)+"`n")
$rows=[System.Collections.Generic.List[object]]::new()
$index=0
foreach ($item in $items) {
 if ((Get-RunFingerprint) -ne $fingerprint) { throw 'Sources changed during run; stopped before next game' }
 if ((Get-FileHash -LiteralPath $item.path -Algorithm SHA256).Hash -ne $item.rom_sha256) { throw 'ROM changed during run' }
 $id=('{0:D3}' -f $index)
 $status="$Output/$id-status.json"
 if ($Resume -and (Test-Path $status)) {
  $row=Get-Content -Raw -Encoding utf8 $status | ConvertFrom-Json
 } else {
  $lines=[System.Collections.Generic.List[string]]::new()
  $lines.Add('INCLUDE emu/arduboy/tools/game-runner.fs')
  $lines.Add('S" '+$item.path+'" '+$Cycles+' AB@GAME-RUN')
  if ($Mode -eq 'core') {
   $lines.Add('S" '+$Output+'/'+$id+'-control.raw" AB@GAME-SAVE')
   $lines.Add('CREATE AB@GAME-KEYS 48000000 , 16 , 56000000 , 0 , 80000000 , 32 , 88000000 , 0 , 112000000 , 8 , 120000000 , 0 ,')
   $lines.Add('S" '+$item.path+'" 160000000 AB@GAME-KEYS 6 AB@GAME-INPUT')
   $lines.Add('S" '+$Output+'/'+$id+'-input.raw" AB@GAME-SAVE')
  }
  $lines.Add('BYE')
  [IO.File]::WriteAllText("$Output/$id.fs",($lines -join "`n")+"`n",$utf8)
  $clock=[Diagnostics.Stopwatch]::StartNew()
  & ./.work/arduboy/fast/bin/sigma.exe "$Output/$id.fs" > "$Output/$id.log"
  $code=$LASTEXITCODE
  $results=@(Get-Content "$Output/$id.log" | Where-Object { $_ -like 'RESULT *' })
  $row=[pscustomobject]@{index=$index;title=$item.title;source=$Collection;path=$item.path;budget=$Cycles;exit=$code;wall_seconds=$clock.Elapsed.TotalSeconds;results=$results;frame_changed=$null}
  if ($Mode -eq 'core' -and (Test-Path "$Output/$id-control.raw") -and (Test-Path "$Output/$id-input.raw")) {
   $row.frame_changed=(Get-FileHash "$Output/$id-control.raw").Hash -ne (Get-FileHash "$Output/$id-input.raw").Hash
   python emu/arduboy/tools/framebuffer-png.py $Output
   if ($LASTEXITCODE -ne 0) { throw 'PNG conversion failed' }
  }
  Write-LfText $status ((ConvertTo-Json -InputObject $row -Depth 5)+"`n")
 }
 $rows.Add($row)
 Write-LfText "$Output/results.json" ((ConvertTo-Json -InputObject $rows.ToArray() -Depth 5)+"`n")
 Write-Output "$id $($item.title): $($row.results -join ' / ')"
 $index++
}
[IO.File]::WriteAllText("$Output/status.txt","completed=$index exit=0`n",$utf8)
