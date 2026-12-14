function New-TelnetSession {
    <#
    .SYNOPSIS
        Opens a Telnet session to network equipment, logs in and returns a shell.

    .DESCRIPTION
        Connects, answers the option negotiation (the server echoes, the client sends its terminal
        type and window size), then, with -Credential, answers the login and password prompts. The
        result is a shell used with the cmdlets of PSSomeShellThings: Invoke-ShellCommand,
        Send-ShellText, Read-ShellText, Wait-ShellPattern, Close-Shell (or Remove-TelnetSession).
        The output is cleaned (escape sequences, carriage returns) and the pager prompts
        ("--More--"...) are answered automatically.

        Login: before the password, the login prompt (-LoginPattern) is answered with the user name
        and the password prompt (-PasswordPattern) with the password; a device that asks only for a
        password works too. After the password, a failure message (-LoginFailurePattern), or the
        login or password prompt coming back, means that the login failed. With -Prompt, the login is
        complete when the prompt appears (recommended); without it, when nothing has come for a few
        seconds.

        Telnet sends everything in clear, password included: use SSH when the equipment allows it.

    .PARAMETER ComputerName
        Server name or address.

    .PARAMETER Port
        TCP port (23).

    .PARAMETER Credential
        User name and password. Without it, the session opens as is and the script answers the
        prompts itself.

    .PARAMETER Prompt
        Regular expression of the prompt, anchored at the end (e.g. '[\w\-\.\(\)]+[>#]\s*$').

    .PARAMETER LoginPattern
        Regular expression of the login prompt.

    .PARAMETER PasswordPattern
        Regular expression of the password prompt.

    .PARAMETER LoginFailurePattern
        Regular expression of the messages of a failed login (only looked for after the password).

    .PARAMETER TerminalType
        Terminal type sent when the server asks for it (vt100).

    .PARAMETER Columns
        Terminal width sent to the server (250: long lines are not wrapped by the equipment).

    .PARAMETER Rows
        Terminal height sent to the server.

    .PARAMETER NewLine
        Line ending sent after each command (CR LF, the Telnet new line).

    .PARAMETER PagerPattern
        Regular expression of the pager prompts; empty to disable the automatic answer.

    .PARAMETER PagerResponse
        Text sent to a pager prompt (a space).

    .PARAMETER Encoding
        Text encoding (UTF-8).

    .PARAMETER ConnectTimeoutSec
        TCP connection timeout.

    .PARAMETER TimeoutSec
        Maximum wait of each login step and of the first prompt.

    .OUTPUTS
        PSCustomObject (PSSomeTelnetThings.Session, PSSomeShellThings.Shell); InitialOutput holds what
        was shown before the prompt (banner, login messages).

    .EXAMPLE
        $t = New-TelnetSession sw-old-01 -Credential (Get-Credential) -Prompt '[\w\-\.\(\)]+[>#]\s*$'
        Invoke-ShellCommand $t "show version"
        Remove-TelnetSession $t

    .EXAMPLE
        $t = New-TelnetSession 192.0.2.20 -Prompt '[>#]\s*$' -Credential $cred
        Send-ShellText $t "enable"
        $null = Read-ShellText $t -Expect 'Password:\s*$'
        Send-ShellText $t $enableSecret
        $null = Read-ShellText $t -Expect '#\s*$'

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, Position = 0)]
        [string]$ComputerName,
        [ValidateRange(1, 65535)]
        [int]$Port = 23,
        [System.Management.Automation.PSCredential]$Credential,
        [string]$Prompt,
        [string]$LoginPattern = '(?i)(user\s?name|login)\s*:\s*$',
        [string]$PasswordPattern = '(?i)pass(word|code)\s*:\s*$',
        [string]$LoginFailurePattern = '(?i)(incorrect|invalid|fail(ed|ure)|denied|bad password|try again)',
        [string]$TerminalType = "vt100",
        [ValidateRange(20, 10000)]
        [int]$Columns = 250,
        [ValidateRange(5, 10000)]
        [int]$Rows = 50,
        [string]$NewLine = "`r`n",
        [AllowEmptyString()]
        [string]$PagerPattern = '--\s?[Mm]ore\s?--|<--- More --->|Press any key to continue|-- More --',
        [string]$PagerResponse = " ",
        [System.Text.Encoding]$Encoding,
        [ValidateRange(1, 3600)]
        [int]$ConnectTimeoutSec = 15,
        [ValidateRange(1, 3600)]
        [int]$TimeoutSec = 30
    )
    $oTransport = New-TelnetTransport -ComputerName $ComputerName -Port $Port -ConnectTimeoutSec $ConnectTimeoutSec -TimeoutSec $TimeoutSec -TerminalType $TerminalType -Columns $Columns -Rows $Rows
    $hState = @{
        Transport = $oTransport; Prompt = $Prompt; NewLine = $NewLine; PagerPattern = $PagerPattern
        PagerResponse = $PagerResponse; Encoding = $Encoding; TypeName = "PSSomeTelnetThings.Session"
    }
    $oShell = New-ShellState @hState
    $oShell | Add-Member -NotePropertyName Port -NotePropertyValue $Port
    $oShell | Add-Member -NotePropertyName UserName -NotePropertyValue $(if ($Credential) { $Credential.UserName } else { $null })
    try {
        if ($Credential) {
            $hLogin = @{
                Shell = $oShell; Credential = $Credential; Prompt = $Prompt; LoginPattern = $LoginPattern
                PasswordPattern = $PasswordPattern; LoginFailurePattern = $LoginFailurePattern; TimeoutSec = $TimeoutSec
            }
            $oShell.InitialOutput = Invoke-TelnetLogin @hLogin
        } elseif ($Prompt) {
            $oResult = Wait-ShellPattern -Shell $oShell -Pattern @($Prompt) -TimeoutSec $TimeoutSec -NoThrow
            if ($oResult.TimedOut) { Write-Warning "No prompt matching '$Prompt' within $TimeoutSec s; received: $(($oResult.Output -split "`n") | Select-Object -Last 1)" }
            $oShell.InitialOutput = $oResult.Output
        } else {
            $oShell.InitialOutput = Read-ShellText -Shell $oShell -TimeoutSec ([Math]::Min($TimeoutSec, 5)) -IdleMs 800
        }
    } catch {
        Close-Shell $oShell
        throw
    }
    Write-Verbose "Telnet session to ${ComputerName}:$Port open."
    return $oShell
}
