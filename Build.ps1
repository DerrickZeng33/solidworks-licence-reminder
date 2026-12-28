[CmdletBinding()]
param(
    [switch]$Test,
    [switch]$Capture,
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
if ($Test) {
    & (Join-Path $PSScriptRoot 'tests\Launchers.ps1')
    $out = Join-Path $env:TEMP ('SW-Reminder-Test-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $out
    try {
        foreach ($dependency in $dependencies) {
            Copy-Item -LiteralPath (Join-Path $install $dependency) -Destination $out
        }
        Copy-Item -LiteralPath $dll -Destination $out
        $tests = Join-Path $out 'ReminderTests.exe'
        & $compiler @options "/r:$dll" "/out:$tests" (Join-Path $PSScriptRoot 'tests\ReminderTests.cs')
        if ($LASTEXITCODE) { throw 'Test compilation failed.' }
        $testArgs = @()
        if ($Capture) { $testArgs += Join-Path $PSScriptRoot 'tests\Reminder.png' }
        & $tests @testArgs
        if ($LASTEXITCODE) { throw 'Tests failed.' }
        & (Join-Path $PSScriptRoot 'tests\Registration.ps1') -BuildFile $dll
    } finally {
        if ((Split-Path -LiteralPath $out) -eq $env:TEMP -and (Split-Path -Path $out -Leaf) -match '^SW-Reminder-Test-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $out -Recurse -Force
        }
    }
}
