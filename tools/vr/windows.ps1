# Highly experimental. Preflight is read-only. Use -Launch on a private desktop.
[CmdletBinding()]
param(
    [ValidateSet('Desktop', 'Simulator', 'Active')]
    [string]$Mode = 'Desktop',
    [string]$Manifest,
    [string]$Exe,
    [string]$Project,
    [string]$Scratch,
    [switch]$Checked,
    [string]$Digest,
    [string]$Backend,
    [string]$Python,
    [switch]$Launch
)

function Resolve-X64Image([string]$Path, [bool]$Dll) {
    $file = Get-Item -LiteralPath $Path -ErrorAction Stop
    $extension = if ($Dll) { '.dll' } else { '.exe' }
    if ($file.Extension -ne $extension) { throw "Expected $extension file at $Path" }
    $reader = [IO.BinaryReader]::new($file.OpenRead())
    try {
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw "Missing Windows image header at $Path" }
        # DOS header points to the PE signature, machine and 20-byte COFF header.
        $reader.BaseStream.Position = 60
        $reader.BaseStream.Position = $reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw "Expected a Windows x64 image at $Path"
        }
        $reader.BaseStream.Position += 16
        $flags = $reader.ReadUInt16()
        if (-not ($flags -band 2) -or [bool]($flags -band 0x2000) -ne $Dll -or $reader.ReadUInt16() -ne 0x20b) {
            throw "Invalid Windows x64 $extension image at $Path"
        }
    } finally { $reader.Dispose() }
    return $file.FullName
}

function Get-OpenRCActiveRuntime {
    try {
        Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Khronos\OpenXR\1' -Name ActiveRuntime -ErrorAction Stop
    } catch { throw 'Cannot read the active 64-bit OpenXR runtime. Check the runtime installation or use Desktop.' }
}

function Test-OpenRCElevated {
    $user = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# The regular launcher also supports exports. Only a source checkout can
# run this test script, with a fresh keyboard profile for each attempt.
function Set-OpenRCProbe($Info, [string]$Folder, [string]$Root) {
    if ($Info.FileName -notlike '*_console.exe') { throw 'Use the pinned Godot console editor for -Checked.' }
    $repo = Split-Path -Parent $Folder
    $runner = Join-Path $repo 'tools\godot\run_checked.py'
    foreach ($file in $runner, "$Folder\tests\probe_vr_runtime.gd", "$Folder\openxr_action_map.tres") {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing source file $file" }
    }
    if (-not (Test-Path -LiteralPath "$Folder\.godot\imported" -PathType Container)) {
        throw 'Import the private project with the pinned Windows editor first.'
    }
    $interpreter = $Python
    if (-not $interpreter) {
        $interpreter = (Get-Command python.exe -CommandType Application -ErrorAction SilentlyContinue).Source
        if (-not $interpreter -or $interpreter -like '*\Microsoft\WindowsApps\python.exe') {
            throw 'Supply -Python with a working x64 Python 3 executable.'
        }
    }
    $editor = $Info.FileName
    $Info.FileName = Resolve-X64Image $interpreter $false
    $Info.WorkingDirectory = $repo
    $required = @(
        'VR_PILOT ready tick=0', 'VR_PILOT diagnostics ', 'VR_PROBE eye=0 size=', 'VR_PROBE eye=1 size=',
        'VR_PROBE crossing tick=', 'VR_PROBE flight ', $Digest.ToLowerInvariant(), 'VR_PROBE log=', " backend=$Backend",
        'VR_PROBE completed 1200 ticks, paused and restarted'
    )
    # ProcessStartInfo on PowerShell 5.1 takes a single Windows argument string.
    # Quote each path and marker directly. There is no shell or forwarded command.
    $arguments = @('-B', $runner, '--timeout', '300', '--label', 'vr', '--out-dir', "$Root\checks")
    foreach ($marker in $required) { $arguments += '--require-text', $marker }
    $arguments += @('--', $editor, '--path', $Folder, '--audio-driver', 'Dummy', '--resolution', '1920x1080',
        '--xr-mode', 'on', '--rendering-method', 'mobile', '--rendering-driver', 'vulkan',
        '--script', 'res://tests/probe_vr_runtime.gd', '--', '--vr-pilot', '--quick-flight', '--start=runway')
    $Info.Arguments = '"' + ($arguments -join '" "') + '"'
    $settings = @{
        OPENRC_VR_CAPTURE_EYES = '1'; OPENRC_SCENE_DETAIL = 'low'; OPENRC_NATURAL_LIGHT = 'off'
        OPENRC_SCENERY = 'off'; OPENRC_RUNWAY_MEADOW = 'off'; OPENRC_LAKE_LIFE = '0'
        OPENRC_SCENERY_BIRDS = 'off'; OPENRC_SCENERY_AUDIO = 'off'
    }
    foreach ($key in $settings.Keys) { $Info.EnvironmentVariables[$key] = $settings[$key] }
}

function Confirm-OpenRCProbe($Report, [string[]]$Lines) {
    if ($Report.format -ne 'openrc-godot-check v1' -or $Report.ok -isnot [bool] -or -not $Report.ok -or
        $Report.complete -isnot [bool] -or -not $Report.complete) {
        throw 'Missing or failed checked runner verdict.'
    }
    if ($Lines -match '\bXR_ERROR_|OpenXR: Failed to end session') {
        throw 'OpenXR reported a runtime error. Inspect engine.log including shutdown.'
    }
    # Without the optional helper the engine owns teardown. A request, however,
    # must succeed and be followed by STOPPING with the session no longer running.
    $events = @($Lines -match 'VR_PILOT (request_exit|exit\b|timeout)')
    $fallback = $events.Count -eq 1 -and $events[0] -ceq 'VR_PILOT exit=engine_teardown reason=helper_unavailable'
    if ($events.Count -and -not $fallback -and ($events.Count -ne 2 -or
        $events[0] -cne 'VR_PILOT request_exit result=0' -or
        $events[1] -cne 'VR_PILOT exit stopping_seen=true running=false')) {
        throw 'OpenXR exit request failed or the session did not stop. Inspect engine.log.'
    }
    $prefix = 'VR_PROBE flight '
    $summary = @($Lines -like "$prefix*")
    if ($summary.Count -ne 1) { throw 'Expected one rendered flight summary.' }
    $json = $summary[0].Substring($prefix.Length)
    if (-not $json.StartsWith('{')) { throw 'Expected a flight summary object.' }
    $flight = $json | ConvertFrom-Json
    $expectedNative = if ($Backend -ceq 'native') { 1200 } else { 0 }
    if ($flight.backend -isnot [string] -or $flight.backend -cne $Backend -or
        $flight.backend_ok -isnot [bool] -or -not $flight.backend_ok -or
        ($flight.accepted_ticks -isnot [int] -and $flight.accepted_ticks -isnot [long]) -or
        ($flight.native_ticks -isnot [int] -and $flight.native_ticks -isnot [long]) -or
        $flight.accepted_ticks -ne 1200 -or $flight.native_ticks -ne $expectedNative -or
        $flight.numeric_sha256 -isnot [string] -or $flight.numeric_sha256 -cne $Digest.ToLowerInvariant()) {
        throw 'Rendered flight backend, tick count or numeric digest failed. Check against the paired headless run.'
    }
}

function New-OpenRCStartInfo {
    if ($Checked) {
        if ($Mode -ne 'Simulator' -or -not $Project -or -not $Exe -or -not $Scratch) {
            throw '-Checked requires -Mode Simulator, -Exe, -Project and a new -Scratch directory.'
        }
        if ($Digest -notmatch '\A[0-9a-fA-F]{64}\z') {
            throw 'Set -Digest to the matching VR_FLIGHT numeric_sha256 from both paired headless flights.'
        }
        if ($Backend -cnotin 'gdscript_reference', 'native') {
            throw 'Set -Backend to the matching gdscript_reference or native value from both paired headless flights.'
        }
    } elseif ($Digest -or $Backend -or $Python) { throw '-Digest, -Backend and -Python are only for -Checked.' }

    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.UseShellExecute = $false
    $envMap = $info.EnvironmentVariables
    $envMap.Remove('XR_RUNTIME_JSON')
    $envMap['OPENRC_TELEMETRY_DISABLE'] = '1'
    if ($Mode -ne 'Simulator' -and $Manifest) { throw '-Manifest requires -Mode Simulator.' }

    if ($Mode -ne 'Desktop') {
        if ($Mode -eq 'Simulator') {
            if (Test-OpenRCElevated) { throw 'Run Simulator in a non-elevated shell. OpenXR can ignore elevated overrides.' }
            $json = $Manifest
        } else { $json = Get-OpenRCActiveRuntime }
        if ($json -isnot [string] -or $json -notmatch '^[A-Za-z]:[\\/].+\.json$') {
            throw 'Expected an absolute local OpenXR runtime JSON path.'
        }
        $runtime = Get-Item -LiteralPath $json -ErrorAction Stop
        $config = Get-Content -LiteralPath $runtime.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($config -isnot [pscustomobject] -or $config.runtime -isnot [pscustomobject]) {
            throw "Missing runtime object in $json"
        }
        $library = $config.runtime.library_path
        if ($library -isnot [string] -or [string]::IsNullOrWhiteSpace($library)) {
            throw "Missing runtime.library_path in $json"
        }
        if (-not [IO.Path]::IsPathRooted($library)) { $library = Join-Path $runtime.DirectoryName $library }
        if ($library -notmatch '^[A-Za-z]:[\\/]') { throw "Invalid runtime DLL path in $json" }
        $dll = Resolve-X64Image $library $true
        Write-Host "OpenXR $Mode manifest $json, DLL $dll"
        if ($Mode -eq 'Simulator') { $envMap['XR_RUNTIME_JSON'] = $runtime.FullName }
        $info.Arguments = '--xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot'
    }

    if ($Exe) {
        $info.FileName = Resolve-X64Image $Exe $false
        $info.WorkingDirectory = Split-Path -Parent $info.FileName
        if ($Project) {
            # A trailing backslash would escape the closing Windows argument quote.
            $folder = (Get-Item -LiteralPath $Project -ErrorAction Stop).FullName.TrimEnd('\')
            if ($folder.EndsWith(':')) { throw 'Choose a private project folder below the drive root.' }
            if (-not (Test-Path -LiteralPath (Join-Path $folder 'project.godot') -PathType Leaf)) {
                throw "Missing project.godot in $folder"
            }
            $info.Arguments = ('--path "' + $folder + '" ' + $info.Arguments).TrimEnd()
        } elseif ([IO.Path]::GetFileName($info.FileName) -eq 'OpenRC Simulator VR.exe') {
            # The separate export owns its XR settings. Only the setup route overrides them.
            $info.Arguments = if ($Mode -eq 'Desktop') {
                '--xr-mode off --rendering-method gl_compatibility --rendering-driver opengl3 -- --vr-setup'
            } else { '' }
        } elseif ($Mode -ne 'Desktop') {
            throw 'Use OpenRC Simulator VR.exe for headset and simulator trials, or specify a source -Project.'
        }
    } elseif ($Launch -or $Project -or $Mode -eq 'Desktop') { throw 'Specify -Exe for the Windows export or Godot editor.' }

    if ($Scratch) {
        $root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Scratch)
        if (Test-Path -LiteralPath $root) {
            if ($Checked -or -not (Test-Path -LiteralPath (Join-Path $root '.openrc-vr') -PathType Leaf)) {
                throw "Use a new scratch directory. Refusing existing folder $root"
            }
        }
        foreach ($key in 'APPDATA','LOCALAPPDATA','TEMP','TMP') { $envMap[$key] = $root }
    } elseif ($Launch) { throw 'Specify a private -Scratch folder for launch.' }
    if ($Checked) { Set-OpenRCProbe $info $folder $root }
    return $info
}

if ($MyInvocation.InvocationName -eq '.') { return } # Allow read-only tests to load the helpers.
$ErrorActionPreference = 'Stop'
if (-not [Environment]::Is64BitProcess -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw 'Run in Windows x64 PowerShell.'
}
$start = New-OpenRCStartInfo
Write-Host "Highly experimental, headset behavior unverified. $Mode $($start.FileName) $($start.Arguments)"
if (-not $Launch) { return }
$root = $start.EnvironmentVariables['APPDATA']
if ($Checked -or -not (Test-Path -LiteralPath $root)) {
    $null = New-Item -ItemType Directory -Path $root
    $null = New-Item -ItemType File -Path (Join-Path $root '.openrc-vr')
}
$child = [Diagnostics.Process]::Start($start)
$child.WaitForExit()
if ($Checked) {
    if ($child.ExitCode) { throw "VR check exited with $($child.ExitCode). Inspect runner output and $root\checks." }
    $runs = @(Get-ChildItem -LiteralPath "$root\checks" -Directory -Filter 'vr-*')
    if ($runs.Count -ne 1) { throw "Expected one checked run in $root\checks." }
    $run = $runs[0].FullName
    $report = Get-Content -LiteralPath "$run\report.json" -Encoding UTF8 -Raw | ConvertFrom-Json
    Confirm-OpenRCProbe $report (Get-Content -LiteralPath "$run\engine.log" -Encoding UTF8)
    Write-Host "VR flight, backend and digest checks passed. Inspect both eyes and replay the recording listed in $run\engine.log."
} elseif ($child.ExitCode) { throw "OpenRC exited with $($child.ExitCode). Relaunch with -Mode Desktop and no -Manifest." }
