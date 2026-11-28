# runs ninja for at most -Seconds, then stops the tree it started (by PID); ninja resumes on the next run.
# exit 0 = build finished, 2 = chunk time ran out (run again), other = build error (see the log).
param(
    [Parameter(Mandatory = $true)][string]$BuildDir,
    [Parameter(Mandatory = $true)][string]$Log,
    [int]$Seconds = 1500,
    [int]$Jobs = 8,
    [ValidateSet('x64', 'x64_x86', 'none')][string]$VsEnv = 'none',
    [string]$Target = ''
)
$vs = 'D:\Program Files\vs22buildtools\VC\Auxiliary\Build\vcvarsall.bat'
$ninja = 'D:\Program Files\vs22buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja\ninja.exe'
$run = "`"$ninja`" -C `"$BuildDir`" -j $Jobs $Target"
if ($VsEnv -ne 'none') { $run = "call `"$vs`" $VsEnv >nul && $run" }
"=== chunk start $(Get-Date -Format s) jobs=$Jobs limit=${Seconds}s target='$Target'" | Add-Content -Encoding utf8 $Log
$p = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList '/d', '/s', '/c', "`"$run >> `"$Log`" 2>&1`"" -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit($Seconds * 1000)) {
    & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $p.Id | Out-Null
    "=== chunk TIMEOUT $(Get-Date -Format s)" | Add-Content -Encoding utf8 $Log
    exit 2
}
$rc = $p.ExitCode
"=== chunk end $(Get-Date -Format s) rc=$rc" | Add-Content -Encoding utf8 $Log
exit $rc
