# Dinoctor PowerShell Control

A Windows PowerShell UI Automation toolkit for discovering and operating Dinoctor
controls that expose standard Microsoft UI Automation patterns.

This is a community integration layer, not a Dinoctor API or a complete automation
of every feature. It works with controls exposed by the installed app and does
not use brittle screen coordinates or inspect Dinoctor's private application data.

## Requirements

- Windows with Dinoctor installed and open to a project
- Windows PowerShell 5.1 or PowerShell 7
- Permission to run PowerShell scripts under your local policy
- No one actively using the Dinoctor UI while you perform changes

## Start here

```powershell
Import-Module .\modules\Dinoctor.psm1 -Force

# Read-only: confirm the app window and discover available actions.
Get-DinoctorProjectInfo
Get-DinoctorControls -Name '*shot*'
Get-DinoctorControls -Contains 'transition' |
    Format-Table Name, ControlType, Patterns, Value -AutoSize
```

`Get-DinoctorControls` reports each exposed control's name, AutomationId,
control type, enabled/off-screen state, current value where available, supported
patterns and runtime ID. Use the exact name from that output for actions.

## Supported actions

Each action uses a UI Automation pattern only when the target advertises it:

```powershell
# Activate an Invoke-capable button or link.
Invoke-DinoctorControl -Name 'Export' -WhatIf

# Set an editable text/value or numeric range control.
Set-DinoctorControlValue -Name 'Project title' -Value 'Research explainer' -WhatIf

# Set a checkbox/toggle to a desired state (idempotent).
Set-DinoctorControlToggle -Name 'Sound on' -State On -WhatIf

# Select an item exposed as a SelectionItem.
Select-DinoctorControl -Name 'Documentary'

# Expand or collapse an exposed disclosure control.
Set-DinoctorControlExpansion -Name 'Shot 1 menu' -State Expand -WhatIf
```

`-WhatIf` previews the action without applying it. Remove `-WhatIf` only after
checking that the matched name and action are correct. Ambiguous names, missing
controls, unsupported patterns, read-only values and out-of-range numbers fail
with an error instead of silently choosing a fallback.

## Examples

Inspect Dinoctor and list likely editing controls:

```powershell
.\examples\Inspect-Dinoctor.ps1
```

Try a control by exact name after checking that it exposes the needed pattern:

```powershell
Import-Module .\modules\Dinoctor.psm1 -Force
Get-DinoctorControls -Name 'Sound on'
Set-DinoctorControlToggle -Name 'Sound on' -State Off -WhatIf
```

## Readiness and input safety

`Wait-DinoctorReady` waits for a stable, accessible project window. The legacy
`Wait-DinoctorIdle` name is retained for compatibility, but UI Automation cannot
reliably determine whether a person is actively using the application. Stop
interacting with Dinoctor yourself before running actions. The module does not
activate windows, send keystrokes, click coordinates, close dialogs, or bypass
confirmation prompts.

## Limitations

- Dinoctor's controls may expose no standard UI Automation action pattern; those
  controls can be inspected but not operated by this module.
- A value shown visually in Dinoctor may not be exposed as an editable UIA value.
- The module does not currently implement a dedicated timeline model, semantic
  editing workflows, media import, speed changes, transitions, audio mixing,
  video rendering, or export orchestration.
- A named action can only operate on the project/window surfaced by Windows UI
  Automation. Confirm the selected project before making edits.

Contributions that add and verify specific actions against controls that expose
the required patterns are welcome. Dinoctor's documented automation API, if
available, would be preferable to UI automation for broad, reliable coverage.
