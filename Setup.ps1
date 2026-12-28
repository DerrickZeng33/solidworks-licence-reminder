[CmdletBinding()]
param(
    [ValidateSet('Install','Uninstall')][string]$Action,
    [switch]$MachineOnly
)

$ErrorActionPreference = 'Stop'
$addinId = '{4F3F460E-8CCB-4A1F-8E8D-74CF2CC07A0E}'
$addinTitle = 'SOLIDWORKS Licence Reminder'
$localFolder = Join-Path $env:LOCALAPPDATA $addinTitle
$addinFile = Join-Path $localFolder 'LicenceReminder.dll'
$setupKey = 'HKLM:\SOFTWARE\SolidWorks\SOLIDWORKS 2025\Setup'

function Assert-ReminderCompatibility($File, $Install) {
    # Load the bytes so the staged file can be moved after validation.
    $assembly = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($File))
    $references = $assembly.GetReferencedAssemblies().FullName
    foreach ($name in 'SolidWorks.Interop.sldworks.dll', 'SolidWorks.Interop.swpublished.dll') {
        $path = Join-Path $Install $name
        $identity = [Reflection.AssemblyName]::GetAssemblyName($path)
        if ($identity.FullName -notin $references) {
            throw "Incompatible add-in. Expected $name version $($identity.Version) on this PC."
        }
        $null = [Reflection.Assembly]::LoadFrom($path)
    }
    $type = $assembly.GetType('LicenceReminder.ReminderAddin', $true)
    if ($type.GUID -ne [guid]$addinId -or [Activator]::CreateInstance($type) -isnot [SolidWorks.Interop.swpublished.ISwAddin]) {
        throw 'Incompatible SOLIDWORKS add-in class.'
    }
}

function Set-ReminderKeys([Microsoft.Win32.RegistryKey]$Root, $Scope, $Operation) {
    $catalog = "Software\SolidWorks\Addins\$addinId"
    $startup = "Software\SolidWorks\AddInsStartup\$addinId"
    $clsid = "Software\Classes\CLSID\$addinId"
    if ($Operation -eq 'Uninstall') {
        $paths = if ($Scope -eq 'Machine') { $catalog } else { $startup, $clsid }
        foreach ($path in $paths) { $Root.DeleteSubKeyTree($path, $false) }
        return
    }

    if ($Scope -eq 'Machine') {
        $key = $Root.CreateSubKey($catalog)
        try {
            $key.SetValue('', 0)
            $key.SetValue('Title', $addinTitle)
            $key.SetValue('Description', 'Licence transfer on exit')
        } finally { $key.Close() }
        return
    }

    # Register the COM class for the user who ran setup.
    $assembly = [Reflection.AssemblyName]::GetAssemblyName($addinFile)
    $class = 'LicenceReminder.ReminderAddin'
    $key = $Root.CreateSubKey($clsid)
    try { $key.SetValue('', $class) } finally { $key.Close() }
    foreach ($subkey in 'InprocServer32', "InprocServer32\$($assembly.Version)") {
        $key = $Root.CreateSubKey("$clsid\$subkey")
        try {
            if ($subkey -eq 'InprocServer32') {
                $key.SetValue('', 'mscoree.dll')
                $key.SetValue('ThreadingModel', 'Both')
            }
            $key.SetValue('Class', $class)
            $key.SetValue('Assembly', $assembly.FullName)
            $key.SetValue('RuntimeVersion', 'v4.0.30319')
            $key.SetValue('CodeBase', ([Uri]$addinFile).ToString())
        } finally { $key.Close() }
    }
    $key = $Root.CreateSubKey($startup)
    try { $key.SetValue('', 1) } finally { $key.Close() }
}

if ($MyInvocation.InvocationName -eq '.') { return }
if (!$Action) { throw 'Run Install.cmd or Uninstall.cmd.' }
if (![Environment]::Is64BitProcess) { throw 'Use 64-bit Windows PowerShell.' }
if (Get-Process -Name SLDWORKS -ErrorAction SilentlyContinue) {
    throw 'Close SOLIDWORKS and run setup again.'
}
if ($MachineOnly) {
    Set-ReminderKeys ([Microsoft.Win32.Registry]::LocalMachine) 'Machine' $Action
    return
}
$stage = $null
try {
    if ($Action -eq 'Install') {
        $sw = (Get-ItemProperty -LiteralPath $setupKey).'SolidWorks Folder'
        foreach ($item in 'SLDWORKS.exe', 'setup\i386\swactwiz.exe', 'SolidWorks.Interop.sldworks.dll', 'SolidWorks.Interop.swpublished.dll') {
            if (!(Test-Path -LiteralPath (Join-Path $sw $item) -PathType Leaf)) { throw "Missing SOLIDWORKS file: $item" }
        }
        $stage = Join-Path $localFolder ([guid]::NewGuid().ToString('N'))
        $candidate = Join-Path $stage 'LicenceReminder.dll'
        & (Join-Path $PSScriptRoot 'Build.ps1') -OutputDirectory $stage
        Assert-ReminderCompatibility $candidate $sw
    }

    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Set-ReminderKeys ([Microsoft.Win32.Registry]::LocalMachine) 'Machine' $Action
    } else {
        $arguments = '-NoProfile -NonInteractive -File "{0}" -Action {1} -MachineOnly' -f $PSCommandPath, $Action
        $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -PassThru -Wait
        if ($child.ExitCode -ne 0) { throw 'Machine registration failed. Close SOLIDWORKS and check administrator access.' }
    }
    if ($Action -eq 'Install') {
        if ([IO.File]::Exists($addinFile)) {
            [IO.File]::Replace($candidate, $addinFile, [System.Management.Automation.Language.NullString]::Value)
        } else {
            [IO.File]::Move($candidate, $addinFile)
        }
    }
    Set-ReminderKeys ([Microsoft.Win32.Registry]::CurrentUser) 'User' $Action
    if ($Action -eq 'Uninstall' -and [IO.File]::Exists($addinFile)) { [IO.File]::Delete($addinFile) }
} finally {
    if ($stage -and [IO.Directory]::Exists($stage)) {
        [IO.File]::Delete($candidate)
        [IO.Directory]::Delete($stage)
    }
}
if ($Action -eq 'Install') { Write-Host "$addinTitle installed. Start SOLIDWORKS to load it." }
else { Write-Host "$addinTitle uninstalled." }
