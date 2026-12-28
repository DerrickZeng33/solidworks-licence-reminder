[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path $env:LOCALAPPDATA 'SOLIDWORKS Licence Reminder\Build')
)

$ErrorActionPreference = 'Stop'
$install = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\SolidWorks\SOLIDWORKS 2025\Setup').'SolidWorks Folder'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$dependencies = 'SolidWorks.Interop.sldworks.dll', 'SolidWorks.Interop.swpublished.dll'
$options = @('/nologo', '/warnaserror+', '/platform:x64', '/optimize+', '/define:TRACE', '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll')
foreach ($dependency in $dependencies) {
    $options += '/r:' + (Join-Path $install $dependency)
}
$null = [IO.Directory]::CreateDirectory($OutputDirectory)
$dll = Join-Path $OutputDirectory 'LicenceReminder.dll'
& $compiler @options /target:library "/out:$dll" (Join-Path $PSScriptRoot 'Reminder.cs')
if ($LASTEXITCODE) { throw 'Add-in compilation failed.' }
