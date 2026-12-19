Add-Type -AssemblyName UIAutomationClient -ErrorAction Stop
Add-Type -AssemblyName UIAutomationTypes -ErrorAction Stop

$script:DinoctorCondition = [System.Windows.Automation.PropertyCondition]::new(
    [System.Windows.Automation.AutomationElement]::NameProperty,
    'Dinoctor'
)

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
                ProcessId = $_.ProcessId
                Name = $_.Name
                ExecutablePath = $_.ExecutablePath
                CommandLine = $_.CommandLine
            }
        }
}

function Get-DinoctorWindow {
    [CmdletBinding()]
    param()

    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $condition = [System.Windows.Automation.OrCondition]::new(
        [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            'Untitled'
        ),
        [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            'Untitled (edited)'
        )
    )

    $windows = @(
        $root.FindAll(
            [System.Windows.Automation.TreeScope]::Children,
            $condition
        )
    )

    if ($windows.Count -eq 1) {
        return $windows[0]
    }

    if ($windows.Count -gt 1) {
        throw "Multiple candidate Dinoctor windows found. Close duplicate project windows first."
    }

    $processes = @(Get-DinoctorProcess)
    if ($processes.Count -eq 0) {
        throw "Dinoctor is not currently running."
    }

    throw "Dinoctor is running, but a project window named Untitled or Untitled (edited) was not found."
}

function Wait-DinoctorIdle {
    [CmdletBinding()]
    param(
        [int]$TimeoutSeconds = 30,
        [int]$StableMilliseconds = 500
    )

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $stableSince = [DateTime]::MinValue
    $previousText = ''

    while ([DateTime]::UtcNow -lt $deadline) {
        try {
            $window = Get-DinoctorWindow
            $name = [string]$window.Current.Name
            if ($name -ne $previousText) {
                $previousText = $name
                $stableSince = [DateTime]::UtcNow
            }
            elseif ([DateTime]::UtcNow.Subtract($stableSince).TotalMilliseconds -ge $StableMilliseconds) {
                return $window
            }
        }
        catch {
            $stableSince = [DateTime]::MinValue
        }

        Start-Sleep -Milliseconds 100
    }

    throw "Timed out waiting $TimeoutSeconds seconds for Dinoctor to become idle."
}

function Get-DinoctorControls {
    [CmdletBinding()]
    param(
        [switch]$All,
        [ValidateRange(1, 100)]
        [int]$Limit = 100
    )

    $window = Wait-DinoctorIdle
    $condition = [System.Windows.Automation.AndCondition]::new(
        [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::IsEnabledProperty,
            $true
        ),
        [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::IsControlElementProperty,
            $true
        )
    )

    $elements = @($window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition))
    $controls = foreach ($element in $elements) {
        $name = [string]$element.Current.Name
        if (-not [string]::IsNullOrWhiteSpace($name)) {
            [PSCustomObject]@{
                Name = $name
                ControlType = $element.Current.ControlType.ProgrammaticName
                HasInvoke = $element.TryGetCurrentPattern(
                    [System.Windows.Automation.InvokePattern]::Pattern,
                    [ref]$null
                )
            }
        }
    }

    if ($All) {
        return $controls
    }
    return @($controls | Select-Object -First $Limit)
}

function Invoke-DinoctorControl {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [switch]$Exact
    )

    $window = Wait-DinoctorIdle
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::IsControlElementProperty,
        $true
    )
    $elements = @(
        $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition) |
            Where-Object {
                $controlName = [string]$_.Current.Name
                if ($Exact) {
                    $controlName -ceq $Name
                }
                else {
                    $controlName -like "*$Name*"
                }
            }
    )

    if ($elements.Count -eq 0) {
        throw "No Dinoctor control matched '$Name'. Run Get-DinoctorControls to inspect names."
    }
    if ($elements.Count -gt 1) {
        $names = $elements.Current.Name -join '; '
        throw "Control name '$Name' is ambiguous: $names"
    }

    $element = $elements[0]
    $invokePattern = $null
    if (-not $element.TryGetCurrentPattern(
        [System.Windows.Automation.InvokePattern]::Pattern,
        [ref]$invokePattern
    )) {
        throw "Control '$($element.Current.Name)' does not support Invoke."
    }

    if ($PSCmdlet.ShouldProcess($element.Current.Name, 'Invoke Dinoctor control')) {
        $invokePattern.Invoke()
        return [PSCustomObject]@{
            Invoked = $element.Current.Name
            InvokedAt = [DateTime]::UtcNow
        }
    }
}

function Get-DinoctorProjectInfo {
    [CmdletBinding()]
    param()

    $window = Wait-DinoctorIdle
    $processes = @(Get-DinoctorProcess)
    [PSCustomObject]@{
        WindowTitle = [string]$window.Current.Name
        ProcessCount = $processes.Count
        Processes = $processes
        IsIdle = $true
    }
}

Export-ModuleMember -Function @(
    'Get-DinoctorProcess',
    'Get-DinoctorWindow',
    'Wait-DinoctorIdle',
    'Get-DinoctorControls',
    'Invoke-DinoctorControl',
    'Get-DinoctorProjectInfo'
)
