[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$modulePath = Join-Path $root 'modules\Dinoctor.psm1'
$scripts = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.Extension -in @('.ps1', '.psm1') }
$syntaxErrors = foreach ($file in $scripts) {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $file.FullName,
        [ref]$tokens,
        [ref]$parseErrors
    )
    foreach ($parseError in $parseErrors) {
        "$($file.FullName): $($parseError.ToString())"
    }
}
if ($syntaxErrors) { throw ($syntaxErrors -join [Environment]::NewLine) }

Import-Module $modulePath -Force
$expected = @(
    'Get-DinoctorProcess',
    'Get-DinoctorWindow',
    'Wait-DinoctorReady',
    'Wait-DinoctorIdle',
    'Get-DinoctorControls',
    'Test-DinoctorWorkflow',
    'Invoke-DinoctorWorkflow',
    'Get-DinoctorRecipes',
    'Invoke-DinoctorRecipe',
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

Get-ChildItem -LiteralPath (Join-Path $root 'examples') -Recurse -File -Filter '*.json' |
    ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json | Out-Null }

'Module syntax and exports are valid.'
