# Qt RT SDK: rebuilds everything from scratch after a toolchain/flag change (CMake keeps the old flags
# in an existing build dir's cache, so the ARM32 build dirs start fresh). Old build dirs, SDK installs
# and test outputs move to F:\qt-rt\trash\<name>-<Tag> (nothing is deleted).
#   powershell -NoProfile -ExecutionPolicy Bypass -File rebuild-all.ps1 -Tag <short tag> [-Kits <n>]
# Steps: arm32 lto + instr (fresh configure, build, install), x64 test (incremental), finish-sdk,
# test apps (lto cmake+qmake, instr cmake, x64 cmake), x64 checks, check-pe + kits qtrt-test-<n> /
# qtrt-profile-<n> into C:\handoff. Log: F:\qt-rt\logs\rebuild-<Tag>.log
param([Parameter(Mandatory = $true)][string]$Tag, [string]$Kits = '')
$ErrorActionPreference = 'Continue'
$log = "F:\qt-rt\logs\rebuild-$Tag.log"
# (not the pipeline: a function's pipeline output would become part of Build's return value)
function Say($m) { $l = "$(Get-Date -Format s) $m"; Add-Content -LiteralPath $log -Value $l; Write-Host $l }
$cm = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$s = 'D:\repo\qt-rt\scripts'
function ToTrash($p) {
    if (Test-Path -LiteralPath $p) {
        $leaf = Split-Path $p -Leaf
        Move-Item -LiteralPath $p -Destination "F:\qt-rt\trash\$leaf-$Tag"
        Say "moved $p to trash"
    }
}
function Build($dir, $name, $vs) {
    $rc = 2; $n = 0
    while ($rc -eq 2 -and $n -lt 4) {
        $n++
        if ($vs) { powershell -NoProfile -ExecutionPolicy Bypass -File "$s\ninja-chunk.ps1" -BuildDir $dir -Log "F:\qt-rt\logs\$name-$Tag.log" -Seconds 1500 -Jobs 8 -VsEnv x64 | Out-Null }
        else { powershell -NoProfile -ExecutionPolicy Bypass -File "$s\ninja-chunk.ps1" -BuildDir $dir -Log "F:\qt-rt\logs\$name-$Tag.log" -Seconds 1500 -Jobs 8 | Out-Null }
        $rc = $LASTEXITCODE
        Say "$name build chunk $n rc=$rc"
    }
    return $rc
}

foreach ($v in 'lto', 'instr') {
    ToTrash "F:\qt-rt\build\arm32-static-$v"
    $sdk = if ($v -eq 'lto') { 'F:\qt-rt\sdk\qt6-arm32-static' } else { 'F:\qt-rt\sdk\qt6-arm32-static-instr' }
    cmd /c "$s\arm32-configure.cmd $v > F:\qt-rt\logs\arm32-static-$v-configure-$Tag.log 2>&1"
    Say "arm32 $v configure rc=$LASTEXITCODE"
    if ((Build "F:\qt-rt\build\arm32-static-$v" "arm32-static-$v" $false) -ne 0) { Say "STOP: arm32 $v build failed"; exit 1 }
    ToTrash $sdk
    & $cm --install "F:\qt-rt\build\arm32-static-$v" *> "F:\qt-rt\logs\arm32-static-$v-install-$Tag.log"
    Say "arm32 $v install rc=$LASTEXITCODE"
}
python -I D:\repo\qt-rt\tools\export-patches.py | ForEach-Object { Say $_ }
python -I D:\repo\qt-rt\tools\finish-sdk.py F:\qt-rt\sdk\qt6-arm32-static F:\qt-rt\build\arm32-static-lto qtbase | ForEach-Object { Say $_ }

cmd /c "$s\x64-test-configure.cmd > F:\qt-rt\logs\x64-test-configure-$Tag.log 2>&1"
Say "x64 configure rc=$LASTEXITCODE"
if ((Build 'F:\qt-rt\build\x64-static-test' 'x64-test' $true) -ne 0) { Say "STOP: x64 build failed"; exit 1 }
ToTrash 'F:\qt-rt\sdk\qt6-x64-static-test'
& $cm --install F:\qt-rt\build\x64-static-test *> "F:\qt-rt\logs\x64-test-install-$Tag.log"
Say "x64 install rc=$LASTEXITCODE"

foreach ($t in @(@('lto', 'F:\qt-rt\sdk\qt6-arm32-static', 'arm32'), @('instr', 'F:\qt-rt\sdk\qt6-arm32-static-instr', 'arm32-instr'), @('x64', 'F:\qt-rt\sdk\qt6-x64-static-test', 'x64'))) {
    ToTrash "F:\qt-rt\out\tests\$($t[0])"
    cmd /c "$s\build-tests.cmd $($t[1]) F:\qt-rt\out\tests\$($t[0]) $($t[2]) > F:\qt-rt\logs\tests-$($t[0])-$Tag.log 2>&1"
    Say "tests $($t[0]) rc=$LASTEXITCODE"
}
ToTrash 'F:\qt-rt\out\x64-checks'
powershell -NoProfile -ExecutionPolicy Bypass -File D:\repo\qt-rt\tests\run-x64-checks.ps1 | ForEach-Object { Say $_ }
if ($Kits) {
    python -I D:\repo\qt-rt\tools\make-kit.py F:/qt-rt/out/tests/lto "qtrt-test-$Kits" | ForEach-Object { Say $_ }
    python -I D:\repo\qt-rt\tools\make-kit.py F:/qt-rt/out/tests/instr "qtrt-profile-$Kits" --profile | ForEach-Object { Say $_ }
}
Say 'DONE'
