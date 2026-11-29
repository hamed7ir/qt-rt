# Qt RT gl sdk: the shader cache on this server (x86 test apps; scripts\build-gl-tests.cmd x86 first).
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-gl-cache-checks.ps1 [-Out F:\qt-rt\out\tests\gl-x86] [-Seconds 6]
# The kit-gl-cache sequence: Qt Quick with no shader cache, then with it (the first run fills it), Qt's
# per-program cache alone, the qml tour, the QOpenGLWidget, on ANGLE D3D9 (OpenGL ES 2.0 like the Tegras; needs a
# connected desktop session), then twice on D3D11 WARP (ES 3.0: Qt's own path must still work).
# QT_RT_FORCE_ARM32_GL=1 takes the 32-bit ARM paths. Every call uses a new run folder (<Out>\cache-runs-<time>)
# and new cache folders (%LOCALAPPDATA%\qtrt-cache-srv-<time>*), so nothing gets deleted.
param([string]$Out = 'F:\qt-rt\out\tests\gl-x86', [int]$Seconds = 6)
$ErrorActionPreference = 'Continue'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$runs = Join-Path $Out "cache-runs-$stamp"
New-Item -ItemType Directory -Force $runs | Out-Null
$quick = Join-Path $Out 'quick\qtrt-quick.exe'
$glw = Join-Path $Out 'glwidget\qtrt-glwidget.exe'
$app = "qtrt-cache-srv-$stamp"
$rules = 'qt.qpa.gl.debug=true;qt.opengl.diskcache.debug=true;qt.scenegraph.general.debug=true;qt.rhi.general.debug=true'

function With([hashtable]$a, [hashtable]$b) {
    $r = @{}
    foreach ($k in $a.Keys) { $r[$k] = $a[$k] }
    foreach ($k in $b.Keys) { $r[$k] = $b[$k] }
    return $r
}
$d9 = @{ QT_RT_FORCE_ARM32_GL = '1'; QT_ANGLE_PLATFORM = 'd3d9'; QTRT_APP_NAME = $app }
$nocache = With $d9 @{ QT_DISABLE_SHADER_DISK_CACHE = '1' }
$legacy = With $d9 @{ QSG_RHI_DISABLE_DISK_CACHE = '1'; QTRT_APP_NAME = "$app-legacy" }
# the tour and the QOpenGLWidget get their own folders, so their first run is cold too
$tour = With $d9 @{ QTRT_TOUR = '1'; QTRT_APP_NAME = "$app-tour" }
$glwenv = With $d9 @{ QTRT_APP_NAME = "$app-glw" }
$es3 = @{ QT_RT_FORCE_ARM32_GL = '1'; QT_ANGLE_PLATFORM = 'warp'; QTRT_APP_NAME = "$app-es3" }
$cases = @(
    @{ n = 'quick-nocache-1'; exe = $quick; env = $nocache },
    @{ n = 'quick-nocache-2'; exe = $quick; env = $nocache },
    @{ n = 'quick-cache-1'; exe = $quick; env = $d9 },
    @{ n = 'quick-cache-2'; exe = $quick; env = $d9 },
    @{ n = 'quick-cache-3'; exe = $quick; env = $d9 },
    @{ n = 'quick-legacy-1'; exe = $quick; env = $legacy },
    @{ n = 'quick-legacy-2'; exe = $quick; env = $legacy },
    @{ n = 'tour-cache-1'; exe = $quick; env = $tour },
    @{ n = 'tour-cache-2'; exe = $quick; env = $tour },
    @{ n = 'glwidget-cache-1'; exe = $glw; env = $glwenv },
    @{ n = 'glwidget-cache-2'; exe = $glw; env = $glwenv },
    @{ n = 'quick-es3-cache-1'; exe = $quick; env = $es3 },
    @{ n = 'quick-es3-cache-2'; exe = $quick; env = $es3 }
)
# what the cache did, counted from each run's events file. disk:* are QOpenGLProgramBinaryCache's own lines, so
# they count Qt Quick (legacy mode) and QOpenGLShaderProgram alike; hits from Qt Quick's pipeline cache are not
# logged one by one (pipe:seeded says how many binaries it started with)
$marks = [ordered]@{
    'disk:save' = 'Program binary is \d+ bytes'; 'disk:hit' = 'Program binary set for program'
    'disk:fail' = 'failed to load|returned size'; 'pipe:seeded' = 'Seeded pipeline cache'
    'pipe:write' = 'Writing pipeline cache'
}
Write-Host "runs: $runs   caches: %LOCALAPPDATA%\$app*"
foreach ($c in $cases) {
    $base = Join-Path $runs $c.n
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $c.exe
    $psi.Arguments = "--log `"$base`""
    $psi.UseShellExecute = $false
    foreach ($k in 'QT_RT_FORCE_ARM32_GL', 'QT_ANGLE_PLATFORM', 'QT_QUICK_BACKEND', 'QT_OPENGL', 'QSG_RHI_BACKEND',
                   'QT_DISABLE_SHADER_DISK_CACHE', 'QSG_RHI_DISABLE_DISK_CACHE', 'QTRT_TOUR', 'QTRT_APP_NAME',
                   'QT_LOGGING_RULES', 'QSG_INFO') {
        [void]$psi.EnvironmentVariables.Remove($k)
    }
    foreach ($k in $c.env.Keys) { $psi.EnvironmentVariables[$k] = $c.env[$k] }
    $psi.EnvironmentVariables['QTRT_SECONDS'] = "$Seconds"
    $psi.EnvironmentVariables['QT_LOGGING_RULES'] = $rules
    $p = [System.Diagnostics.Process]::Start($psi)
    if (-not $p.WaitForExit(($Seconds + 40) * 1000)) {
        & "$env:SystemRoot\System32\taskkill.exe" /F /PID $p.Id | Out-Null
        Write-Host ("{0,-18} TIMEOUT (killed pid {1})" -f $c.n, $p.Id)
        continue
    }
    $res = if (Test-Path -LiteralPath "$base.result.txt") { (Get-Content -LiteralPath "$base.result.txt" -Raw).Trim() } else { 'NO RESULT' }
    $res = $res -replace 'gl_renderer="[^"]*" gl_version="[^"]*" ', ''
    Write-Host ("{0,-18} rc={1} {2}" -f $c.n, $p.ExitCode, $res)
    if (Test-Path -LiteralPath "$base.events.txt") {
        $ev = Get-Content -LiteralPath "$base.events.txt"
        $counts = foreach ($m in $marks.Keys) { '{0}={1}' -f $m, @($ev | Select-String -Pattern $marks[$m]).Count }
        Write-Host ("    " + ($counts -join ' '))
        $ev | Select-String -Pattern 'warn|crit|fatal|without a current|read at the first' |
            Where-Object { $_.Line -notmatch 'setDarkBorderToWindow' } |
            Select-Object -First 4 | ForEach-Object { Write-Host "    $($_.Line)" }
    }
}
