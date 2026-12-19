[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$Name,

    [Parameter(Mandatory)]
    [ValidateSet('Invoke', 'Value', 'Toggle', 'Select', 'Expand', 'Collapse')]
    [string]$Action,

    [string]$Value,
    [ValidateSet('On', 'Off')]
    [string]$State
)

$modulePath = Join-Path $PSScriptRoot '..\modules\Dinoctor.psm1'
Import-Module $modulePath -Force

$control = Get-DinoctorControls -Name $Name
if (@($control).Count -ne 1 -or $control.Name -cne $Name) {
    throw "Expected one exact-name control '$Name'; found $(@($control).Count)."
}

$requiredPatterns = switch ($Action) {
    'Invoke' { @('InvokePattern') }
    'Value' { @('ValuePattern', 'RangeValuePattern') }
    'Toggle' { @('TogglePattern') }
    'Select' { @('SelectionItemPattern') }
    { $_ -in 'Expand', 'Collapse' } { @('ExpandCollapsePattern') }
}
if (-not @($control.Patterns | Where-Object { $_ -in $requiredPatterns })) {
    throw "Control '$Name' does not expose the pattern required by '$Action'. Available patterns: $($control.Patterns -join ', ')"
}

switch ($Action) {
    'Invoke' { Invoke-DinoctorControl -Name $Name -WhatIf:$WhatIfPreference }
    'Value' {
        if ($null -eq $Value) { throw 'Specify -Value when Action is Value.' }
        Set-DinoctorControlValue -Name $Name -Value $Value -WhatIf:$WhatIfPreference
    }
    'Toggle' {
        if (-not $State) { throw 'Specify -State On or Off when Action is Toggle.' }
        Set-DinoctorControlToggle -Name $Name -State $State -WhatIf:$WhatIfPreference
    }
    'Select' { Select-DinoctorControl -Name $Name -WhatIf:$WhatIfPreference }
    { $_ -in 'Expand', 'Collapse' } {
        Set-DinoctorControlExpansion -Name $Name -State $Action -WhatIf:$WhatIfPreference
    }
}
