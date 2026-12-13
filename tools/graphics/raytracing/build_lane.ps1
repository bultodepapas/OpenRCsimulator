<#
.SYNOPSIS
VQ-RT-E1: build the pinned Godot source plus the ordered ray-tracing lane patches on the Windows workstation.

.DESCRIPTION
Windows counterpart of build_lane.sh. <WorkDir>\godot is created on first use as a shallow checkout of the
pinned commit. Every patches\*.patch is applied in name order to a clean tree before each build, so an empty
patch directory reproduces the official engine. SCons finds Visual Studio itself (as
tools\graphics\native\build.py does); run from any PowerShell, no Developer prompt needed.

Prerequisites: Git, Python 3.11+, Visual Studio 2026 with C++ tools and the Windows SDK, and
python -m pip install scons==4.10.1

Set RT_REALISM=1 to append the research series to the standard lane.

Owner rule: C: stays free. WorkDir defaults to F:, then U:, then D:, and C: is refused.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tools\graphics\raytracing\build_lane.ps1 -Target editor -Jobs 8
#>
[CmdletBinding()]
param(
    [string]$WorkDir = '',
    [ValidateSet('editor', 'template_release')]
    [string]$Target = 'editor',
    [int]$Jobs = 8,
    [string]$Extra = ''
)

$ErrorActionPreference = 'Stop'

$Pin = 'cafc17a192acf67903910a68aeb3c076c0907a4b'
$PatchDir = Join-Path -Path $PSScriptRoot -ChildPath 'patches'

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

New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$Src = Join-Path -Path $WorkDir -ChildPath 'godot'
$Log = Join-Path -Path $WorkDir -ChildPath ('build-' + $Target + '.log')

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

# Start from the pinned tree every time, then apply the lane in order.
Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'checkout', '-q', '--', '.')
Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'clean', '-qfd', '-e', 'bin', '-e', '*.obj', '-e', '*.o',
    '-e', '*.lib', '-e', '*.pdb', '-e', '*.exp', '-e', '.scons*', '-e', '*.gen.*')

$applied = New-Object -TypeName 'System.Collections.Generic.List[string]'
$patches = Get-ChildItem -LiteralPath $PatchDir -Filter '*.patch' -File | Sort-Object -Property Name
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
    Invoke-Checked -Exe 'git' -Arguments @('-C', $Src, 'apply', $patch.FullName)
    $hash = (Get-FileHash -LiteralPath $patch.FullName -Algorithm SHA256).Hash.ToLowerInvariant().Substring(0, 16)
    $applied.Add($patch.Name + ':' + $hash)
}
$appliedText = 'none'
if ($applied.Count -gt 0) { $appliedText = $applied -join ' ' }

$startStamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
Set-Content -LiteralPath $Log -Encoding ascii -Value @(
    "start $startStamp pin=$Pin target=$Target jobs=$Jobs",
    "patches: $appliedText"
)

# AccessKit needs a separately downloaded SDK; d3d12, angle and winrt are disabled as in
# tools\graphics\native\build.py so no extra SDK is fetched. None of them affect Vulkan rendering.
$sconsArgs = @('-m', 'SCons', 'platform=windows', "target=$Target", 'arch=x86_64',
    'd3d12=no', 'angle=no', 'accesskit=no', 'winrt=no', 'debug_symbols=no')
if (-not [string]::IsNullOrWhiteSpace($Extra)) {
    $sconsArgs += @($Extra.Split(' ', [System.StringSplitOptions]::RemoveEmptyEntries))
}
$sconsArgs += ('-j' + $Jobs)

$status = Invoke-Native -Exe 'python' -Arguments $sconsArgs -Log $Log -Cwd $Src

$endStamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
Add-Content -LiteralPath $Log -Encoding ascii -Value "exit=$status end $endStamp"
$binDir = Join-Path -Path $Src -ChildPath 'bin'
if (Test-Path -LiteralPath $binDir) {
    Get-ChildItem -LiteralPath $binDir | Format-Table -Property Mode, LastWriteTime, Length, Name -AutoSize |
        Out-String | Add-Content -LiteralPath $Log -Encoding ascii
}
Write-Host "exit=$status log=$Log"
exit $status
