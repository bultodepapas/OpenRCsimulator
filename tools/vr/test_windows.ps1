# Read-only Windows x64 checks. No runtime, account changes or GUI required.
param($Launcher = (Join-Path $PSScriptRoot 'windows.ps1'))
$ErrorActionPreference = 'Stop'
. $Launcher

function Assert-Rejected([scriptblock]$Action, [string]$Message) {
    try { $null = & $Action } catch {
        if ($_.Exception.Message -like "*$Message*") { return }
        throw
    }
    throw "Expected rejection containing $Message"
}

$inherited = $env:XR_RUNTIME_JSON
$Exe = "$env:WINDIR\System32\cmd.exe"
$Scratch = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
$desktop = New-OpenRCStartInfo
if ($desktop.Arguments -or $desktop.EnvironmentVariables.ContainsKey('XR_RUNTIME_JSON') -or
    $desktop.EnvironmentVariables['OPENRC_TELEMETRY_DISABLE'] -ne '1' -or
    $desktop.EnvironmentVariables['APPDATA'] -ne $Scratch) { throw 'Unexpected desktop environment' }
Assert-Rejected { Resolve-X64Image "$env:WINDIR\SysWOW64\kernel32.dll" $true } 'Windows x64'
Assert-Rejected { $Scratch = $env:WINDIR; New-OpenRCStartInfo } 'Refusing existing'
Assert-Rejected { $Scratch = ''; $Launch = $true; New-OpenRCStartInfo } 'private -Scratch'
Assert-Rejected { $Manifest = 'unused'; New-OpenRCStartInfo } 'requires -Mode Simulator'
Assert-Rejected { $Project = $env:WINDIR; New-OpenRCStartInfo } 'Missing project.godot'

$Mode = 'Simulator'
function Test-OpenRCElevated { return $true }
Assert-Rejected { New-OpenRCStartInfo } 'non-elevated'
function Test-OpenRCElevated { return $false }
Assert-Rejected { $Manifest = 'relative.json'; New-OpenRCStartInfo } 'absolute local'
$Manifest = "$env:WINDIR\System32\meta_openxr_simulator.json"
$mockPath = $Manifest
$projectPath = "$env:WINDIR\Project With Spaces"
$sourceFiles = @("$projectPath\project.godot")
$editor = "$env:WINDIR\Godot & Test\Godot_console.exe"
$vrExe = "$env:WINDIR\VR & Test\OpenRC Simulator VR.exe"
function Test-Path([string]$LiteralPath, [string]$PathType) {
    if ($LiteralPath -in $sourceFiles) { return $true }
    Microsoft.PowerShell.Management\Test-Path -LiteralPath $LiteralPath
}
function Get-Item([string]$LiteralPath) {
    if ($LiteralPath -in $editor, $vrExe) {
        $file = [pscustomobject]@{FullName=$LiteralPath; Extension='.exe'}
        $file | Add-Member ScriptMethod OpenRead { [IO.File]::OpenRead("$env:WINDIR\System32\cmd.exe") }
        return $file
    }
    if ($LiteralPath -in $projectPath, "$projectPath\") { return [pscustomobject]@{FullName=$LiteralPath} }
    if ($LiteralPath -eq $mockPath) {
        return [pscustomobject]@{FullName=$mockPath; DirectoryName=(Split-Path $mockPath)}
    }
    Microsoft.PowerShell.Management\Get-Item -LiteralPath $LiteralPath
}
function Get-Content { return $mockJson }
$mockJson = '{"runtime":{"library_path":"kernel32.dll"}}'
Assert-Rejected { New-OpenRCStartInfo } 'Use OpenRC Simulator VR.exe'
$sim = & { $Exe = $vrExe; New-OpenRCStartInfo }
if ($sim.EnvironmentVariables['XR_RUNTIME_JSON'] -ne $Manifest -or $sim.Arguments) {
    throw 'The VR edition must start with its own XR settings'
}
$setup = & { $Exe = $vrExe; $Mode = 'Desktop'; $Manifest = ''; New-OpenRCStartInfo }
if ($setup.EnvironmentVariables.ContainsKey('XR_RUNTIME_JSON') -or
    $setup.Arguments -ne '--xr-mode off --rendering-method gl_compatibility --rendering-driver opengl3 -- --vr-setup') {
    throw 'Expected the separate VR setup menu'
}
$source = & { $Project = $projectPath; New-OpenRCStartInfo }
if ($source.Arguments -ne ('--path "' + $projectPath + '" --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot')) {
    throw 'Source path quoting'
}
Assert-Rejected { $mockJson = '{}'; New-OpenRCStartInfo } 'runtime object'
Assert-Rejected { $mockJson = '{"runtime":{}}'; New-OpenRCStartInfo } 'runtime.library_path'
Assert-Rejected { $mockJson = '{"runtime":{"library_path":"missing-openrc.dll"}}'; New-OpenRCStartInfo } 'missing-openrc.dll'
# Build the checked command in memory. Never start the executable used as a PE fixture.
Assert-Rejected { $Digest = 'a' * 64; New-OpenRCStartInfo } 'only for -Checked'
& {
    $Checked = $true
    $Python = $Exe
    $Digest = 'AC' * 32
    Assert-Rejected { New-OpenRCStartInfo } 'requires -Mode Simulator'
    $Project = $projectPath
    Assert-Rejected { $Mode = 'Active'; New-OpenRCStartInfo } 'requires -Mode Simulator'
    Assert-Rejected { $Digest = ''; New-OpenRCStartInfo } 'numeric_sha256'
    Assert-Rejected { $Digest = $Digest + '"'; New-OpenRCStartInfo } 'numeric_sha256'
    Assert-Rejected { New-OpenRCStartInfo } 'Set -Backend'
    Assert-Rejected { $Backend = 'unknown'; New-OpenRCStartInfo } 'Set -Backend'
    $Backend = 'gdscript_reference'
    Assert-Rejected { New-OpenRCStartInfo } 'console editor'
    $Exe = $editor
    $runner = "$env:WINDIR\tools\godot\run_checked.py"
    Assert-Rejected { New-OpenRCStartInfo } 'Missing source file'
    $sourceFiles = $sourceFiles + $runner, "$Project\tests\probe_vr_runtime.gd", "$Project\openxr_action_map.tres"
    Assert-Rejected { New-OpenRCStartInfo } 'Import the private project'
    $sourceFiles = $sourceFiles + "$Project\.godot\imported"
    $Scratch = $Scratch + ' VR & evidence'
    Assert-Rejected { $sourceFiles = $sourceFiles + $Scratch, "$Scratch\.openrc-vr"; New-OpenRCStartInfo } 'Refusing existing'
    $check = & { $Project = "$projectPath\"; New-OpenRCStartInfo }
    $envMap = $check.EnvironmentVariables
    if ($check.FileName -ne $Python -or $check.UseShellExecute -or $envMap['XR_RUNTIME_JSON'] -ne $Manifest -or
        $envMap['OPENRC_TELEMETRY_DISABLE'] -ne '1' -or $envMap['OPENRC_VR_CAPTURE_EYES'] -ne '1' -or
        $envMap['APPDATA'] -ne $Scratch -or $envMap['TEMP'] -ne $Scratch) { throw 'Checked environment' }
    $expected = @('-B', $runner, '--timeout', '300', '--label', 'vr', '--out-dir', "$Scratch\checks")
    foreach ($marker in 'VR_PILOT ready tick=0', 'VR_PILOT diagnostics ', 'VR_PROBE eye=0 size=',
        'VR_PROBE eye=1 size=', 'VR_PROBE crossing tick=', 'VR_PROBE flight ', $Digest.ToLowerInvariant(),
        'VR_PROBE log=', ' backend=gdscript_reference', 'VR_PROBE completed 1200 ticks, paused and restarted') {
        $expected += '--require-text', $marker
    }
    $expected += '--', $editor, '--path', $Project, '--audio-driver', 'Dummy', '--resolution', '1920x1080',
        '--xr-mode', 'on', '--rendering-method', 'mobile', '--rendering-driver', 'vulkan',
        '--script', 'res://tests/probe_vr_runtime.gd', '--', '--vr-pilot', '--quick-flight', '--start=runway'
    if ($check.Arguments -cne ('"' + ($expected -join '" "') + '"')) { throw 'Checked command or quoting' }

    $report = @{format='openrc-godot-check v1'; ok=$true; complete=$true}
    $line = 'VR_PROBE flight {"accepted_ticks":1200,"backend":"gdscript_reference","native_ticks":0,' +
        '"backend_ok":true,"numeric_sha256":"' + $Digest.ToLowerInvariant() + '"}'
    Confirm-OpenRCProbe $report @('other text', $line)
    $native = $line.Replace('gdscript_reference', 'native').Replace('"native_ticks":0', '"native_ticks":1200')
    Assert-Rejected { Confirm-OpenRCProbe $report @($native) } 'backend'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('gdscript_reference', 'native')) } 'backend'
    & {
        $Backend = 'native'
        Confirm-OpenRCProbe $report @($native)
        Assert-Rejected { Confirm-OpenRCProbe $report @($native.Replace('ticks":1200,"backend_ok', 'ticks":1199,"backend_ok')) } 'tick count'
        Assert-Rejected { Confirm-OpenRCProbe $report @($line) } 'backend'
    }
    foreach ($bad in '1', 'null', 'false', '0.0', '"0"', '[0]') {
        Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('"native_ticks":0','"native_ticks":' + $bad)) } 'tick count'
    }
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('"native_ticks":0,','')) } 'tick count'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('1200','"1200"')) } 'tick count'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('"backend":"gdscript_reference",','')) } 'backend'

    $request = 'VR_PILOT request_exit result=0'
    $stopped = 'VR_PILOT exit stopping_seen=true running=false'
    Confirm-OpenRCProbe $report @($line, 'VR_PILOT exit=engine_teardown reason=helper_unavailable')
    Confirm-OpenRCProbe $report @($line, $request, 'other text', $stopped)
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, 'OpenXR: Failed to end session') } 'runtime error'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $request) } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $stopped, $request) } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $request, $stopped.Replace('false','true')) } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $request, $stopped.Replace('true','false')) } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $request, 'VR_PILOT exit timeout') } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, 'VR_PILOT request_exit result=-1', $stopped) } 'exit request'
    Assert-Rejected { Confirm-OpenRCProbe @{ok=$false} @($line) } 'runner verdict'
    $invalid = @{format=$report.format; ok='false'; complete=$true}
    Assert-Rejected { Confirm-OpenRCProbe $invalid @($line) } 'runner verdict'
    Assert-Rejected { Confirm-OpenRCProbe $report @('VR_PROBE completed') } 'one rendered flight'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, $line) } 'one rendered flight'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line, 'XR_ERROR_SESSION_NOT_STOPPING') } 'runtime error'
    Assert-Rejected { $Digest = '0' * 64; Confirm-OpenRCProbe $report @($line, $Digest) } 'numeric digest'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('true','false')) } 'backend'
    Assert-Rejected { Confirm-OpenRCProbe $report @($line.Replace('1200','1199')) } 'tick count'
    if (Test-Path -LiteralPath $Scratch) { throw 'Checked preflight created scratch' }
}
$Mode = 'Active'
$Manifest = ''
function Get-OpenRCActiveRuntime { return $mockPath }
$active = & { $Exe = $vrExe; New-OpenRCStartInfo }
if ($active.EnvironmentVariables.ContainsKey('XR_RUNTIME_JSON') -or $active.Arguments -ne $sim.Arguments) {
    throw 'Unexpected active runtime command'
}
if ($env:XR_RUNTIME_JSON -ne $inherited -or (Test-Path -LiteralPath $Scratch)) { throw 'Preflight changed parent or disk' }
Write-Host 'Windows VR preflight checks passed'
