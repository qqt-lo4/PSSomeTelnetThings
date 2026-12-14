function Invoke-TelnetLogin {
    <#
    .SYNOPSIS
        Answers the login and password prompts of a Telnet session (internal).

    .DESCRIPTION
        Before the password: the login prompt gets the user name, the password prompt gets the
        password. After the password: the prompt (when given) ends the login; a failure message, or a
        login or password prompt coming back, raises an error. Without a prompt pattern, the login is
        considered done when none of these has come for a few seconds.

    .PARAMETER Shell
        Telnet session.

    .PARAMETER Credential
        User name and password.

    .PARAMETER Prompt
        Prompt pattern, or empty.

    .PARAMETER LoginPattern
        Login prompt pattern.

    .PARAMETER PasswordPattern
        Password prompt pattern.

    .PARAMETER LoginFailurePattern
        Failure message pattern.

    .PARAMETER TimeoutSec
        Maximum wait of each step.

    .OUTPUTS
        System.String: the output shown during the login (banner, messages, prompt).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Shell, [System.Management.Automation.PSCredential]$Credential, [string]$Prompt, [string]$LoginPattern,
          [string]$PasswordPattern, [string]$LoginFailurePattern, [int]$TimeoutSec)
    $sName = $Shell.ComputerName
    $oOutput = New-Object System.Text.StringBuilder
    $bPasswordSent = $false
    for ($iStep = 0; $iStep -lt 10; $iStep++) {
        $hPatterns = [ordered]@{}
        if ($Prompt) { $hPatterns.Prompt = $Prompt }
        if ($bPasswordSent) { $hPatterns.Failure = $LoginFailurePattern }
        $hPatterns.Password = $PasswordPattern
        $hPatterns.Login = $LoginPattern
        # After the password, without a prompt pattern: a short wait tells whether the login failed
        $iWait = if ($bPasswordSent -and -not $Prompt) { [Math]::Min($TimeoutSec, 3) } else { $TimeoutSec }
        $oResult = Wait-ShellPattern -Shell $Shell -Pattern $hPatterns -TimeoutSec $iWait -NoThrow
        $null = $oOutput.Append($oResult.Output)
        if ($oResult.TimedOut) {
            if ($bPasswordSent -and -not $Prompt -and (Test-ShellOpen $Shell)) { return $oOutput.ToString() }
            $sLast = (($oOutput.ToString() -split "`n") | Select-Object -Last 2) -join ' | '
            if (-not (Test-ShellOpen $Shell)) { throw "Telnet login on $sName failed: the connection was closed. Last output: $sLast" }
            $sStep = if (-not $bPasswordSent) { "a login or password prompt" } else { "the prompt '$Prompt'" }
            throw "Telnet login on ${sName}: timeout ($iWait s) waiting for $sStep. Last output: $sLast"
        }
        switch ($oResult.Name) {
            "Prompt" { return $oOutput.ToString() }
            "Failure" {
                $sLine = @($oResult.Output -split "`n" | Where-Object { $_ -match $LoginFailurePattern }) | Select-Object -Last 1
                throw "Telnet login failed for '$($Credential.UserName)' on ${sName}: $($sLine.Trim())"
            }
            "Login" {
                if ($bPasswordSent) { throw "Telnet login failed for '$($Credential.UserName)' on ${sName}: the login prompt came back." }
                Send-ShellText -Shell $Shell -Text $Credential.UserName
            }
            "Password" {
                if ($bPasswordSent) { throw "Telnet login failed for '$($Credential.UserName)' on ${sName}: the password prompt came back." }
                Send-ShellText -Shell $Shell -Text $Credential.Password
                $bPasswordSent = $true
            }
        }
    }
    throw "Telnet login on ${sName}: too many prompts."
}
