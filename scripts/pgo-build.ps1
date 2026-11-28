# Qt RT SDK: the final PGO build, installed as F:\qt-rt\sdk\qt6-arm32-static (the path apps use).
#   powershell -NoProfile -ExecutionPolicy Bypass -File pgo-build.ps1 -Profdata <merged.profdata> -Tag <tag>
# 1. the old instr build dir goes to trash: the pgo build must run in that same folder path (the profile names
#    static functions of the generated unity files by their full path; the installed instr SDK stays)
# 2. configure + build with -fprofile-use, prefix = the final SDK path
# 3. profile match check (tools\profcheck.py on the new build's compile commands; for a positive check run
#    tools\profuse-check.py <compdb> <unity file> <function> by hand)
# 4. the ThinLTO-only SDK moves to sdk\qt6-arm32-static-lto (its target_qt.conf HostData is fixed up),
#    the pgo build installs to sdk\qt6-arm32-static, finish-sdk, test apps -> out\tests\pgo, check-pe
# Roll back: move sdk\qt6-arm32-static to trash and sdk\qt6-arm32-static-lto back (fix HostData again).
param([Parameter(Mandatory = $true)][string]$Profdata, [Parameter(Mandatory = $true)][string]$Tag)
$ErrorActionPreference = 'Continue'
$log = "F:\qt-rt\logs\pgo-$Tag.log"
function Say($m) { $l = "$(Get-Date -Format s) $m"; Add-Content -LiteralPath $log -Value $l; Write-Host $l }
$cm = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$ninja = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja\ninja.exe'
$s = 'D:\repo\qt-rt\scripts'
$bdir = 'F:\qt-rt\build\arm32-static-instr'
$sdk = 'F:\qt-rt\sdk\qt6-arm32-static'
if (-not (Test-Path -LiteralPath $Profdata)) { Say "STOP: no $Profdata"; exit 1 }

if (Test-Path -LiteralPath $bdir) { Move-Item -LiteralPath $bdir -Destination "F:\qt-rt\trash\arm32-static-instr-$Tag"; Say "old instr build dir to trash" }
# prefix = the final SDK path (target_qt.conf stores HostData relative to it)
cmd /c "$s\arm32-configure.cmd pgo $Profdata > F:\qt-rt\logs\arm32-static-pgo-configure-$Tag.log 2>&1"
Say "pgo configure rc=$LASTEXITCODE"
$rc = 2; $n = 0
while ($rc -eq 2 -and $n -lt 4) {
    $n++
    powershell -NoProfile -ExecutionPolicy Bypass -File "$s\ninja-chunk.ps1" -BuildDir $bdir -Log "F:\qt-rt\logs\arm32-static-pgo-$Tag.log" -Seconds 1500 -Jobs 8 | Out-Null
    $rc = $LASTEXITCODE; Say "pgo build chunk $n rc=$rc"
}
if ($rc -ne 0) { Say 'STOP: pgo build failed'; exit 1 }
# (through cmd: PowerShell's Out-File would write a BOM that Python's json reader rejects)
New-Item -ItemType Directory -Force F:\qt-rt\work | Out-Null
cmd /c "`"$ninja`" -C $bdir -t compdb > F:\qt-rt\work\compdb-pgo.json"
python -I D:\repo\qt-rt\tools\profcheck.py $Profdata F:\qt-rt\work\compdb-pgo.json | ForEach-Object { Say "profcheck $_" }

if (Test-Path -LiteralPath "$sdk-lto") { Move-Item -LiteralPath "$sdk-lto" -Destination "F:\qt-rt\trash\qt6-arm32-static-lto-$Tag" }
Move-Item -LiteralPath $sdk -Destination "$sdk-lto"
(Get-Content -LiteralPath "$sdk-lto\bin\target_qt.conf") -replace '^HostData=\.\./qt6-arm32-static$', 'HostData=../qt6-arm32-static-lto' |
    Set-Content -LiteralPath "$sdk-lto\bin\target_qt.conf" -Encoding ascii
Say 'ThinLTO-only SDK moved to qt6-arm32-static-lto'
& $cm --install $bdir *> "F:\qt-rt\logs\arm32-static-pgo-install-$Tag.log"
Say "pgo install rc=$LASTEXITCODE"
python -I D:\repo\qt-rt\tools\finish-sdk.py $sdk $bdir qtbase | ForEach-Object { Say $_ }
if (Test-Path -LiteralPath F:\qt-rt\out\tests\pgo) { Move-Item -LiteralPath F:\qt-rt\out\tests\pgo -Destination "F:\qt-rt\trash\tests-pgo-$Tag" }
cmd /c "$s\build-tests.cmd $sdk F:\qt-rt\out\tests\pgo arm32 > F:\qt-rt\logs\tests-pgo-$Tag.log 2>&1"
Say "pgo tests rc=$LASTEXITCODE"
$exes = Get-ChildItem F:\qt-rt\out\tests\pgo -Recurse -Include gallery.exe, qtrt-probe.exe, qtrt-tour.exe | Where-Object { $_.FullName -notmatch 'CompilerId' } | ForEach-Object { $_.FullName }
python -I D:\repo\qt-rt\tools\check-pe.py F:/cr/rt24-cr/bin/llvm-readobj.exe F:/kodi-rt/results/stage0-run1/dlls @exes | Select-String -Pattern '^(ok|FAIL)|PROBLEM' | ForEach-Object { Say $_.Line }
Say 'DONE'
