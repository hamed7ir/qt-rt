# Qt RT gl sdk: x64 host qtshadertools + qtdeclarative into F:\qt-rt\sdk\host-x64 (qsb, qmlcachegen,
# qmltyperegistrar, ...). The arm32 and x86 qtdeclarative builds find them through QT_HOST_PATH.
#   powershell -NoProfile -ExecutionPolicy Bypass -File gl-host-build.ps1 [-Jobs 6]
# build dirs: D:\qt-rt-build\host-<module> (F: is short of space). Log: F:\qt-rt\logs\gl-host.log
param([int]$Jobs = 6)
$ErrorActionPreference = 'Continue'
$log = 'F:\qt-rt\logs\gl-host.log'
function Say($m) { $l = "$(Get-Date -Format s) $m"; Add-Content -LiteralPath $log -Value $l; Write-Host $l }
$cm = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$s = 'D:\repo\qt-rt\scripts'
New-Item -ItemType Directory -Force D:\qt-rt-build | Out-Null
foreach ($m in 'qtshadertools', 'qtdeclarative') {
    $b = "D:\qt-rt-build\host-$m"
    cmd /c "$s\host-configure.cmd $m > F:\qt-rt\logs\host-$m-configure.log 2>&1"
    Say "$m configure rc=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { Say "STOP: $m configure failed"; exit 1 }
    $rc = 2; $n = 0
    while ($rc -eq 2 -and $n -lt 8) {
        $n++
        powershell -NoProfile -ExecutionPolicy Bypass -File "$s\ninja-chunk.ps1" -BuildDir $b -Log "F:\qt-rt\logs\host-$m-build.log" -Seconds 1500 -Jobs $Jobs -VsEnv x64 | Out-Null
        $rc = $LASTEXITCODE; Say "$m build chunk $n rc=$rc"
    }
    if ($rc -ne 0) { Say "STOP: $m build failed"; exit 1 }
    & $cm --install $b *> "F:\qt-rt\logs\host-$m-install.log"
    Say "$m install rc=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { Say "STOP: $m install failed"; exit 1 }
}
Say 'DONE'
