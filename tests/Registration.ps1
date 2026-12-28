param([string]$BuildFile = (Join-Path $env:LOCALAPPDATA 'SOLIDWORKS Licence Reminder\Build\LicenceReminder.dll'))

$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -LiteralPath $PSScriptRoot) 'Setup.ps1')

function Assert-Registration($condition, $name) {
    if (!$condition) { throw "FAIL $name" }
    Write-Host "PASS $name"
}

Assert-Registration ($addinFile -eq (Join-Path $env:LOCALAPPDATA 'SOLIDWORKS Licence Reminder\LicenceReminder.dll')) 'Installation uses the local user profile'
$sw = (Get-ItemProperty -LiteralPath $setupKey).'SolidWorks Folder'
Assert-ReminderCompatibility $BuildFile $sw
Write-Host 'PASS Local build loads against both installed SOLIDWORKS libraries'
$rejected = $false
try { Assert-ReminderCompatibility (Join-Path $sw 'SolidWorks.Interop.swpublished.dll') $sw }
catch { if ($_.Exception.Message -notlike '*incompatible*') { throw }; $rejected = $true }
Assert-Registration $rejected 'Reject a DLL without matching SOLIDWORKS references'

# Exercise the registry format without replacing the installed DLL.
$addinFile = $BuildFile
$testName = 'Software\SW-Reminder-Test-' + [guid]::NewGuid().ToString('N')
$testRoot = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($testName)
try {
    $machine = $testRoot.CreateSubKey('Machine')
    $user = $testRoot.CreateSubKey('User')
    $id = '{4F3F460E-8CCB-4A1F-8E8D-74CF2CC07A0E}'
    $addin = "Software\SolidWorks\Addins\$id"
    $startup = "Software\SolidWorks\AddInsStartup\$id"
    $clsid = "Software\Classes\CLSID\$id"
    $sibling = 'Software\SolidWorks\Addins\other'
    $machine.CreateSubKey($sibling).Close()
    foreach ($attempt in 1, 2) {
        Set-ReminderKeys $machine 'Machine' 'Install'
        Set-ReminderKeys $user 'User' 'Install'
    }
    Assert-Registration ($machine.OpenSubKey($addin).GetValue('Title') -eq 'SOLIDWORKS Licence Reminder') 'Add-in catalogue title'
    Assert-Registration ($user.OpenSubKey($startup).GetValue('') -eq 1) 'Current user SOLIDWORKS startup flag'
    $server = $user.OpenSubKey("$clsid\InprocServer32")
    $path = ([uri]$server.GetValue('CodeBase')).LocalPath
    $versioned = $server.OpenSubKey([Reflection.AssemblyName]::GetAssemblyName($path).Version.ToString())
    $expectedCodeBase = 'file:///' + $path.Replace('\','/')
    Assert-Registration ($server.GetValue('CodeBase') -eq $expectedCodeBase -and $versioned.GetValue('CodeBase') -eq $expectedCodeBase) 'Both COM paths preserve literal spaces'
    $versioned.Close()
    Assert-Registration ($path -eq (Resolve-Path -LiteralPath $BuildFile).Path) 'COM codebase resolves to the local build'
    Assert-Registration ($server.GetValue('Assembly') -eq [Reflection.AssemblyName]::GetAssemblyName($path).FullName) 'Assembly identity matches'
    Assert-Registration ($server.GetValue('Class') -eq 'LicenceReminder.ReminderAddin' -and $server.GetValue('') -eq 'mscoree.dll') 'Framework COM registration values'
    $server.Close()
    foreach ($attempt in 1, 2) {
        Set-ReminderKeys $machine 'Machine' 'Uninstall'
        Set-ReminderKeys $user 'User' 'Uninstall'
    }
    Assert-Registration (!$machine.OpenSubKey($addin) -and !$user.OpenSubKey($startup) -and !$user.OpenSubKey($clsid)) 'Repeat removal clears only reminder keys'
    Assert-Registration ($null -ne $machine.OpenSubKey($sibling)) 'Other add-ins unchanged'
} finally {
    $machine.Close()
    $user.Close()
    $testRoot.Close()
    [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($testName)
}
Assert-Registration (!$([Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($testName))) 'Temporary registry tree removed'
