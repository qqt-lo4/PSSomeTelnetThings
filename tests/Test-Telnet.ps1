<#
    Tests of PSSomeTelnetThings against Start-TelnetTestServer.ps1, which this script starts on
    127.0.0.1 (Windows PowerShell, hidden windows): port 2323 with user name and password, port 2324
    with a password only. The servers are stopped at the end.
#>
Param([int]$Port = 2323, [int]$PasswordOnlyPort = 2324)
$ErrorActionPreference = "Stop"
$WarningPreference = "SilentlyContinue"
Import-Module (Join-Path $PSScriptRoot "..\PSSomeTelnetThings.psd1") -Force
$sServer = Join-Path $PSScriptRoot "Start-TelnetTestServer.ps1"
$aServers = @(
    (Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$sServer`" -Port $Port" -WindowStyle Hidden -PassThru),
    (Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$sServer`" -Port $PasswordOnlyPort -PasswordOnly" -WindowStyle Hidden -PassThru)
)
foreach ($iWait in $Port, $PasswordOnlyPort) {
    $oReady = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try { $oProbe = New-Object Net.Sockets.TcpClient "127.0.0.1", $iWait; $oProbe.Close(); break }
        catch { if ($oReady.Elapsed.TotalSeconds -gt 60) { throw "The Telnet test server on port $iWait did not start." }; Start-Sleep -Milliseconds 300 }
    }
}
$oCred = New-Object PSCredential ("tester", (ConvertTo-SecureString "test1pass" -AsPlainText -Force))
$oBad = New-Object PSCredential ("tester", (ConvertTo-SecureString "wrong" -AsPlainText -Force))
$sPrompt = 'sw1[>#]\s*$'
try {
$script:iPass = 0; $script:iFail = 0
function Test-Case([string]$Name, [scriptblock]$Body) {
    $w = [Diagnostics.Stopwatch]::StartNew()
    try { $r = & $Body; if ($r -eq $true) { $script:iPass++; Write-Host ("PASS {0} ({1} ms)" -f $Name, $w.ElapsedMilliseconds) } else { $script:iFail++; Write-Host "FAIL $Name : $r" -ForegroundColor Red } }
    catch { $script:iFail++; Write-Host "FAIL $Name : $_" -ForegroundColor Red }
}

Test-Case "login with -Prompt, banner in InitialOutput" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    $ok = $t.InitialOutput -match "User Access Verification" -and $t.InitialOutput -match "sw1>\s*$" -and $t.InitialOutput -notmatch "test1pass"
    Remove-TelnetSession $t
    if ($ok) { $true } else { $t.InitialOutput }
}
Test-Case "negotiated terminal type and window size" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt -TerminalType xterm -Columns 300 -Rows 60
    $r = Invoke-ShellCommand $t "show term"
    Remove-TelnetSession $t
    if ("$r" -eq "TTYPE=XTERM NAWS=300x60 NEWENV=refused") { $true } else { "$r" }
}
Test-Case "terminal resize (NAWS, used by Enter-Shell)" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    & $t.Transport.Resize $t.Transport 120 40
    $r = Invoke-ShellCommand $t "show term"
    Remove-TelnetSession $t
    if ("$r" -match "NAWS=120x40") { $true } else { "$r" }
}
# Only meaningful when the tests run without a console (CI, redirected input): otherwise it would open the terminal
if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { Test-Case "Enter-Shell refuses a redirected console" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    try { Enter-Shell $t; "entered!" } catch { if ("$_" -match "interactive console") { $true } else { "$_" } } finally { Remove-TelnetSession $t }
} }
Test-Case "command output, pager answered" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    $v = Invoke-ShellCommand $t "show version"
    $c = Invoke-ShellCommand $t "show clock"
    Remove-TelnetSession $t
    $iLines = @($v | Where-Object { $_ -match "^version line \d+\s*$" }).Count
    if ($iLines -eq 45 -and ($v -join "`n") -notmatch "More" -and "$c" -match "UTC") { $true } else { "lines=$iLines clock=$c`n$($v -join "`n")" }
}
Test-Case "enable with Read-ShellText / Send-ShellText (password not echoed)" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    Send-ShellText $t "enable"
    $null = Read-ShellText $t -Expect 'Password:\s*$'
    Send-ShellText $t (ConvertTo-SecureString "secret" -AsPlainText -Force)
    $out = Read-ShellText $t -Expect 'sw1#\s*$'
    Remove-TelnetSession $t
    if ($out -notmatch "secret") { $true } else { $out }
}
Test-Case "Wait-ShellPattern with automatic answer" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    Send-ShellText $t "enable"
    $r = Wait-ShellPattern $t ([ordered]@{ Secret = 'Password:\s*$'; Enabled = 'sw1#\s*$' }) -Response @{ Secret = "secret" }
    Remove-TelnetSession $t
    if ($r.Name -eq "Enabled" -and $r.Responses -eq 1) { $true } else { $r | Out-String }
}
Test-Case "0xFF data byte (IAC IAC) decoded" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt -Encoding ([Text.Encoding]::GetEncoding(28591))
    $r = Invoke-ShellCommand $t "show binary"
    Remove-TelnetSession $t
    if ("$r" -eq "A$([char]0xFF)B") { $true } else { (([int[]][char[]]"$r") -join ",") }
}
Test-Case "wrong password: clear error" {
    try { $null = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oBad -Prompt $sPrompt; "accepted!" }
    catch { if ("$_" -match "Telnet login failed for 'tester'.*Login invalid") { $true } else { "$_" } }
}
Test-Case "wrong password without -Prompt: clear error" {
    try { $null = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oBad; "accepted!" }
    catch { if ("$_" -match "Telnet login failed") { $true } else { "$_" } }
}
Test-Case "login without -Prompt, then -Prompt on the command" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred
    $c = Invoke-ShellCommand $t "show clock" -Prompt $sPrompt
    Remove-TelnetSession $t
    if ("$c" -match "UTC") { $true } else { "$c" }
}
Test-Case "password-only device" {
    $t = New-TelnetSession 127.0.0.1 -Port $PasswordOnlyPort -Credential $oCred -Prompt $sPrompt
    $c = Invoke-ShellCommand $t "show clock"
    Remove-TelnetSession $t
    if ("$c" -match "UTC") { $true } else { "$c" }
}
Test-Case "no -Credential: script answers the prompts" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port
    $ok1 = $t.InitialOutput -match "Username:\s*$"
    Send-ShellText $t "tester"; $null = Read-ShellText $t -Expect 'Password:\s*$'
    Send-ShellText $t "test1pass"; $null = Read-ShellText $t -Expect $sPrompt
    Remove-TelnetSession $t
    if ($ok1) { $true } else { $t.InitialOutput }
}
Test-Case "exit: connection closed, Send raises a clear error" {
    $t = New-TelnetSession 127.0.0.1 -Port $Port -Credential $oCred -Prompt $sPrompt
    Send-ShellText $t "exit"
    $null = Read-ShellText $t -TimeoutSec 5 -IdleMs 1500
    $bClosed = -not (Test-ShellOpen $t)
    try { Send-ShellText $t "show clock"; "sent!" } catch { if ($bClosed -and "$_" -match "closed") { $true } else { "closed=$bClosed $_" } }
}
Test-Case "connection refused: clear error" {
    try { $null = New-TelnetSession 127.0.0.1 -Port 2399 -ConnectTimeoutSec 3; "connected!" } catch { if ("$_" -match "Cannot connect") { $true } else { "$_" } }
}
Write-Host "`n$($script:iPass) passed, $($script:iFail) failed ($($PSVersionTable.PSVersion))"
} finally {
    foreach ($oServer in $aServers) { Stop-Process -Id $oServer.Id -Force -ErrorAction SilentlyContinue }
}
