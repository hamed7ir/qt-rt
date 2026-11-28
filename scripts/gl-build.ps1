# Qt RT gl sdk build chain: qtbase (F:\qt-rt\src-gl, patch 0004) -> qtshadertools -> qtdeclarative (src-gl, its
# qt rt patch) -> the angle dlls + licence into <sdk>\angle.
#   powershell -NoProfile -ExecutionPolicy Bypass -File gl-build.ps1 -Mode x86|arm32 [-From <step>] [-Jobs 8]
#   steps: qtbase, qtshadertools, qtdeclarative, angle (-From starts there; a configured build dir is reused)
# arm32 -> F:\qt-rt\sdk\qt6-arm32-static-gl (thinlto), x86 -> F:\qt-rt\sdk\qt6-x86-static-gl-test (test only).
# build dirs on D:\qt-rt-build (F: is short of space). Log: F:\qt-rt\logs\gl-<mode>.log
param([Parameter(Mandatory = $true)][ValidateSet('arm32', 'x86')][string]$Mode,
      [ValidateSet('qtbase', 'qtshadertools', 'qtdeclarative', 'angle')][string]$From = 'qtbase',
      [int]$Jobs = 8)
$ErrorActionPreference = 'Continue'
$log = "F:\qt-rt\logs\gl-$Mode.log"
function Say($m) { $l = "$(Get-Date -Format s) $m"; Add-Content -LiteralPath $log -Value $l; Write-Host $l }
$cm = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$s = 'D:\repo\qt-rt\scripts'
if ($Mode -eq 'arm32') {
    $sdk = 'F:\qt-rt\sdk\qt6-arm32-static-gl'; $b = 'D:\qt-rt-build\arm32-static-gl'; $vsenv = 'none'
    $angle = 'F:\qt-rt\work\angle-v14'; $conf = "$s\arm32-configure.cmd gl"
} else {
    $sdk = 'F:\qt-rt\sdk\qt6-x86-static-gl-test'; $b = 'D:\qt-rt-build\x86-static-gl-test'; $vsenv = 'x64_x86'
    $angle = 'F:\qt-rt\work\angle-x86'; $conf = "$s\x86-gl-test-configure.cmd"
}
function Build([string]$dir, [string]$name) {
    $rc = 2; $n = 0
    while ($rc -eq 2 -and $n -lt 12) {
        $n++
        powershell -NoProfile -ExecutionPolicy Bypass -File "$s\ninja-chunk.ps1" -BuildDir $dir -Log "F:\qt-rt\logs\gl-$Mode-$name-build.log" -Seconds 1500 -Jobs $Jobs -VsEnv $vsenv | Out-Null
        $rc = $LASTEXITCODE; Say "$name build chunk $n rc=$rc"
    }
    return $rc
}
$steps = @('qtbase', 'qtshadertools', 'qtdeclarative', 'angle')
foreach ($step in $steps[([array]::IndexOf($steps, $From))..3]) {
    if ($step -eq 'angle') {
        New-Item -ItemType Directory -Force "$sdk\angle" | Out-Null
        Copy-Item -LiteralPath "$angle\libEGL.dll", "$angle\libGLESv2.dll" -Destination "$sdk\angle\" -Force
        Copy-Item -LiteralPath 'F:\qt-rt\work\angle-v14\LICENSE-angle.txt' -Destination "$sdk\angle\" -Force
        Say "angle dlls + licence -> $sdk\angle"
        continue
    }
    $dir = if ($step -eq 'qtbase') { $b } else { "$b-$step" }
    if (-not (Test-Path -LiteralPath "$dir\build.ninja")) {
        $c = if ($step -eq 'qtbase') { $conf } else { "$s\gl-module-configure.cmd $Mode $step" }
        cmd /c "$c > F:\qt-rt\logs\gl-$Mode-$step-configure.log 2>&1"
        Say "$step configure rc=$LASTEXITCODE"
        if ($LASTEXITCODE -ne 0) { Say "STOP: $step configure failed"; exit 1 }
    }
    if ((Build $dir $step) -ne 0) { Say "STOP: $step build failed"; exit 1 }
    & $cm --install $dir *> "F:\qt-rt\logs\gl-$Mode-$step-install.log"
    Say "$step install rc=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { Say "STOP: $step install failed"; exit 1 }
}
Say 'DONE'
