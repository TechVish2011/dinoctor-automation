# Dinoctor PowerShell Control

PowerShell helpers for controlling the Windows Dinoctor video maker through
Windows UI Automation instead of mouse coordinates.

## Why this exists

The Dinoctor UI is a Chromium-based desktop window. Hard-coded screen coordinates
can break after resizing or moving the app, and they can collide with user input.
These helpers discover the Dinoctor window and named controls, wait for a stable
window, and invoke controls by name.

## Requirements

- Windows with Dinoctor installed
- Windows PowerShell 5.1 or PowerShell 7
- No other application process is actively editing Dinoctor during a run

## Quick start

From PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
Import-Module .\modules\Dinoctor.psm1

Get-DinoctorWindow
Get-DinoctorControls
Invoke-DinoctorControl -Name 'Shot 1 menu'
```

## Safety

By default, the module does not activate or close the Dinoctor window. It resolves
controls from the current UI Automation tree and refuses ambiguous matches.
Always call `Wait-DinoctorIdle` before invoking a control. The caller should stop
typing or clicking while a control operation is in progress.

## Included helpers

- `Get-DinoctorWindow` — locate the Dinoctor desktop window
- `Wait-DinoctorIdle` — wait for window and UI Automation readiness
- `Get-DinoctorControls` — list named controls from the Dinoctor window
- `Invoke-DinoctorControl` — invoke one control by exact or substring name
- `Get-DinoctorProjectInfo` — return window title and process information

## Known limitation

If Dinoctor is temporarily busy or if a modal dialog owns the UI, UI Automation
may not expose the requested control. Re-run `Get-DinoctorControls` after the
dialog closes. Do not bypass Dinoctor confirmation dialogs or authentication
prompts.

## Verified behavior

The module has been loaded against an installed Dinoctor window with title
`Untitled (edited)`. It successfully reported the Dinoctor process and exposed
named controls through Windows UI Automation.
