$ErrorActionPreference = 'Stop'
$project = Split-Path -LiteralPath $PSScriptRoot
$out = Join-Path $env:TEMP ('SW Launcher Test ' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $out
try {
    # Never run the real setup or remove an installed add-in in this test.
    Set-Content -LiteralPath (Join-Path $out 'Setup.ps1') -Encoding ASCII -Value @'
param($Action)
Write-Output "$Action $([Environment]::Is64BitProcess)"
exit 23
'@
    foreach ($action in 'Install','Uninstall') {
        Copy-Item -LiteralPath (Join-Path $project "$action.cmd") -Destination $out
        $start = [Diagnostics.ProcessStartInfo]::new($env:ComSpec, "/d /c $action.cmd")
        $start.WorkingDirectory = $out
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardInput = $start.RedirectStandardOutput = $true
        # A UTF-8 BOM in redirected input can satisfy cmd's pause before the test sends a key.
        $encoding = [Console]::InputEncoding
        $hasBom = $encoding.CodePage -eq 65001 -and $encoding.GetPreamble().Length -gt 0
        try {
            if ($hasBom) { [Console]::InputEncoding = [Text.UTF8Encoding]::new($false) }
            $process = [Diagnostics.Process]::Start($start)
        } finally {
            if ($hasBom) { [Console]::InputEncoding = $encoding }
        }
        try {
            $line = $process.StandardOutput.ReadLineAsync()
            if (!$line.Wait(10000) -or $line.Result -ne "$action True") { throw "FAIL $action did not reach 64-bit setup" }
            if ($process.WaitForExit(300)) { throw "FAIL $action closed without waiting for a key" }
            $process.StandardInput.WriteLine('x')
            if (!$process.WaitForExit(5000) -or $process.ExitCode -ne 23) { throw "FAIL $action lost the setup error" }
            Write-Host "PASS $action reaches 64-bit setup, pauses and returns the error"
        } finally {
            $process.StandardInput.Close()
            if (!$process.WaitForExit(2000)) { $process.Kill() }
            $process.Dispose()
        }
    }
} finally {
    foreach ($file in 'Setup.ps1','Install.cmd','Uninstall.cmd') {
        $path = Join-Path $out $file
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
    [IO.Directory]::Delete($out)
}
