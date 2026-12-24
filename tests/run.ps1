param(
    [Parameter(Mandatory)][string]$Save,
    [switch]$LayoutPoles,
    [string]$Factorio = 'C:\Program Files (x86)\Steam\steamapps\common\Factorio'
)
# Use a Space Age save with a player at index 1. Benchmark mode never saves changes.
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ("mpp-" + [guid]::NewGuid())
$mod = "$root\mods\mining-patch-planner"
New-Item -ItemType Directory -Path $mod,"$root\write" | Out-Null
Get-ChildItem "$PSScriptRoot\.." -Exclude .git,tests | Copy-Item -Destination $mod -Recurse
"[path]`nread-data=$Factorio\data`nwrite-data=$root\write" | Set-Content "$root\config.ini" -Encoding UTF8
$testFile = if ($LayoutPoles) { 'layout-poles.lua' } else { 'test.lua' }
Add-Content "$mod\control.lua" -Value ("`n"+(Get-Content "$PSScriptRoot\$testFile" -Raw))
Write-Output "Test files in $root"
& "$Factorio\bin\x64\factorio.exe" --config "$root\config.ini" --mod-directory "$root\mods" --benchmark $Save --benchmark-ticks 60 --benchmark-runs 1 | Tee-Object -FilePath "$root\output.log"
if ($LASTEXITCODE -ne 0 -or !(Select-String 'MPPTEST passed' "$root\output.log" -Quiet)) { throw "Planner test failed" }
