<#
.SYNOPSIS
VQ-RT-E1: build the pinned Godot source plus the ordered ray-tracing lane patches on the Windows workstation.

.DESCRIPTION
Windows counterpart of build_lane.sh. <WorkDir>\godot is created on first use as a shallow checkout of the
pinned commit. Every patches\*.patch is applied in name order to a clean tree before each build, so an empty
patch directory reproduces the official engine. SCons finds Visual Studio itself (as
tools\graphics\native\build.py does); run from any PowerShell, no Developer prompt needed.

Prerequisites: Git, Python 3.11+, Visual Studio 2026 with C++ tools and the Windows SDK, and
python -m pip install scons==4.10.1 zstandard

Set RT_REALISM=1 to append the research series to the standard lane.

Owner rule: C: stays free. WorkDir defaults to F:, then U:, then D:, and C: is refused.
For C.1 use -Target pair with a new directory on F:, U: or D: and no extra options. This builds both
targets from one pinned checkout and writes engine-pair.json only after both builds succeed.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools\graphics\raytracing\build_lane.ps1 -Target editor -Jobs 8
.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools\graphics\raytracing\build_lane.ps1 -Target pair -WorkDir F:\openrc-rt-c1
#>
[CmdletBinding()]
param(
    [string]$WorkDir = '',
    [ValidateSet('editor', 'template_release', 'pair')]
    [string]$Target = 'editor',
    [int]$Jobs = 8,
    [string]$Extra = ''
)

$ErrorActionPreference = 'Stop'

$Pin = 'cafc17a192acf67903910a68aeb3c076c0907a4b'
$PatchDir = Join-Path -Path $PSScriptRoot -ChildPath 'patches'
$Pair = $Target -eq 'pair'
if ($Pair) {
    if ($WorkDir -notmatch '^[FUD]:[\\/]') { throw 'A pair requires a new -WorkDir on F:, U: or D:.' }
    if ($Jobs -lt 1) { throw 'A pair requires a positive number of jobs.' }
    if ($Extra -or ($env:RT_REALISM -and $env:RT_REALISM -ne '0')) {
        throw 'A pair requires the regular lane without RT_REALISM or -Extra.'
    }
    foreach ($name in @('SCONSFLAGS', 'SCONS_CACHE', 'CUSTOM_MODULES', 'BUILD_NAME', 'GODOT_VERSION_STATUS',
                        'GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'CL', '_CL_', 'LINK', '_LINK_')) {
        if ([Environment]::GetEnvironmentVariable($name)) { throw "Unset $name before building a pair." }
    }
}

if ([string]::IsNullOrEmpty($WorkDir)) {
    foreach ($drive in @('F', 'U', 'D')) {
        if (Test-Path -LiteralPath ($drive + ':\')) {
            $WorkDir = $drive + ':\openrc-rt-lane'
            break
        }
    }
    if ([string]::IsNullOrEmpty($WorkDir)) {
        throw 'No F:, U: or D: drive is available. C: must stay free; pass -WorkDir on another drive.'
    }
}
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
if ($WorkDir.StartsWith('C:', [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing WorkDir '$WorkDir': C: must stay free (owner rule). Use F:, U: or D:."
}
if ($Pair) {
    # Refuse junctions that could put the build on the system drive.
    for ($dir = [System.IO.DirectoryInfo]::new($WorkDir); $null -ne $dir; $dir = $dir.Parent) {
        if ($dir.Exists -and ($dir.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing redirected build directory: $dir"
        }
    }
    New-Item -ItemType Directory -Path $WorkDir | Out-Null
    $env:TEMP = $env:TMP = $env:TMPDIR = $WorkDir
    $env:PYTHONPYCACHEPREFIX = Join-Path $WorkDir 'pycache'
    $env:OPENRC_TELEMETRY_DISABLE = '1'
}

# Run a native command, append its output to the log (or the console) and return its exit code.
# Native stderr must not become a terminating error, so the preference is relaxed inside.
function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments, [string]$Log = '', [string]$Cwd = '')
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    if ($Cwd -ne '') { Push-Location -LiteralPath $Cwd }
    try {
        if ($Log -ne '') {
            & $Exe @Arguments 2>&1 | ForEach-Object { $_.ToString() } | Out-File -LiteralPath $Log -Append -Encoding ascii
        } else {
            & $Exe @Arguments 2>&1 | ForEach-Object { $_.ToString() } | Write-Host
        }
        return $LASTEXITCODE
    } finally {
        if ($Cwd -ne '') { Pop-Location }
        $ErrorActionPreference = $previous
    }
}

function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments, [string]$Cwd = '')
    $code = Invoke-Native -Exe $Exe -Arguments $Arguments -Cwd $Cwd
    if ($code -ne 0) { throw "$Exe $($Arguments -join ' ') failed with exit code $code" }
}

function Get-GitText {
    param([string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $text = & git -C $Src @Arguments 2>$null
        if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed with exit code $LASTEXITCODE" }
        return ($text | Out-String).Trim()
    } finally {
        $ErrorActionPreference = $previous
    }
}

# Prerequisites.
if ($null -eq (Get-Command -Name 'git' -ErrorAction SilentlyContinue)) {
    throw 'git was not found on PATH. Install Git for Windows.'
}
if ($null -eq (Get-Command -Name 'python' -ErrorAction SilentlyContinue)) {
    throw 'python was not found on PATH. Install Python 3.11 or newer.'
}
$sconsCode = Invoke-Native -Exe 'python' -Arguments @('-c', 'import SCons')
if ($sconsCode -ne 0) {
    throw 'SCons is missing for this Python. Install it with: python -m pip install scons==4.10.1'
}
if (-not (Test-Path -LiteralPath $PatchDir)) {
    throw "Patch directory not found: $PatchDir"
}

if (-not $Pair) { New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null }
$Src = Join-Path -Path $WorkDir -ChildPath 'godot'
$Receipt = Join-Path $WorkDir 'engine-pair.json'
if (Test-Path -LiteralPath $Receipt) { throw 'Use a different directory to preserve the existing engine pair.' }

$patches = @(Get-ChildItem -LiteralPath $PatchDir -Filter '*.patch' -File | Sort-Object -Property Name)
if ($Pair) {
    # Freeze the verified bytes before the fetch and apply those same copies to both targets.
    $expected = @(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'patches.sha256'))
    if ($expected.Count -ne 21 -or $patches.Count -ne $expected.Count) { throw 'Unexpected regular patch set.' }
    $snapshot = New-Item -ItemType Directory -Path (Join-Path $WorkDir 'patches')
    $records = @()
    for ($i = 0; $i -lt $patches.Count; ++$i) {
        $patch = Copy-Item -LiteralPath $patches[$i].FullName -Destination $snapshot.FullName -PassThru
        $hash = (Get-FileHash -LiteralPath $patch.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($expected[$i] -cne "$hash  $($patch.Name)") { throw "Regular patch mismatch: $($patch.Name)" }
        $records += [ordered]@{ name = $patch.Name; sha256 = $hash }
        $patches[$i] = $patch
    }
}

if (-not (Test-Path -LiteralPath (Join-Path -Path $Src -ChildPath '.git'))) {
    New-Item -ItemType Directory -Force -Path $Src | Out-Null
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'init', '-q')
    # Patches are LF text: the checkout must not be rewritten to CRLF.
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'config', 'core.autocrlf', 'false')
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'config', 'core.longpaths', 'true')
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'remote', 'add', 'origin', 'https://github.com/godotengine/godot.git')
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'fetch', '-q', '--depth', '1', 'origin', $Pin)
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'checkout', '-q', 'FETCH_HEAD')
}
Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'config', 'core.autocrlf', 'false')

$head = Get-GitText -Arguments @('rev-parse', 'HEAD')
if ($head -ne $Pin) {
    Write-Error "source is not at the pin: HEAD=$head expected=$Pin"
    exit 2
}

# Only development builds reuse a checkout. A fresh pair must match the pin, including the index.
if ($Pair) {
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'diff', '--quiet', 'HEAD', '--')
    if (Get-GitText -Arguments @('ls-files', '--others')) { throw 'Unexpected files in fresh checkout.' }
} else {
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'checkout', '-q', '--', '.')
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'clean', '-qfd', '-e', 'bin', '-e', '*.obj', '-e', '*.o',
        '-e', '*.lib', '-e', '*.pdb', '-e', '*.exp', '-e', '.scons*', '-e', '*.gen.*')
}

$applied = New-Object -TypeName 'System.Collections.Generic.List[string]'
if ($env:RT_REALISM -eq '1') {
    $realism = Join-Path $PSScriptRoot '..\..\..\research\performance\raytracing\realism'
    $series = @(Get-Content -LiteralPath (Join-Path $realism 'series'))
    if ($series.Count -eq 0) { throw 'Empty realism series' }
    $patches = @($patches)
    foreach ($name in $series) {
        if ($name -cnotmatch '^[a-z0-9-]+[.]patch$') { throw "Invalid realism entry: $name" }
        $patches += Get-Item -LiteralPath (Join-Path $realism $name)
    }
}
foreach ($patch in $patches) {
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'apply', '--check', $patch.FullName)
    if ($Pair) {
        Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'apply', '--index', $patch.FullName)
    } else {
        Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'apply', $patch.FullName)
    }
    $hash = (Get-FileHash -LiteralPath $patch.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($Pair -and $records[$applied.Count].sha256 -cne $hash) { throw 'Patch changed during application.' }
    $applied.Add($patch.Name + ':' + $hash)
}
$appliedText = 'none'
if ($applied.Count -gt 0) { $appliedText = $applied -join ' ' }

# AccessKit, d3d12, angle and winrt require separate SDKs. The production kernel already
# registers OpenRCNativeFireflies, so leave the module from 0020 disabled for both targets.
$options = @('platform=windows', 'arch=x86_64', 'd3d12=no', 'angle=no', 'accesskit=no', 'winrt=no', 'debug_symbols=no')
$targets = @($Target)
if ($Pair) {
    $options += @('vulkan=yes', 'module_openrc_fireflies_enabled=no')
    $targets = @('editor', 'template_release')
    $tree = Get-GitText -Arguments @('write-tree')
    $metadata = [ordered]@{
        schema = 1
        variant = 'windows-rt'
        godot_commit = $Pin
        patches = $records
        scons_args = $options
    }
} elseif (-not [string]::IsNullOrWhiteSpace($Extra)) {
    $options += @($Extra.Split(' ', [System.StringSplitOptions]::RemoveEmptyEntries))
}

function Get-EngineHash {
    param([string]$Path)
    $file = Get-Item -LiteralPath $Path
    if ($file.PSIsContainer -or ($file.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        throw "Invalid engine executable: $Path"
    }
    # Check the PE signature, AMD64 machine, executable (non-DLL) flags and PE32+ format.
    $reader = [IO.BinaryReader]::new($file.OpenRead())
    try {
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw "Missing DOS header: $Path" }
        $reader.BaseStream.Position = 0x3c
        $offset = $reader.ReadUInt32()
        $reader.BaseStream.Position = $offset
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw "Expected Windows x86_64 engine: $Path"
        }
        $reader.BaseStream.Position = $offset + 22
        if (($reader.ReadUInt16() -band 0x2002) -ne 2 -or $reader.ReadUInt16() -ne 0x20b) {
            throw "Expected PE32+ executable: $Path"
        }
    } finally {
        $reader.Dispose()
    }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$binDir = Join-Path -Path $Src -ChildPath 'bin'
foreach ($Target in $targets) {
    $Log = Join-Path -Path $WorkDir -ChildPath ('build-' + $Target + '.log')
    $startStamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    Set-Content -LiteralPath $Log -Encoding ascii -Value @(
        "start $startStamp pin=$Pin target=$Target jobs=$Jobs",
        "patches: $appliedText",
        "options: $($options -join ' ')"
    )
    $relative = "godot/bin/godot.windows.$Target.x86_64.exe"
    $exe = Join-Path $WorkDir $relative
    if ($Pair -and (Test-Path -LiteralPath $exe)) { throw "Unexpected pre-existing output: $exe" }
    $sconsArgs = @('-m', 'SCons', "target=$Target") + $options + @('-j' + $Jobs)
    $status = Invoke-Native -Exe 'python' -Arguments $sconsArgs -Log $Log -Cwd $Src

    $endStamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    Add-Content -LiteralPath $Log -Encoding ascii -Value "exit=$status end $endStamp"
    if (Test-Path -LiteralPath $binDir) {
        Get-ChildItem -LiteralPath $binDir | Format-Table -Property Mode, LastWriteTime, Length, Name -AutoSize |
            Out-String | Add-Content -LiteralPath $Log -Encoding ascii
    }
    Write-Host "exit=$status log=$Log"
    if ($status -ne 0) { exit $status }
    if ($Target -eq 'editor' -and ($env:RT_REALISM -eq '1' -or
            ($options -contains 'vulkan=yes' -and $options -contains 'module_openrc_fireflies_enabled=no'))) {
        Add-Content -LiteralPath $Log -Encoding ascii -Value "editor_sha256=$(Get-EngineHash $exe)"
    }
    if ($Pair) {
        # --index includes the new files from the patches in the same source check.
        Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'diff', '--quiet', '--')
        if ((Get-GitText -Arguments @('rev-parse', 'HEAD')) -cne $Pin -or
            (Get-GitText -Arguments @('write-tree')) -cne $tree -or
            (Get-GitText -Arguments @('ls-files', '--others', '--exclude-standard'))) {
            throw "Source changed during $Target build."
        }
        $metadata[$Target] = [ordered]@{ path = $relative; sha256 = Get-EngineHash $exe }
    }
}

if ($Pair) {
    if ($metadata.editor.sha256 -ceq $metadata.template_release.sha256 -or
        (Get-EngineHash (Join-Path $WorkDir $metadata.editor.path)) -cne $metadata.editor.sha256) {
        throw 'The pair contains identical executables or the editor changed during the template build.'
    }
    [IO.File]::WriteAllText($Receipt, ($metadata | ConvertTo-Json -Depth 5), [Text.UTF8Encoding]::new($false))
    Write-Host "Engine pair: $Receipt"
}
exit 0
