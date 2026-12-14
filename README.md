# PSSomeTelnetThings

Telnet client written in PowerShell, for network equipment that is reachable only with Telnet: option negotiation (RFC 854), automatic login with a `PSCredential`, then an interactive shell with prompt detection, expect-like waits and automatic pager answers, driven with the cmdlets of [PSSomeShellThings](../PSSomeShellThings), the same ones as an SSH shell of [PSSomeSshThings](../PSSomeSshThings).

Telnet sends everything in clear, passwords included: use SSH whenever the equipment allows it.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- [PSSomeShellThings](../PSSomeShellThings): imported automatically from the sibling `PSSomeShellThings` folder, or from `PSModulePath`

## Installation

Import the module from the `UDF` directory (PSSomeShellThings is loaded with it):

```powershell
Import-Module "S:\Scripts\PowerShell\UDF\PSSomeTelnetThings"
```

## Examples

```powershell
# Login and prompt detection
$t = New-TelnetSession sw-old-01 -Credential (Get-Credential) -Prompt '[\w\-\.\(\)]+[>#]\s*$'
$t.InitialOutput                                   # banner and login messages

# Commands: output without the echo and the prompt, pagers answered
Invoke-ShellCommand $t "show version"
$config = Invoke-ShellCommand $t "show running-config" -TimeoutSec 120

# Privileged mode
Send-ShellText $t "enable"
$r = Wait-ShellPattern $t ([ordered]@{ Secret = 'Password:\s*$'; Enabled = '#\s*$' }) -Response @{ Secret = $enableSecret }

# Interactive terminal in the console (Ctrl+] gives the hand back, the session stays open)
Enter-Shell $t

Remove-TelnetSession $t

# Device that asks for a password only (Cisco line password): the same call works
$t = New-TelnetSession 192.0.2.20 -Credential $cred -Prompt '>\s*$'

# Without -Credential: the script answers the prompts itself
$t = New-TelnetSession 192.0.2.30
Send-ShellText $t "admin"; $null = Read-ShellText $t -Expect 'Password:\s*$'
Send-ShellText $t $password; $null = Read-ShellText $t -Expect '#\s*$'
```

## Login

| Step | Default pattern (`-...Pattern` to change it) | Action |
|---|---|---|
| Login prompt | `(?i)(user\s?name\|login)\s*:\s*$` | Sends the user name |
| Password prompt | `(?i)pass(word\|code)\s*:\s*$` | Sends the password |
| After the password: failure message | `(?i)(incorrect\|invalid\|fail(ed\|ure)\|denied\|bad password\|try again)` | Error with the line of the device |
| After the password: login or password prompt again | | Error |
| Prompt (`-Prompt`) | | Login done |

Without `-Prompt`, the login is considered done when no failure and no new prompt has come for 3 seconds: giving `-Prompt` is faster and more reliable.

## Telnet options

| Option | Behaviour |
|---|---|
| ECHO, SGA (server side) | Accepted: the server echoes, character mode |
| TTYPE | Accepted: `-TerminalType` (vt100) is sent when the server asks for it |
| NAWS | Accepted: `-Columns` x `-Rows` (250 x 50, so long lines are not wrapped); `Enter-Shell` sends the size of the console window, then the former size when leaving |
| SGA (client side) | Accepted |
| Others (LINEMODE, NEW-ENVIRON, TSPEED...) | Refused |

The client answers the requests of the server and does not start any negotiation, so it also works with devices that send raw text on the Telnet port. A 0xFF data byte is sent and received as `IAC IAC`, and a carriage return not followed by a line feed is sent as `CR NUL`. Commands are ended with `CR LF` (`-NewLine`).

## Functions

### Session (2 public)

| Function | Description |
|---|---|
| `New-TelnetSession` | Opens a Telnet session, logs in and returns a shell (PSSomeShellThings cmdlets) |
| `Remove-TelnetSession` | Closes a Telnet session |

### Internal functions

| Function | Description |
|---|---|
| `New-TelnetTransport` | TCP connection and transport (receive, send, resize, state, close) for PSSomeShellThings |
| `Read-TelnetData` | Separates the data from the Telnet commands, answers the negotiation (parser state kept between reads) |
| `Invoke-TelnetNegotiation` | Answers WILL / WONT / DO / DONT without loops |
| `Send-TelnetWindowSize` | NAWS subnegotiation |
| `Send-TelnetCommand` | Sends an IAC sequence |
| `ConvertTo-TelnetData` | Doubles IAC, sends a lone CR as CR NUL |
| `Invoke-TelnetLogin` | Answers the login and password prompts |
| `Initialize-TelnetModuleState` | Telnet commands and accepted options |

## Security notes

- Telnet has no encryption and no server authentication: the password and the whole session can be read or changed on the network. Prefer SSH (`New-SshSession`, with `-AllowLegacyAlgorithms` or `-AllowSsh1` for old equipment).
- The password is taken as a `PSCredential` and converted to plain text only when it is sent.

## Tests

`tests\Test-Telnet.ps1` starts two instances of `tests\Start-TelnetTestServer.ps1` on 127.0.0.1 (a switch emulation, with user name and password on port 2323, password only on port 2324; PuTTY's `plink -telnet` works against it), then tests the login (success, failures, without `-Prompt`, without `-Credential`), the negotiated terminal type and size, the resize, the pager, `enable`, the automatic answers, the 0xFF data byte and the closing of the connection. Run it with Windows PowerShell 5.1 and PowerShell 7; the servers are stopped at the end.

## License

This project is licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE).

## Author

Loïc Ade
