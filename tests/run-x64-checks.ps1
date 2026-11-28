# Qt RT SDK, test only: runs the x64 builds of qtrt-probe and qtrt-tour on this server twice - normally, and
# with QT_RT_FORCE_WIN81_FALLBACKS=1 so the Windows 8.1 code paths (DPI stand-ins, GDI font database) run.
#   powershell -NoProfile -ExecutionPolicy Bypass -File run-x64-checks.ps1 [-Out <tests\x64\cmake>] [-Res <dir>]
param(
    [string]$Out = 'F:\qt-rt\out\tests\x64\cmake',
    [string]$Res = 'F:\qt-rt\out\x64-checks'
)
New-Item -ItemType Directory -Force $Res | Out-Null
foreach ($mode in 'normal', 'forced') {
    if ($mode -eq 'forced') { $env:QT_RT_FORCE_WIN81_FALLBACKS = '1' }
    else { Remove-Item Env:QT_RT_FORCE_WIN81_FALLBACKS -ErrorAction SilentlyContinue }
    $report = Join-Path $Out 'probe\qtrt-probe-report.txt'
    $started = Get-Date
    $p = Start-Process -FilePath (Join-Path $Out 'probe\qtrt-probe.exe') -ArgumentList '--auto' -Wait -PassThru
    "probe $mode exit $($p.ExitCode) (= FAIL lines)"
    # the probe overwrites its report; only a report from this run counts
    if ((Test-Path $report) -and (Get-Item -LiteralPath $report).LastWriteTime -ge $started) {
        Copy-Item -LiteralPath $report (Join-Path $Res "probe-$mode.txt") -Force
    } else { "probe $mode wrote no report" }
    $t = Start-Process -FilePath (Join-Path $Out 'tour\qtrt-tour.exe') `
        -ArgumentList '--rounds', '1', '--log', (Join-Path $Res "tour-$mode.txt") -Wait -PassThru
    "tour $mode exit $($t.ExitCode)"
}
Remove-Item Env:QT_RT_FORCE_WIN81_FALLBACKS -ErrorAction SilentlyContinue
