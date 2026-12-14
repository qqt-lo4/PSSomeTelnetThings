function Invoke-TelnetNegotiation {
    <#
    .SYNOPSIS
        Answers an option request of the server (WILL, WONT, DO, DONT) (internal).

    .DESCRIPTION
        Answers only when the state of the option changes, so that the two sides cannot loop
        (RFC 854, RFC 1143 principle):
        - WILL: accepted (DO) for ECHO and SGA, refused (DONT) otherwise;
        - DO: accepted (WILL) for SGA, TTYPE and NAWS (then the window size is sent), refused (WONT)
          otherwise;
        - WONT / DONT: acknowledged when the option was on.

    .PARAMETER Transport
        Telnet transport.

    .PARAMETER Command
        251 (WILL), 252 (WONT), 253 (DO) or 254 (DONT).

    .PARAMETER Option
        Option code.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Transport, [int]$Command, [int]$Option)
    $sName = if ($script:TelnetOptionNames.ContainsKey($Option)) { $script:TelnetOptionNames[$Option] } else { "option $Option" }
    $sVerb = @{ 251 = "WILL"; 252 = "WONT"; 253 = "DO"; 254 = "DONT" }[$Command]
    Write-Verbose "Telnet: server $sVerb $sName"
    $hRemote = $Transport.RemoteOptions
    $hLocal = $Transport.LocalOptions
    switch ($Command) {
        251 {
            if ($script:TelnetRemoteOptions -contains $Option) {
                if (-not $hRemote[$Option]) { $hRemote[$Option] = $true; Send-TelnetCommand $Transport ([byte[]]@(253, $Option)) }
            } elseif ($hRemote[$Option] -ne $false) {
                $hRemote[$Option] = $false; Send-TelnetCommand $Transport ([byte[]]@(254, $Option))
            }
        }
        252 {
            if ($hRemote[$Option]) { Send-TelnetCommand $Transport ([byte[]]@(254, $Option)) }
            $hRemote[$Option] = $false
        }
        253 {
            if ($script:TelnetLocalOptions -contains $Option) {
                if (-not $hLocal[$Option]) {
                    $hLocal[$Option] = $true
                    Send-TelnetCommand $Transport ([byte[]]@(251, $Option))
                    if ($Option -eq 31) { Send-TelnetWindowSize $Transport }
                }
            } elseif ($hLocal[$Option] -ne $false) {
                $hLocal[$Option] = $false; Send-TelnetCommand $Transport ([byte[]]@(252, $Option))
            }
        }
        254 {
            if ($hLocal[$Option]) { Send-TelnetCommand $Transport ([byte[]]@(252, $Option)) }
            $hLocal[$Option] = $false
        }
    }
}
