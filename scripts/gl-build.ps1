# Qt RT gl sdk build chain: qtbase (F:\qt-rt\src-gl, patch 0004) -> qtshadertools -> qtdeclarative (src-gl, its
# qt rt patch) -> the angle dlls + licence into <sdk>\angle.
#   powershell -NoProfile -ExecutionPolicy Bypass -File gl-build.ps1 -Mode x86|arm32|arm32-instr [-From <step>] [-Jobs 8]
#   powershell ... gl-build.ps1 -Mode arm32-pgo -Profdata <merged.profdata> -Tag <tag>
#   steps: qtbase, qtshadertools, qtdeclarative, angle (-From starts there; a configured build dir is reused)
# arm32 -> F:\qt-rt\sdk\qt6-arm32-static-gl (thinlto; once the pgo sdk took that name: sdk\qt6-arm32-static-gl-lto),
# x86 -> F:\qt-rt\sdk\qt6-x86-static-gl-test (test only),
# arm32-instr -> sdk\qt6-arm32-static-gl-instr (the counting build, dirs D:\qt-rt-build\arm32-static-gl-instr*),
# arm32-pgo -> sdk\qt6-arm32-static-gl, built from the counts IN THE arm32-instr DIRS (the profile names unity static
#   functions by their path): their CMake cache moves to D:\qt-rt-build\trash\gl-pgo-<tag> and they are configured
#   fresh in place; the thinlto gl sdk moves to sdk\qt6-arm32-static-gl-lto first (target_qt.conf HostData fixed).
#   -Incremental: after a source change, rebuild the pgo sdk in those dirs as they are (no move, no new configure).
#   the pgo sdk gets QT-RT-PGO.txt; with it there, no mode installs over it or renames it (they stop instead).
# build dirs on D:\qt-rt-build. Log: F:\qt-rt\logs\gl-<mode>.log
param([Parameter(Mandatory = $true)][ValidateSet('arm32', 'arm32-instr', 'arm32-pgo', 'x86')][string]$Mode,
      [ValidateSet('qtbase', 'qtshadertools', 'qtdeclarative', 'angle')][string]$From = 'qtbase',
      [int]$Jobs = 8, [string]$Profdata = '', [string]$Tag = '', [switch]$Incremental)
$ErrorActionPreference = 'Continue'
$log = "F:\qt-rt\logs\gl-$Mode.log"
function Say($m) { $l = "$(Get-Date -Format s) $m"; Add-Content -LiteralPath $log -Value $l; Write-Host $l }
$cm = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$s = 'D:\repo\qt-rt\scripts'
$angle = 'F:\qt-rt\work\angle-v14'; $vsenv = 'none'
switch ($Mode) {
    'arm32' { $sdk = 'F:\qt-rt\sdk\qt6-arm32-static-gl'; $b = 'D:\qt-rt-build\arm32-static-gl'; $conf = "$s\arm32-configure.cmd gl" }
    'arm32-instr' { $sdk = 'F:\qt-rt\sdk\qt6-arm32-static-gl-instr'; $b = 'D:\qt-rt-build\arm32-static-gl-instr'
                    $conf = "$s\arm32-configure.cmd gl-instr" }
    'arm32-pgo' { $sdk = 'F:\qt-rt\sdk\qt6-arm32-static-gl'; $b = 'D:\qt-rt-build\arm32-static-gl-instr'
                  $conf = "$s\arm32-configure.cmd gl-pgo $Profdata" }
    'x86' { $sdk = 'F:\qt-rt\sdk\qt6-x86-static-gl-test'; $b = 'D:\qt-rt-build\x86-static-gl-test'; $vsenv = 'x64_x86'
            $angle = 'F:\qt-rt\work\angle-x86'; $conf = "$s\x86-gl-test-configure.cmd" }
}
if ($Incremental -and $Mode -ne 'arm32-pgo') { Say 'STOP: -Incremental is for -Mode arm32-pgo (the other modes reuse a configured dir anyway)'; exit 1 }
# the pgo gl sdk carries QT-RT-PGO.txt (written at the end of -Mode arm32-pgo). no mode may put another build over
# it or rename it: arm32 installs into <sdk>-lto or stops, arm32-pgo without -Incremental only moves a thinlto sdk
# aside, arm32-instr refuses the dirs while they hold the pgo build (they are the same dirs).
$pgoMark = 'F:\qt-rt\sdk\qt6-arm32-static-gl\QT-RT-PGO.txt'
if ($Mode -eq 'arm32-instr') {
    foreach ($d in @($b, "$b-qtdeclarative")) {
        if ((Test-Path -LiteralPath "$d\CMakeCache.txt") -and ((Get-Content -LiteralPath "$d\CMakeCache.txt" -Raw) -match 'fprofile-use=')) {
            Say "STOP: $d holds the pgo build now. a new counting build needs fresh dirs: move CMakeCache.txt, CMakeFiles and build.ninja there aside first"
            exit 1
        }
    }
}
if ($Mode -eq 'arm32-pgo') {
    if (-not $Profdata -or -not (Test-Path -LiteralPath $Profdata) -or -not $Tag) { Say 'STOP: arm32-pgo needs -Profdata <file> and -Tag'; exit 1 }
    if ($Incremental) {
        foreach ($d in @($b, "$b-qtshadertools", "$b-qtdeclarative")) {
            if (-not (Test-Path -LiteralPath "$d\build.ninja")) { Say "STOP: -Incremental needs the configured pgo dir $d"; exit 1 }
        }
        # they must be the pgo build from THIS profile, not the counting build (same dirs) or another profile
        # (qtshadertools always builds without pgo)
        $want = 'fprofile-use=' + ($Profdata -replace '\\', '/')
        foreach ($d in @($b, "$b-qtdeclarative")) {
            $cache = Get-Content -LiteralPath "$d\CMakeCache.txt" -Raw
            if (-not $cache.ToLowerInvariant().Contains($want.ToLowerInvariant())) {
                Say "STOP: $d is not configured with -$want"; exit 1
            }
            if ($cache -match 'fprofile-(instr-)?generate') { Say "STOP: $d is configured as a counting build"; exit 1 }
        }
        Say "incremental pgo rebuild in $b* (tag $Tag)"
    } elseif ($From -eq 'qtbase') {
        # the thinlto gl sdk steps aside (kept for comparing), the pgo one installs at the final prefix
        if (Test-Path -LiteralPath $pgoMark) {
            Say "STOP: $sdk is a pgo build already (QT-RT-PGO.txt). -Incremental rebuilds it after a source change; for a new profile move it aside yourself first"
            exit 1
        }
        if (Test-Path -LiteralPath "$sdk-lto") { Say "STOP: $sdk-lto exists already"; exit 1 }
        Move-Item -LiteralPath $sdk -Destination "$sdk-lto"
        (Get-Content -LiteralPath "$sdk-lto\bin\target_qt.conf") -replace '^HostData=\.\./qt6-arm32-static-gl$', 'HostData=../qt6-arm32-static-gl-lto' |
            Set-Content -LiteralPath "$sdk-lto\bin\target_qt.conf" -Encoding ascii
        Say "thinlto gl sdk -> $sdk-lto"
        # the counting build's dirs are configured fresh in place: their cache goes to trash, objects get rebuilt
        foreach ($d in @($b, "$b-qtshadertools", "$b-qtdeclarative")) {
            $t = "D:\qt-rt-build\trash\gl-pgo-$Tag\$(Split-Path -Leaf $d)"
            New-Item -ItemType Directory -Force $t | Out-Null
            foreach ($f in 'CMakeCache.txt', 'CMakeFiles', 'build.ninja') {
                if (Test-Path -LiteralPath "$d\$f") { Move-Item -LiteralPath "$d\$f" -Destination $t }
            }
        }
        Say 'counting build dirs: cmake cache moved to trash, fresh configure in place'
    }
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
# after the pgo swap the thinlto gl sdk lives in <sdk>-lto: -Mode arm32 installs there (cmake --install --prefix, then
# the HostData line again), never over the pgo sdk that its build dirs still name as their prefix
$dest = $sdk
if ($Mode -eq 'arm32') {
    if (Test-Path -LiteralPath "$sdk-lto") {
        $dest = "$sdk-lto"
        Say "thinlto build installs into $dest (the pgo gl sdk stays in $sdk)"
    } elseif (Test-Path -LiteralPath $pgoMark) {
        Say "STOP: $sdk is the pgo gl sdk and there is no $sdk-lto to update: this mode would install a thinlto build over it"
        exit 1
    }
}
$steps = @('qtbase', 'qtshadertools', 'qtdeclarative', 'angle')
foreach ($step in $steps[([array]::IndexOf($steps, $From))..3]) {
    if ($step -eq 'angle') {
        New-Item -ItemType Directory -Force "$dest\angle" | Out-Null
        Copy-Item -LiteralPath "$angle\libEGL.dll", "$angle\libGLESv2.dll" -Destination "$dest\angle\" -Force
        Copy-Item -LiteralPath 'F:\qt-rt\work\angle-v14\LICENSE-angle.txt' -Destination "$dest\angle\" -Force
        Say "angle dlls + licence -> $dest\angle"
        continue
    }
    $dir = if ($step -eq 'qtbase') { $b } else { "$b-$step" }
    if (-not (Test-Path -LiteralPath "$dir\build.ninja")) {
        $c = if ($step -eq 'qtbase') { $conf } else { "$s\gl-module-configure.cmd $Mode $step $Profdata" }
        cmd /c "$c > F:\qt-rt\logs\gl-$Mode-$step-configure.log 2>&1"
        Say "$step configure rc=$LASTEXITCODE"
        if ($LASTEXITCODE -ne 0) { Say "STOP: $step configure failed"; exit 1 }
    }
    if ((Build $dir $step) -ne 0) { Say "STOP: $step build failed"; exit 1 }
    if ($dest -ne $sdk) {
        & $cm --install $dir --prefix $dest *> "F:\qt-rt\logs\gl-$Mode-$step-install.log"
    } else {
        & $cm --install $dir *> "F:\qt-rt\logs\gl-$Mode-$step-install.log"
    }
    Say "$step install rc=$LASTEXITCODE"
    if ($LASTEXITCODE -ne 0) { Say "STOP: $step install failed"; exit 1 }
    if ($dest -ne $sdk -and $step -eq 'qtbase') {
        $tq = "$dest\bin\target_qt.conf"
        (Get-Content -LiteralPath $tq) -replace '^HostData=\.\./qt6-arm32-static-gl$', 'HostData=../qt6-arm32-static-gl-lto' |
            Set-Content -LiteralPath $tq -Encoding ascii
        if (-not (Select-String -LiteralPath $tq -Pattern '^HostData=\.\./qt6-arm32-static-gl-lto$' -Quiet)) {
            Say "STOP: HostData in $tq is not ../qt6-arm32-static-gl-lto"; exit 1
        }
        Say "HostData -> ../qt6-arm32-static-gl-lto"
    }
}
if ($Mode -eq 'arm32-pgo') {
    $how = if ($Incremental) { ' (incremental rebuild)' } else { '' }
    Set-Content -LiteralPath $pgoMark -Encoding ascii -Value @(
        'this sdk is the thinlto + pgo gl build (D:\repo\qt-rt\scripts\gl-build.ps1 -Mode arm32-pgo).',
        "profile: $Profdata", "tag: $Tag$how", "built: $(Get-Date -Format s)")
    Say "pgo mark -> $pgoMark"
}
Say 'DONE'
