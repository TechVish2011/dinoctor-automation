[CmdletBinding()]
param(
    [string]$Filter = '*'
)

$modulePath = Join-Path $PSScriptRoot '..\modules\Dinoctor.psm1'
Import-Module $modulePath -Force

Get-DinoctorProjectInfo | Format-List
'Controls matching the filter:'
Get-DinoctorControls -Name $Filter |
    Format-Table Name, AutomationId, ControlType, Patterns, Value, IsEnabled -AutoSize
