# Qt RT gl sdk: smoke runs of the x86 test apps on this server (scripts\build-gl-tests.cmd x86 first).
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-gl-checks.ps1 [-Out F:\qt-rt\out\tests\gl-x86] [-Seconds 8]
# QT_RT_FORCE_ARM32_GL=1 takes the 32-bit ARM code paths (feature level probe, Qt Quick on OpenGL ES, the software
# fallback). Each run writes <run>.result.txt / .events.txt / .png into <Out>\runs; the summary goes to the console.
param([string]$Out = 'F:\qt-rt\out\tests\gl-x86', [int]$Seconds = 8)
$ErrorActionPreference = 'Continue'
$runs = Join-Path $Out 'runs'
New-Item -ItemType Directory -Force $runs | Out-Null
$quick = Join-Path $Out 'quick\qtrt-quick.exe'
$glw = Join-Path $Out 'glwidget\qtrt-glwidget.exe'
# a copy of qtrt-quick without the angle dlls next to it: must fall back to the software renderer
$noangle = Join-Path $Out 'quick-noangle'
New-Item -ItemType Directory -Force $noangle | Out-Null
Copy-Item -LiteralPath $quick -Destination $noangle -Force

$cases = @(
    @{ n = 'glwidget-arm32';      exe = $glw;   env = @{ QT_RT_FORCE_ARM32_GL = '1' } },
    @{ n = 'quick-arm32';         exe = $quick; env = @{ QT_RT_FORCE_ARM32_GL = '1' } },
    @{ n = 'quick-arm32-warp';    exe = $quick; env = @{ QT_RT_FORCE_ARM32_GL = '1'; QT_ANGLE_PLATFORM = 'warp' } },
    @{ n = 'quick-arm32-d3d9';    exe = $quick; env = @{ QT_RT_FORCE_ARM32_GL = '1'; QT_ANGLE_PLATFORM = 'd3d9' } },
    @{ n = 'quick-arm32-noangle'; exe = (Join-Path $noangle 'qtrt-quick.exe'); env = @{ QT_RT_FORCE_ARM32_GL = '1' } },
    @{ n = 'quick-software';      exe = $quick; env = @{ QT_QUICK_BACKEND = 'software' } },
    @{ n = 'quick-x86-default';   exe = $quick; env = @{} }
)
foreach ($c in $cases) {
    $base = Join-Path $runs $c.n
    Remove-Item -LiteralPath "$base.result.txt", "$base.events.txt", "$base.png" -ErrorAction SilentlyContinue
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $c.exe
    $psi.Arguments = "--log `"$base`""
    $psi.UseShellExecute = $false
    foreach ($k in 'QT_RT_FORCE_ARM32_GL', 'QT_ANGLE_PLATFORM', 'QT_QUICK_BACKEND', 'QT_OPENGL', 'QSG_RHI_BACKEND') {
        [void]$psi.EnvironmentVariables.Remove($k)
    }
    foreach ($k in $c.env.Keys) { $psi.EnvironmentVariables[$k] = $c.env[$k] }
    $psi.EnvironmentVariables['QTRT_SECONDS'] = "$Seconds"
    $p = [System.Diagnostics.Process]::Start($psi)
    if (-not $p.WaitForExit(($Seconds + 40) * 1000)) {
        & "$env:SystemRoot\System32\taskkill.exe" /F /PID $p.Id | Out-Null
        Write-Host ("{0,-20} TIMEOUT (killed pid {1})" -f $c.n, $p.Id)
        continue
    }
    $res = if (Test-Path -LiteralPath "$base.result.txt") { (Get-Content -LiteralPath "$base.result.txt" -Raw).Trim() } else { 'NO RESULT' }
    Write-Host ("{0,-20} rc={1} {2}" -f $c.n, $p.ExitCode, $res)
    if (Test-Path -LiteralPath "$base.events.txt") {
        Get-Content -LiteralPath "$base.events.txt" | Select-String -Pattern 'warn|crit|fatal|Qt RT|ANGLE|EGL|fail' |
            Select-Object -First 6 | ForEach-Object { Write-Host "    $($_.Line)" }
    }
}
