# qt rt: publishes a release folder (C:\handoff\qt-rt-<tag>) on github.com/hamed7ir/qt-rt. Double-click
# publish-release.cmd beside this file (the release folder), or run:
#   powershell -NoProfile -ExecutionPolicy Bypass -File publish-release.ps1 [-DryRun] [-CheckDownloads]
#
#  1/8 the files here match SHA256SUMS.txt, their names are GitHub-safe, RELEASE-NOTES.md is here
#  2/8 gh is signed in as hamed7ir, git has your name and e-mail (the commit gets them)
#  3/8 D:\repo\qt-rt, branch main: commits what is not committed yet (your git name; CommitSubject below), then
#      checks that the branch's files are the working tree's, byte for byte, and the release's source zip's
#  4/8 the repository hamed7ir/qt-rt: makes it (public, Description below) when it is not there
#  5/8 pushes main (new, or a fast-forward of GitHub's; never over another one), default branch = main
#  6/8 the tag <tag> on main's tip (it moves only forward along the branch)
#  7/8 the release: makes it when it is not there, uploads the files whose size or sha256 GitHub doesn't have
#      (--clobber), sets the title, RELEASE-NOTES.md and latest
#  8/8 checks what GitHub has: the files (size, uploaded, sha256), latest = <tag>, branch and tag on the commit.
#      -CheckDownloads also downloads every file through its public link (3 tries each) into
#      F:\qt-rt\work\download-check and compares the sha256
# Every step looks first and skips what is done, so after an error a second run goes on from where it stopped.
# Log: publish-log.txt beside this (a dry run: publish-dryrun-log.txt).
#   -DryRun   works in a copy of the clone (F:\qt-rt\work\dryrun-repo, commits by "qt-rt dry run"), checks the
#             branch, and only prints what it would do on GitHub
param([switch]$DryRun, [switch]$CheckDownloads)
# native tools report through exit codes (Windows PowerShell 5.1 turns their stderr into errors under 'Stop')
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Owner = 'hamed7ir'
$Repo = $Owner + '/qt-rt'
$Url = 'https://github.com/' + $Repo + '.git'
$Remote = 'github'
$Branch = 'main'
$Here = $PSScriptRoot
# the tag comes from the folder name: qt-rt-<tag>
$Tag = ''
if ((Split-Path -Leaf $Here) -match '^qt-rt-(\d+\.\d+\.\d+-rt\d+)$') { $Tag = $Matches[1] }
$Title = 'qt rt ' + $Tag
$Description = 'qt 6.12.1 for 32-bit arm windows: surface rt and surface 2, windows rt 8.1 and windows 10 15035. static, thinlto + pgo, opengl es through angle.'
# the commit for what is not committed yet in D:\repo\qt-rt (nothing is committed when it is clean). edit for a later release.
$CommitSubject = 'qt rt 6.12.1-rt1: relocatable sdks, tool paths from the environment, qtsvg, vlc check, release scripts'
$CommitBody = 'the sdks carry the toolchain file and find host-x64 beside them, the tools come from QTRT_LLVM / QTRT_MSVC / QTRT_WINSDK. no dark border warning below windows 10 1809. qtsvg in both sdks, tests\qtrt-vlcqt checks what vlc 3.0.24''s interface needs. tools\make-release.py, tests\run-release-check.py and release\publish-release.ps1 make, check and publish a release.'
$Files = @(('qt6-arm32-static-' + $Tag + '.zip'), ('qt6-arm32-static-gl-' + $Tag + '.zip'), ('host-x64-' + $Tag + '.zip'),
           ('qt-rt-' + $Tag + '-source.zip'), 'SHA256SUMS.txt')
$Notes = Join-Path $Here 'RELEASE-NOTES.md'
$Source = 'D:\repo\qt-rt'
$Clone = $Source
if ($DryRun) { $Clone = 'F:\qt-rt\work\dryrun-repo' }
$DownloadDir = 'F:\qt-rt\work\download-check'
$Log = Join-Path $Here 'publish-log.txt'
if ($DryRun) { $Log = Join-Path $Here 'publish-dryrun-log.txt' }
$script:LastCode = 0

function Say([string]$Text, [string]$Color = 'Gray') {
    Write-Host $Text -ForegroundColor $Color
    Add-Content -LiteralPath $Log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $Text) -Encoding UTF8
}

function Format-Args([string[]]$Arguments) {
    ($Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
}

# runs a tool with its output on the screen; a non-zero exit code stops the run.
# -GitHub: a step that changes something on GitHub (a dry run only prints it)
function Invoke-Tool([string]$Exe, [string[]]$Arguments, [switch]$GitHub) {
    $line = $Exe + ' ' + (Format-Args $Arguments)
    if ($GitHub -and $DryRun) {
        Say ('  [dry run] would run: ' + $line) 'Yellow'
        return
    }
    Say ('  > ' + $line) 'Cyan'
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw ('{0} ended with exit code {1}' -f [System.IO.Path]::GetFileName($Exe), $LASTEXITCODE) }
}

# a tool's standard output as one string (its error output hidden); its exit code in $script:LastCode
function Get-ToolOutput([string]$Exe, [string[]]$Arguments) {
    $out = & $Exe @Arguments 2>$null
    $script:LastCode = $LASTEXITCODE
    if ($null -eq $out) { return '' }
    return ((@($out) | ForEach-Object { [string]$_ }) -join "`n").Trim()
}

# gh's JSON answer, or $null when gh fails (a repository or release that isn't there)
function Get-Json([string[]]$Arguments) {
    $text = Get-ToolOutput 'gh' $Arguments
    if ($script:LastCode -ne 0 -or $text -eq '') { return $null }
    return ($text | ConvertFrom-Json)
}

# the commit a ref points to on GitHub, '' when it isn't there (or the repository isn't)
function Get-RemoteRef([string]$Ref) {
    if (-not $script:RepoThere) { return '' }
    $text = Get-ToolOutput 'git' @('ls-remote', $Url, $Ref)
    if ($script:LastCode -ne 0) { throw ('git ls-remote ' + $Url + ' failed') }
    foreach ($l in ($text -split "`n")) {
        $parts = $l -split "`t"
        if ($parts.Count -eq 2 -and $parts[1] -eq $Ref) { return $parts[0] }
    }
    return ''
}

# commit A is B or an ancestor of B, in the clone (after a fetch, so A is there)
function Test-Ancestor([string]$A, [string]$B) {
    $null = Get-ToolOutput 'git' @('-C', $Clone, 'merge-base', '--is-ancestor', $A, $B)
    return ($script:LastCode -eq 0)
}

# name -> size, state, digest of a release's files (all pages)
function Get-Assets($ReleaseId) {
    $text = Get-ToolOutput 'gh' @('api', '--paginate', ('repos/' + $Repo + '/releases/' + $ReleaseId + '/assets?per_page=100'),
                                  '--jq', '.[] | [.name, .size, .state, .digest] | @tsv')
    if ($script:LastCode -ne 0) { throw 'could not list the release files' }
    $have = New-Object 'System.Collections.Generic.Dictionary[string,object]'
    foreach ($l in ($text -split "`n")) {
        $parts = $l.TrimEnd("`r") -split "`t"
        if ($parts.Count -ge 3 -and $parts[0] -ne '') {
            $d = ''
            if ($parts.Count -ge 4) { $d = $parts[3].Trim() }
            $have[$parts[0]] = [pscustomobject]@{ Size = [int64]$parts[1]; State = $parts[2].Trim(); Digest = $d }
        }
    }
    return , $have
}

# the release has this file complete: same size, upload finished, GitHub's sha256 (when it shows one) = ours
function Test-Asset($Have, [string]$Name, [int64]$Size, [string]$Sha) {
    if (-not $Have.ContainsKey($Name)) { return $false }
    $a = $Have[$Name]
    if ($a.Size -ne $Size -or $a.State -ne 'uploaded') { return $false }
    return ($a.Digest -eq '' -or $a.Digest -eq ('sha256:' + $Sha))
}

function Get-Sha([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }

# git's blob id of some bytes ("blob <size>\0" + bytes, sha1): .gitattributes says "* -text", so the branch keeps
# every file byte for byte and this is what ls-tree shows
$script:Sha1 = [System.Security.Cryptography.SHA1]::Create()
function Get-BlobId([byte[]]$Bytes) {
    $head = [System.Text.Encoding]::ASCII.GetBytes('blob ' + $Bytes.Length + [char]0)
    $all = New-Object byte[] ($head.Length + $Bytes.Length)
    [Array]::Copy($head, $all, $head.Length)
    [Array]::Copy($Bytes, 0, $all, $head.Length, $Bytes.Length)
    return (($script:Sha1.ComputeHash($all) | ForEach-Object { $_.ToString('x2') }) -join '')
}

# 1/8
function Test-ReleaseFiles {
    if ($Tag -eq '') { throw ('this folder is not named qt-rt-<tag> (it is ' + (Split-Path -Leaf $Here) + ')') }
    $sums = Join-Path $Here 'SHA256SUMS.txt'
    if (-not (Test-Path -LiteralPath $sums)) { throw ('missing ' + $sums) }
    $listed = @()
    foreach ($line in Get-Content -LiteralPath $sums) {
        if ($line -match '^([0-9a-f]{64})  (\S.*)$') {
            $name = $Matches[2]
            if ($Files -cnotcontains $name -and $name -cne 'RELEASE-NOTES.md') { throw ('SHA256SUMS.txt lists ' + $name + ', which is not a release file') }
            $p = Join-Path $Here $name
            if (-not (Test-Path -LiteralPath $p)) { throw ('missing ' + $p) }
            if ((Get-Sha $p) -ne $Matches[1]) { throw ($name + ' does not match SHA256SUMS.txt') }
            $listed += $name
        }
    }
    foreach ($f in ($Files + 'RELEASE-NOTES.md')) {
        if ($f -ceq 'SHA256SUMS.txt') { continue }
        if ($listed -cnotcontains $f) { throw ('SHA256SUMS.txt does not list ' + $f) }
    }
    foreach ($f in $Files) {
        # GitHub renames release files with other characters
        if ($f -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw ('GitHub would rename ' + $f) }
    }
    Say ('  1/8 the ' + $listed.Count + ' files match SHA256SUMS.txt, RELEASE-NOTES.md is here') 'Green'
}

# 3/8: the branch's files = the working tree of D:\repo\qt-rt, byte for byte, and = the release's source zip
function Test-Branch {
    $tree = @{}
    $text = Get-ToolOutput 'git' @('-C', $Clone, '-c', 'core.quotepath=false', 'ls-tree', '-r', ('refs/heads/' + $Branch))
    if ($script:LastCode -ne 0) { throw ('git ls-tree ' + $Branch + ' failed') }
    foreach ($l in ($text -split "`n")) {
        if ($l -match '^\d+ blob ([0-9a-f]{40})\t(.+)$') { $tree[$Matches[2]] = $Matches[1] }
    }
    # an empty answer is a failure, not a pass
    if ($tree.Count -lt 20) { throw ('the branch ' + $Branch + ' has only ' + $tree.Count + ' files') }
    $n = 0
    foreach ($f in Get-ChildItem -LiteralPath $Source -Recurse -File -Force) {
        $rel = $f.FullName.Substring($Source.Length + 1).Replace('\', '/')
        if ($rel.StartsWith('.git/') -or $rel -match '(^|/)__pycache__/') { continue }
        if (-not $tree.ContainsKey($rel)) { throw ('the branch has no ' + $rel) }
        if ($tree[$rel] -ne (Get-BlobId ([System.IO.File]::ReadAllBytes($f.FullName)))) { throw ('the branch''s ' + $rel + ' is not the working tree''s') }
        $n++
    }
    if ($n -ne $tree.Count) { throw ('the branch has ' + $tree.Count + ' files, the working tree ' + $n) }
    # the source zip of the release: qt-rt-<tag>/<path> for every file of the branch
    $zipPath = Join-Path $Here ('qt-rt-' + $Tag + '-source.zip')
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $m = 0
        $prefix = 'qt-rt-' + $Tag + '/'
        foreach ($e in $zip.Entries) {
            if ($e.FullName.EndsWith('/')) { continue }
            if (-not $e.FullName.StartsWith($prefix)) { throw ('the source zip has ' + $e.FullName + ' outside ' + $prefix) }
            $rel = $e.FullName.Substring($prefix.Length)
            if (-not $tree.ContainsKey($rel)) { throw ('the source zip has ' + $rel + ', the branch has not') }
            $s = $e.Open()
            try {
                $ms = New-Object System.IO.MemoryStream
                $s.CopyTo($ms)
                $bytes = $ms.ToArray()
            } finally { $s.Dispose() }
            if ($tree[$rel] -ne (Get-BlobId $bytes)) { throw ('the source zip''s ' + $rel + ' is not the branch''s') }
            $m++
        }
    } finally { $zip.Dispose() }
    if ($m -ne $tree.Count) { throw ('the source zip has ' + $m + ' files, the branch ' + $tree.Count) }
    Say ('      the branch''s ' + $n + ' files = the working tree, byte for byte, and = the release''s source zip') 'Green'
}

Set-Location -LiteralPath $Here
Say ''
if ($DryRun) { Say 'qt rt release: DRY RUN (a copy of the clone, nothing changes on GitHub)' 'Yellow' } else { Say ('qt rt release ' + $Tag) 'White' }
try {
    # 1. the files here
    Test-ReleaseFiles

    # 2. gh and git
    foreach ($t in @('git', 'gh')) {
        if (-not (Get-Command $t -ErrorAction SilentlyContinue)) { throw ($t + ' is not on PATH') }
    }
    $login = Get-ToolOutput 'gh' @('api', 'user', '--jq', '.login')
    if ($script:LastCode -ne 0 -or $login -ne $Owner) { throw ('gh is not signed in as ' + $Owner + ' (it says "' + $login + '"): run gh auth login') }
    if ($DryRun) {
        $env:GIT_AUTHOR_NAME = 'qt-rt dry run'
        $env:GIT_AUTHOR_EMAIL = 'dryrun@localhost'
        $env:GIT_COMMITTER_NAME = 'qt-rt dry run'
        $env:GIT_COMMITTER_EMAIL = 'dryrun@localhost'
    } else {
        $gname = Get-ToolOutput 'git' @('-C', $Source, 'config', 'user.name')
        $gmail = Get-ToolOutput 'git' @('-C', $Source, 'config', 'user.email')
        if ($gname -eq '' -or $gmail -eq '') { throw 'git has no user.name / user.email for the commit: git config --global user.name ... / user.email ...' }
    }
    Say ('  2/8 gh is signed in as ' + $login) 'Green'
    $info = Get-Json @('repo', 'view', $Repo, '--json', 'visibility,defaultBranchRef')
    $script:RepoThere = ($null -ne $info)
    $pending = Get-ToolOutput 'git' @('-C', $Source, 'status', '--porcelain')
    if (-not $DryRun) {
        Write-Host ''
        if ($pending -ne '') {
            Write-Host ('it commits the ' + @($pending -split "`n").Count + ' changed files in ' + $Source + ' on ' + $Branch + ' (your git name):') -ForegroundColor Yellow
            Write-Host ('  "' + $CommitSubject + '"') -ForegroundColor Yellow
        }
        if (-not $script:RepoThere) { Write-Host ('it makes the public repository ' + $Repo + ',') -ForegroundColor Yellow }
        Write-Host ('pushes ' + $Branch + ', puts the tag ' + $Tag + ' on it, uploads the release files and makes ' + $Tag + ' the latest release (public).') -ForegroundColor Yellow
        $null = Read-Host 'press enter to start, or close this window to stop'
    }

    # 3. the branch
    if ($DryRun) {
        if (-not (Test-Path -LiteralPath (Join-Path $Clone '.git'))) {
            Invoke-Tool 'git' @('clone', '--quiet', '--branch', $Branch, $Source, $Clone)
            Invoke-Tool 'git' @('-C', $Clone, 'config', 'core.autocrlf', 'false')
        }
        # the working tree as the real run commits it (robocopy /MIR without .git: exit codes below 8 are fine)
        & robocopy.exe $Source $Clone /MIR /XD .git __pycache__ /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { throw ('robocopy into ' + $Clone + ' failed (' + $LASTEXITCODE + ')') }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Clone '.git'))) { throw ($Clone + ' is not a git clone') }
    $head = Get-ToolOutput 'git' @('-C', $Clone, 'symbolic-ref', '--short', 'HEAD')
    if ($head -ne $Branch) { throw ($Clone + ' is on "' + $head + '", not ' + $Branch) }
    $status = Get-ToolOutput 'git' @('-C', $Clone, 'status', '--porcelain')
    if ($status -ne '') {
        Say ('      ' + @($status -split "`n").Count + ' changed files to commit')
        Invoke-Tool 'git' @('-C', $Clone, '-c', 'core.autocrlf=false', 'add', '-A')
        Invoke-Tool 'git' @('-C', $Clone, '-c', 'core.autocrlf=false', 'commit', '--quiet', '-m', $CommitSubject, '-m', $CommitBody)
    }
    $tip = Get-ToolOutput 'git' @('-C', $Clone, 'rev-parse', '-q', '--verify', ('refs/heads/' + $Branch))
    if ($tip -eq '') { throw ('there is no branch ' + $Branch) }
    Say ('  3/8 branch ' + $Branch + ': ' + $tip) 'Green'
    Test-Branch

    # 4. the repository
    if ($script:RepoThere) {
        if ($info.visibility -ne 'PUBLIC') { throw ($Repo + ' is ' + $info.visibility + ', not public; not changing that') }
        Say ('  4/8 ' + $Repo + ' is there (public)') 'Green'
    } else {
        Invoke-Tool 'gh' @('repo', 'create', $Repo, '--public', '--description', $Description) -GitHub
        if (-not $DryRun) {
            $info = Get-Json @('repo', 'view', $Repo, '--json', 'visibility,defaultBranchRef')
            if ($null -eq $info) { throw ('gh made no ' + $Repo) }
            $script:RepoThere = $true
            Say ('  4/8 made ' + $Repo) 'Green'
        }
    }

    # 5. the push and the default branch
    $have = Get-ToolOutput 'git' @('-C', $Clone, 'remote', 'get-url', $Remote)
    if ($script:LastCode -ne 0) {
        Invoke-Tool 'git' @('-C', $Clone, 'remote', 'add', $Remote, $Url)
    } elseif ($have -ne $Url) {
        throw ('the clone''s remote "' + $Remote + '" is ' + $have + ', not ' + $Url)
    }
    $onGitHub = Get-RemoteRef ('refs/heads/' + $Branch)
    if ($onGitHub -eq $tip) {
        Say ('  5/8 GitHub has ' + $Branch + ' already') 'Green'
    } else {
        if ($onGitHub -ne '') {
            Invoke-Tool 'git' @('-C', $Clone, 'fetch', '--quiet', $Remote, ('refs/heads/' + $Branch))
            if (-not (Test-Ancestor $onGitHub $tip)) {
                throw ('GitHub''s ' + $Branch + ' is ' + $onGitHub + ', which this clone''s ' + $tip + ' does not build on; not overwriting it')
            }
        }
        Invoke-Tool 'git' @('-C', $Clone, 'push', $Remote, ('refs/heads/' + $Branch + ':refs/heads/' + $Branch)) -GitHub
        if (-not $DryRun) {
            $onGitHub = Get-RemoteRef ('refs/heads/' + $Branch)
            if ($onGitHub -ne $tip) { throw ('after the push GitHub''s ' + $Branch + ' is "' + $onGitHub + '", not ' + $tip) }
            Say ('  5/8 ' + $Branch + ' pushed') 'Green'
        }
    }
    if ($script:RepoThere -and -not $DryRun) {
        $info = Get-Json @('repo', 'view', $Repo, '--json', 'visibility,defaultBranchRef')
        if ($info.defaultBranchRef.name -ne $Branch) { Invoke-Tool 'gh' @('repo', 'edit', $Repo, '--default-branch', $Branch) -GitHub }
    }

    # 6. the tag
    $tagRef = 'refs/tags/' + $Tag
    $tagged = Get-ToolOutput 'git' @('-C', $Clone, 'rev-parse', '-q', '--verify', ($tagRef + '^{commit}'))
    if ($script:LastCode -ne 0 -or $tagged -eq '') {
        Invoke-Tool 'git' @('-C', $Clone, 'tag', $Tag, ('refs/heads/' + $Branch))
    } elseif ($tagged -ne $tip) {
        if (-not (Test-Ancestor $tagged $tip)) { throw ('the clone''s tag ' + $Tag + ' is on ' + $tagged + ', which the branch does not build on') }
        Invoke-Tool 'git' @('-C', $Clone, 'tag', '-f', $Tag, ('refs/heads/' + $Branch))
    }
    $remoteTag = Get-RemoteRef $tagRef
    if ($remoteTag -eq $tip) {
        Say ('  6/8 GitHub has the tag ' + $Tag + ' on ' + $Branch + ' already') 'Green'
    } else {
        if ($remoteTag -ne '' -and -not (Test-Ancestor $remoteTag $tip)) {
            throw ('GitHub''s tag ' + $Tag + ' is on ' + $remoteTag + ', not on the branch; not moving it')
        }
        if ($remoteTag -ne '') { Say ('      the tag is on ' + $remoteTag.Substring(0, 10) + ': moving it forward to the branch tip') }
        Invoke-Tool 'git' @('-C', $Clone, 'push', $Remote, ('+' + $tagRef + ':' + $tagRef)) -GitHub
        if (-not $DryRun) {
            if ((Get-RemoteRef $tagRef) -ne $tip) { throw ('after the push GitHub''s tag ' + $Tag + ' is not on ' + $tip) }
            Say ('  6/8 tag ' + $Tag + ' on ' + $tip) 'Green'
        }
    }

    # 7. the release and its files
    $release = $null
    if ($script:RepoThere) { $release = Get-Json @('api', ('repos/' + $Repo + '/releases/tags/' + $Tag)) }
    if ($null -eq $release) {
        Invoke-Tool 'gh' @('release', 'create', $Tag, '--repo', $Repo, '--title', $Title, '--notes-file', $Notes, '--latest', '--verify-tag') -GitHub
        if (-not $DryRun) {
            $release = Get-Json @('api', ('repos/' + $Repo + '/releases/tags/' + $Tag))
            if ($null -eq $release) { throw ('gh made no release ' + $Tag) }
        }
    }
    $todo = @()
    if ($null -ne $release) {
        $assets = Get-Assets $release.id
        foreach ($f in $Files) {
            $p = Join-Path $Here $f
            if (-not (Test-Asset $assets $f (Get-Item -LiteralPath $p).Length (Get-Sha $p))) { $todo += $p }
        }
        $others = @($assets.Keys | Where-Object { $Files -cnotcontains $_ })
        if ($others.Count -gt 0) { Say ('      other files on the release, left alone: ' + ($others -join ', ')) 'Yellow' }
    } else {
        $todo = @($Files | ForEach-Object { Join-Path $Here $_ })
    }
    if ($todo.Count -gt 0) {
        Say ('      ' + $todo.Count + ' files to upload (the gl sdk is about 400 MB, give it a while)')
        Invoke-Tool 'gh' (@('release', 'upload', $Tag, '--repo', $Repo, '--clobber') + $todo) -GitHub
    } else {
        Say ('      the release has the ' + $Files.Count + ' files already')
    }
    $isLatest = $false
    if ($script:RepoThere) {
        $latest = Get-Json @('api', ('repos/' + $Repo + '/releases/latest'))
        if ($null -ne $latest -and $latest.tag_name -eq $Tag) { $isLatest = $true }
    }
    if ($null -ne $release -and ($release.prerelease -or $release.draft -or -not $isLatest -or $release.name -ne $Title)) {
        Invoke-Tool 'gh' @('release', 'edit', $Tag, '--repo', $Repo, '--title', $Title, '--notes-file', $Notes, '--prerelease=false', '--draft=false', '--latest') -GitHub
    } elseif ($null -ne $release) {
        Invoke-Tool 'gh' @('release', 'edit', $Tag, '--repo', $Repo, '--notes-file', $Notes) -GitHub
    }
    if ($DryRun) {
        Say ''
        Say 'DRY RUN DONE: the files and the branch are right and gh is ready; nothing was changed on GitHub.' 'Green'
        Say ('(the dry-run copy of the clone stays in ' + $Clone + ')')
        exit 0
    }
    Say '  7/8 files uploaded, the release is the latest one' 'Green'

    # 8. what GitHub has now
    $release = Get-Json @('api', ('repos/' + $Repo + '/releases/tags/' + $Tag))
    if ($null -eq $release -or $release.prerelease -or $release.draft) { throw ('the release ' + $Tag + ' is missing, a draft or a pre-release') }
    $assets = Get-Assets $release.id
    foreach ($f in $Files) {
        $p = Join-Path $Here $f
        $sha = Get-Sha $p
        if (-not (Test-Asset $assets $f (Get-Item -LiteralPath $p).Length $sha)) { throw ($f + ' on GitHub is not complete or not the same') }
        Say ('      ' + $f + '  sha256 ' + $sha + '  = GitHub') 'Green'
    }
    $latest = Get-Json @('api', ('repos/' + $Repo + '/releases/latest'))
    if ($null -eq $latest -or $latest.tag_name -ne $Tag) { throw ('GitHub''s latest release is not ' + $Tag) }
    if ((Get-RemoteRef ('refs/heads/' + $Branch)) -ne $tip -or (Get-RemoteRef $tagRef) -ne $tip) { throw 'GitHub''s branch or tag is not on the release commit' }
    Say ('      latest release = ' + $Tag + ', branch and tag on ' + $tip.Substring(0, 10)) 'Green'
    if ($CheckDownloads) {
        Say '      downloading every file through its public link...'
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $null = New-Item -ItemType Directory -Force $DownloadDir
        $wc = New-Object System.Net.WebClient
        $bad = @()
        foreach ($f in $Files) {
            $want = Get-Sha (Join-Path $Here $f)
            $dst = Join-Path $DownloadDir $f
            $got = ''
            # up to 3 tries: one dropped connection is not a broken file
            for ($try = 1; $try -le 3; $try++) {
                try {
                    $wc.DownloadFile(('https://github.com/' + $Repo + '/releases/download/' + $Tag + '/' + $f), $dst)
                    $got = Get-Sha $dst
                    if ($got -eq $want) { break }
                    $why = 'sha256 ' + $got
                } catch {
                    $e = $_.Exception
                    while ($null -ne $e.InnerException) { $e = $e.InnerException }   # the real cause
                    $why = $e.Message
                    $got = 'download failed: ' + $why
                }
                if ($try -lt 3) { Say ('      ' + $f + ': ' + $why + ' - trying again') 'Yellow'; Start-Sleep -Seconds 5 }
            }
            if ($got -ne $want) { $bad += ($f + ' -> ' + $got) } else { Say ('      ' + $f + ' downloads right') 'Green' }
        }
        $wc.Dispose()
        if ($bad.Count -gt 0) {
            foreach ($b in $bad) { Say ('      wrong: ' + $b) 'Red' }
            throw ($bad.Count.ToString() + ' files did not download right 3 times (run this again: it uploads a file again when its size or sha256 is wrong)')
        }
    }
    Say ('  8/8 released: https://github.com/' + $Repo + '/releases/tag/' + $Tag) 'Green'
    Say ''
    Say 'ALL DONE.' 'Green'
    exit 0
} catch {
    Say ''
    Say ('STOPPED: ' + $_.Exception.Message) 'Red'
    Say 'fix that and run this again: it skips the steps that are done.' 'Red'
    exit 1
}
