[CmdletBinding()]
param()

$modulePath = Join-Path $PSScriptRoot '..\modules\Dinoctor.psm1'
Import-Module $modulePath -Force

Get-DinoctorProjectInfo
''
'Matching controls:'
Get-DinoctorControls -All |
    Where-Object Name -Match 'shot|transition|music|sound|export|speed|length|color|world' |
    Format-Table -AutoSize
