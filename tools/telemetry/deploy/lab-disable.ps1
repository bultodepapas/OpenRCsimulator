#Requires -RunAsAdministrator
# Use on Windows game machines only. New logins inherit the machine flag.
$ErrorActionPreference = 'Stop'
$flag = 'OPENRC_TELEMETRY_DISABLE'
$marker = 'D:\OpenRC\openrc-telemetry.disabled'
New-Item -Path $marker -ItemType Directory -Force | Out-Null
[Environment]::SetEnvironmentVariable('OPENRC_LAB_POLICY', $marker, 'Machine')
[Environment]::SetEnvironmentVariable($flag, '1', 'Machine')
[Environment]::SetEnvironmentVariable($flag, '1', 'User')
$env:OPENRC_LAB_POLICY = $marker
$env:OPENRC_TELEMETRY_DISABLE = '1'
if (-not (Test-Path -LiteralPath $marker -PathType Container) -or
    [Environment]::GetEnvironmentVariable('OPENRC_LAB_POLICY', 'Machine') -ne $marker -or
    [Environment]::GetEnvironmentVariable($flag, 'Machine') -ne '1' -or
    [Environment]::GetEnvironmentVariable($flag, 'User') -ne '1') {
    throw 'OpenRC telemetry policy installation failed'
}
Write-Output 'Policy installed. Verify new desktop and worker processes separately.'
