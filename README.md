# SOLIDWORKS Licence Reminder

This Windows add-in asks whether you want to open the SOLIDWORKS Activation Wizard when you close the last SOLIDWORKS session. It uses the application shutdown event. It has no polling timer, background service or tray icon.

![SOLIDWORKS Licence Reminder with No selected by default](tests/Reminder.png)

## Requirements

- A standalone, machine-activated SOLIDWORKS 2025 installation on 64-bit Windows.
- The SOLIDWORKS interop libraries and Activation Wizard installed with SOLIDWORKS.
- Windows PowerShell 5.1, the 64-bit .NET Framework C# compiler and permission to run local scripts.
- Administrator approval for registration in the SOLIDWORKS add-in catalogue.

## Install

1. Download and extract the repository, or clone it with Git.
2. Save your work and close all SOLIDWORKS sessions.
3. Run `Install.cmd` under the Windows account you use for SOLIDWORKS. Approve the Windows administrator prompt for setup.
4. Check the installation result before pressing a key to close the window.
5. Open SOLIDWORKS and check **Tools > Add-Ins**. Find **SOLIDWORKS Licence Reminder** under **Active Add-ins** and **Start Up**.

Run setup separately on each PC. It compiles the add-in against the libraries installed on that PC and places it in the current user's local application data folder. To update, close SOLIDWORKS and run the new installer.

## When you exit

- **Yes** opens the official Activation Wizard. You choose whether to complete the transfer.
- **No** is the default. Pressing **Escape**, closing the reminder, or pressing **Enter** with the default selection leaves the licence unchanged.
- Closing a document leaves the reminder inactive. If another SOLIDWORKS process or the wizard is open, the prompt is suppressed.

The add-in cannot guarantee a reminder after a crash, a forced exit or simultaneous shutdown of multiple sessions. It does not store serial numbers, credentials or licence records.

## Uninstall

Close SOLIDWORKS and run `Uninstall.cmd` under the same Windows account. This removes the installed DLL and registration, including the machine-wide catalogue entry.

## Test

Close SOLIDWORKS and the Activation Wizard. In Windows PowerShell, run the following command from the repository root.

```powershell
powershell.exe -NoProfile -File .\Build.ps1 -Test
```

The tests use a simulated SOLIDWORKS session, temporary registry entries and the reminder dialog. They exercise installation scripts with a test substitute and leave the real licence untouched. Confirm the shutdown event separately in an activated SOLIDWORKS session.

This is an independent add-in. SOLIDWORKS software and libraries are not included.

## Licence

The add-in is available under the [MIT License](LICENSE).
