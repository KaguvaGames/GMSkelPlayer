# Build a GameMaker project with Igor on Windows, run its unattended test and leave the results in <Work>\out.
# It builds a copy of the project. Run it inside the logged-in desktop session (run_task.ps1 does that from SSH).
#   powershell -ExecutionPolicy Bypass -File tools\windows\run_windows.ps1 [-Work <folder>] [-Project <folder>] [-Name <project name>] [-Run autotest+speed+shots | none]
param(
    [string]$Work = "$env:TEMP\GMSkelPlayer\win",
    [string]$Project = '',
    [string]$Name = 'GMSkelPlayer',
    [string]$Run = 'autotest',
    [int]$Seconds = 240,
    [switch]$YYC
)
$ErrorActionPreference = 'Continue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
if (-not $Project) { $Project = "$repo\source\GMSkelPlayer_gml" }
$out = "$Work\out"
New-Item -ItemType Directory -Force $Work, $out | Out-Null
Get-ChildItem $out -File -ErrorAction SilentlyContinue | Remove-Item -Force
$rt = (Get-ChildItem 'C:\ProgramData\GameMakerStudio2\Cache\runtimes' -Directory -Filter 'runtime-2024.14*' | Sort-Object { [version]($_.Name -replace 'runtime-', '') } -Descending | Select-Object -First 1).FullName
$igor = Join-Path $rt 'bin\igor\windows\x64\Igor.exe'
$runner = Join-Path $rt 'windows\x64\Runner.exe'
$uf = Get-ChildItem "$env:APPDATA\GameMakerStudio2" -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'licence.plist') } | Select-Object -First 1
$copy = "$Work\project"; $bin = "$Work\bin"
Remove-Item -Recurse -Force "$Work\cache", "$Work\temp", $bin, "$Work\game.zip", $copy -ErrorAction SilentlyContinue
robocopy $Project $copy /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
New-Item -ItemType Directory -Force $bin | Out-Null
$kind = $(if ($YYC) { 'YYC' } else { 'VM' })
Push-Location $Work
& $igor -j=4 "--project=$copy\$Name.yyp" "--rp=$rt" "--uf=$($uf.FullName)" "--cache=$Work\cache" "--temp=$Work\temp" "--of=$bin\game.win" "--tf=$Work\game.zip" "-r=$kind" -- windows PackageZip *> "$out\igor.log"
Pop-Location
if (-not (Test-Path "$Work\game.zip")) { 'COMPILE FAILED'; Select-String -Path "$out\igor.log" -Pattern 'error' | Select-Object -First 30 | ForEach-Object { $_.Line }; Get-Content "$out\igor.log" -Tail 15; exit 1 }
# Igor carries on after an error in the code
if (Select-String -Path "$out\igor.log" -Pattern 'Fatal Error while compiling' -Quiet) { 'COMPILE FAILED'; Select-String -Path "$out\igor.log" -Pattern 'Error : gml' | Select-Object -First 10 | ForEach-Object { $_.Line }; exit 1 }
"build ok ($kind, $(Split-Path $rt -Leaf))"
Expand-Archive "$Work\game.zip" -DestinationPath $bin -Force
if ($Run -eq 'none') { exit 0 }

$save = Join-Path $env:LOCALAPPDATA $Name
foreach ($one in $Run.Split('+')) {
    Get-ChildItem $save -Filter 'skelplayer_*' -ErrorAction SilentlyContinue | Remove-Item -Force
    "---- $one"
    $env:SKELPLAYER_RUN = $one
    if ($YYC) { $p = Start-Process -FilePath (Get-ChildItem $bin -Filter *.exe | Select-Object -First 1).FullName -ArgumentList "-debugoutput `"$out\runner_$one.log`"" -WorkingDirectory $bin -PassThru }
    else { $p = Start-Process -FilePath $runner -ArgumentList "-game `"$bin\data.win`" -debugoutput `"$out\runner_$one.log`"" -WorkingDirectory $bin -PassThru }
    $null = $p.Handle   # keeps the exit code readable
    if (-not $p.WaitForExit($Seconds * 1000)) { $p.Kill(); 'TIMEOUT' }
    "exit code: $($p.ExitCode)"
    Get-ChildItem $save -Filter 'skelplayer_*' -ErrorAction SilentlyContinue | ForEach-Object { Copy-Item $_.FullName (Join-Path $out ($_.Name -replace '^skelplayer_log', "skelplayer_log_$one")) }
    if (Test-Path "$out\skelplayer_log_$one.txt") { Get-Content "$out\skelplayer_log_$one.txt" } else { '(no test log)' }
    Select-String -Path "$out\runner_$one.log" -Pattern 'ERROR|exception|unhandled' -Context 0, 6 | Select-Object -First 8 | ForEach-Object { $_.ToString() }
}
