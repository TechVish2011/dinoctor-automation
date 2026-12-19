Add-Type -AssemblyName UIAutomationClient -ErrorAction Stop
Add-Type -AssemblyName UIAutomationTypes -ErrorAction Stop

function Get-DinoctorProcess {
    [CmdletBinding()]
    param()

    Get-CimInstance Win32_Process |
        Where-Object {
            $_.Name -match 'Dinoctor|VideoMaker' -or
            $_.ExecutablePath -match 'Dinoctor'
        } |
        ForEach-Object {
            [PSCustomObject]@{
                ProcessId = [int]$_.ProcessId
                Name = [string]$_.Name
                ExecutablePath = [string]$_.ExecutablePath
                CommandLine = [string]$_.CommandLine
            }
        }
}

function Get-DinoctorWindow {
    [CmdletBinding()]
    param()

    $processIds = @((Get-DinoctorProcess).ProcessId)
    if ($processIds.Count -eq 0) {
        throw 'Dinoctor is not currently running.'
    }

    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $windows = @(
        $root.FindAll(
            [System.Windows.Automation.TreeScope]::Children,
            [System.Windows.Automation.Condition]::TrueCondition
        ) |
            Where-Object { $processIds -contains [int]$_.Current.ProcessId }
    )

    if ($windows.Count -eq 1) {
        return $windows[0]
    }
    if ($windows.Count -gt 1) {
        $titles = @($windows | ForEach-Object { $_.Current.Name }) -join '; '
        throw "Multiple Dinoctor windows found: $titles. Use the app to close or choose a project window."
    }

    throw 'Dinoctor is running, but no top-level Dinoctor window was found.'
}

function Wait-DinoctorReady {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 30,
        [ValidateRange(0, 10000)]
        [int]$StableMilliseconds = 300
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $stableSince = [DateTime]::MinValue
    $lastWindow = $null

    while ([DateTime]::UtcNow -lt $deadline) {
        try {
            $window = Get-DinoctorWindow
            $name = [string]$window.Current.Name
            if ($null -eq $lastWindow -or $name -ne [string]$lastWindow.Current.Name) {
                $stableSince = [DateTime]::UtcNow
                $lastWindow = $window
            }
            elseif ([DateTime]::UtcNow.Subtract($stableSince).TotalMilliseconds -ge $StableMilliseconds) {
                return $window
            }
        }
        catch {
            if ($_.Exception.Message -notmatch 'Dinoctor is not currently running|no top-level Dinoctor window was found') {
                throw
            }
            $lastWindow = $null
            $stableSince = [DateTime]::MinValue
        }

        Start-Sleep -Milliseconds 100
    }

    throw "Timed out waiting $TimeoutSeconds seconds for a Dinoctor project window."
}

function Wait-DinoctorIdle {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 300)]
        [int]$TimeoutSeconds = 30,
        [ValidateRange(0, 10000)]
        [int]$StableMilliseconds = 300
    )

    Write-Warning 'UI Automation cannot determine whether a person is actively using Dinoctor. This waits for the window to be available, not for user input to stop.'
    Wait-DinoctorReady -TimeoutSeconds $TimeoutSeconds -StableMilliseconds $StableMilliseconds
}

function Get-DinoctorControlElement {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [switch]$Contains,
        [switch]$CaseSensitive
    )

    $window = Wait-DinoctorReady
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::IsControlElementProperty,
        $true
    )

    $matches = @(
        $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition) |
            Where-Object {
                $controlName = [string]$_.Current.Name
                if ($Contains) {
                    $comparison = if ($CaseSensitive) {
                        [StringComparison]::Ordinal
                    }
                    else {
                        [StringComparison]::OrdinalIgnoreCase
                    }
                    $controlName.IndexOf($Name, $comparison) -ge 0
                }
                elseif ($CaseSensitive) {
                    $controlName -ceq $Name
                }
                else {
                    $controlName -ieq $Name
                }
            }
    )

    if ($matches.Count -eq 0) {
        throw "No Dinoctor control matched '$Name'. Run Get-DinoctorControls to inspect available controls."
    }
    if ($matches.Count -gt 1) {
        $choices = @($matches | ForEach-Object {
            "'$($_.Current.Name)' (AutomationId='$($_.Current.AutomationId)')"
        }) -join ', '
        throw "Control name '$Name' is ambiguous: $choices. Use an exact name or a more specific query."
    }

    $matches[0]
}

function Get-DinoctorControls {
    [CmdletBinding()]
    param(
        [string]$Name,
        [switch]$Contains,
        [switch]$IncludeDisabled,
        [ValidateRange(1, 10000)]
        [int]$Limit = 1000
    )

    $window = Wait-DinoctorReady
    $elements = @(
        $window.FindAll(
            [System.Windows.Automation.TreeScope]::Descendants,
            [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::IsControlElementProperty,
                $true
            )
        )
    )

    $results = foreach ($element in $elements) {
        $current = $element.Current
        if ([string]::IsNullOrWhiteSpace($current.Name)) { continue }
        if (-not $IncludeDisabled -and -not $current.IsEnabled) { continue }
        if ($Name) {
            if ($Contains) {
                if ($current.Name.IndexOf($Name, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            }
            elseif ($current.Name -notlike $Name) {
                continue
            }
        }

        $patterns = @(
            $element.GetSupportedPatterns() |
                ForEach-Object { $_.ProgrammaticName -replace 'Identifiers\.Pattern$', '' } |
                Sort-Object -Unique
        )

        [PSCustomObject]@{
            Name = [string]$current.Name
            AutomationId = [string]$current.AutomationId
            ControlType = [string]$current.ControlType.ProgrammaticName
            IsEnabled = [bool]$current.IsEnabled
            IsOffscreen = [bool]$current.IsOffscreen
            Value = Get-DinoctorElementValue -Element $element
            Patterns = $patterns
            RuntimeId = (@($element.GetRuntimeId()) -join '.')
            BoundingRectangle = $current.BoundingRectangle
        }
    }

    $results | Select-Object -First $Limit
}

function Get-DinoctorElementValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Windows.Automation.AutomationElement]$Element
    )

    $pattern = $null
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) {
        return [string]$pattern.Current.Value
    }
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern, [ref]$pattern)) {
        return [double]$pattern.Current.Value
    }
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) {
        return [string]$pattern.Current.ToggleState
    }
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)) {
        return [string]$pattern.Current.ExpandCollapseState
    }
    if ($Element.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$pattern)) {
        return [bool]$pattern.Current.IsSelected
    }

    $null
}

function Invoke-DinoctorControl {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [switch]$Contains
    )

    $element = Get-DinoctorControlElement -Name $Name -Contains:$Contains
    $pattern = $null
    if (-not $element.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$pattern)) {
        throw "Control '$($element.Current.Name)' does not expose the Invoke pattern. Supported patterns: $(@($element.GetSupportedPatterns().ProgrammaticName) -join ', ')"
    }

    if ($PSCmdlet.ShouldProcess($element.Current.Name, 'Invoke control')) {
        $pattern.Invoke()
        [PSCustomObject]@{ Action = 'Invoke'; Name = $element.Current.Name; Succeeded = $true }
    }
}

function Set-DinoctorControlValue {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [string]$Value,
        [switch]$Contains
    )

    $element = Get-DinoctorControlElement -Name $Name -Contains:$Contains
    $pattern = $null
    if ($element.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) {
        if ($pattern.Current.IsReadOnly) { throw "Control '$($element.Current.Name)' is read-only." }
        if ($PSCmdlet.ShouldProcess($element.Current.Name, "Set value to '$Value'")) {
            $pattern.SetValue($Value)
            [PSCustomObject]@{ Action = 'SetValue'; Name = $element.Current.Name; Value = $Value; Succeeded = $true }
        }
        return
    }

    if ($element.TryGetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern, [ref]$pattern)) {
        if ($pattern.Current.IsReadOnly) { throw "Control '$($element.Current.Name)' is read-only." }
        $number = 0.0
        $style = [System.Globalization.NumberStyles]::Float
        $culture = [System.Globalization.CultureInfo]::InvariantCulture
        if (-not [double]::TryParse($Value, $style, $culture, [ref]$number)) {
            throw "Value '$Value' is not a valid number for range control '$($element.Current.Name)'."
        }
        if ($number -lt $pattern.Current.Minimum -or $number -gt $pattern.Current.Maximum) {
            throw "Value $number is outside the control range $($pattern.Current.Minimum) to $($pattern.Current.Maximum)."
        }
        if ($PSCmdlet.ShouldProcess($element.Current.Name, "Set numeric value to $number")) {
            $pattern.SetValue($number)
            [PSCustomObject]@{ Action = 'SetRangeValue'; Name = $element.Current.Name; Value = $number; Succeeded = $true }
        }
        return
    }

    throw "Control '$($element.Current.Name)' does not expose Value or RangeValue. Supported patterns: $(@($element.GetSupportedPatterns().ProgrammaticName) -join ', ')"
}

function Set-DinoctorControlToggle {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [ValidateSet('On', 'Off')]
        [string]$State,
        [switch]$Contains
    )

    $element = Get-DinoctorControlElement -Name $Name -Contains:$Contains
    $pattern = $null
    if (-not $element.TryGetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) {
        throw "Control '$($element.Current.Name)' does not expose the Toggle pattern."
    }

    $desired = if ($State -eq 'On') {
        [System.Windows.Automation.ToggleState]::On
    }
    else {
        [System.Windows.Automation.ToggleState]::Off
    }

    if ($pattern.Current.ToggleState -eq $desired) {
        return [PSCustomObject]@{ Action = 'Toggle'; Name = $element.Current.Name; State = $State; Succeeded = $true; Changed = $false }
    }

    if ($PSCmdlet.ShouldProcess($element.Current.Name, "Set toggle to $State")) {
        $pattern.Toggle()
        $actual = $pattern.Current.ToggleState
        if ($actual -ne $desired) {
            throw "Toggle '$($element.Current.Name)' is now '$actual', not the requested '$State'."
        }
        [PSCustomObject]@{ Action = 'Toggle'; Name = $element.Current.Name; State = $State; Succeeded = $true; Changed = $true }
    }
}

function Select-DinoctorControl {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [switch]$Contains
    )

    $element = Get-DinoctorControlElement -Name $Name -Contains:$Contains
    $pattern = $null
    if (-not $element.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$pattern)) {
        throw "Control '$($element.Current.Name)' does not expose the SelectionItem pattern."
    }

    if ($PSCmdlet.ShouldProcess($element.Current.Name, 'Select item')) {
        $pattern.Select()
        [PSCustomObject]@{ Action = 'Select'; Name = $element.Current.Name; Succeeded = $true }
    }
}

function Set-DinoctorControlExpansion {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [ValidateSet('Expand', 'Collapse')]
        [string]$State,
        [switch]$Contains
    )

    $element = Get-DinoctorControlElement -Name $Name -Contains:$Contains
    $pattern = $null
    if (-not $element.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)) {
        throw "Control '$($element.Current.Name)' does not expose the ExpandCollapse pattern."
    }

    $desired = if ($State -eq 'Expand') {
        [System.Windows.Automation.ExpandCollapseState]::Expanded
    }
    else {
        [System.Windows.Automation.ExpandCollapseState]::Collapsed
    }

    if ($pattern.Current.ExpandCollapseState -eq $desired) {
        return [PSCustomObject]@{ Action = $State; Name = $element.Current.Name; Succeeded = $true; Changed = $false }
    }

    if ($PSCmdlet.ShouldProcess($element.Current.Name, $State)) {
        if ($State -eq 'Expand') { $pattern.Expand() } else { $pattern.Collapse() }
        [PSCustomObject]@{ Action = $State; Name = $element.Current.Name; Succeeded = $true; Changed = $true }
    }
}

function Get-DinoctorProjectInfo {
    [CmdletBinding()]
    param()

    $window = Wait-DinoctorReady
    [PSCustomObject]@{
        WindowTitle = [string]$window.Current.Name
        ProcessId = [int]$window.Current.ProcessId
        ProcessCount = @(Get-DinoctorProcess).Count
        Ready = $true
        Note = 'Ready means the UI Automation window is available; it does not mean the user is inactive.'
    }
}

Export-ModuleMember -Function @(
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
