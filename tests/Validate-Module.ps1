[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$modulePath = Join-Path $root 'modules\Dinoctor.psm1'
$tokens = $null
$parseErrors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile(
    $modulePath,
    [ref]$tokens,
    [ref]$parseErrors
)
if ($parseErrors.Count -gt 0) {
    $parseErrors | ForEach-Object { Write-Error $_.ToString() }
}

Import-Module $modulePath -Force
$expected = @(
    'Get-DinoctorProcess',
    'Get-DinoctorWindow',
    'Wait-DinoctorReady',
    'Wait-DinoctorIdle',
    'Get-DinoctorControls',
    'Invoke-DinoctorControl',
    'Set-DinoctorControlValue',
    'Set-DinoctorControlToggle',
    'Select-DinoctorControl',
    'Set-DinoctorControlExpansion',
    'Get-DinoctorProjectInfo'
)
$actual = @(Get-Command -Module Dinoctor | Select-Object -ExpandProperty Name)
$missing = @($expected | Where-Object { $_ -notin $actual })
if ($missing.Count -gt 0) {
    throw "Expected exported functions were not found: $($missing -join ', ')"
}

'Module syntax and exports are valid.'
