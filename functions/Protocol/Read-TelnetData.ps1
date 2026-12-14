function Read-TelnetData {
    <#
    .SYNOPSIS
        Separates the data from the Telnet commands in bytes received from the server (internal).

    .DESCRIPTION
        IAC IAC gives a 0xFF data byte; option requests (WILL, WONT, DO, DONT) are answered, the
        terminal type is sent when the server asks for it (TTYPE SEND), the other commands (NOP, GA,
        DM...) and subnegotiations are dropped. The parser state is kept in the transport, so a
        command cut between two reads is completed by the next one. The data between commands is
        copied in blocks.

    .PARAMETER Transport
        Telnet transport.

    .PARAMETER Buffer
        Bytes received.

    .PARAMETER Count
        Number of bytes in Buffer.

    .OUTPUTS
        System.Byte[] (the data, without the Telnet commands).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Transport, [byte[]]$Buffer, [int]$Count)
    $oData = New-Object System.IO.MemoryStream
    $oSub = $Transport.SubBuffer
    $i = 0
    while ($i -lt $Count) {
        $iState = $Transport.ParseState
        if ($iState -eq 0) {
            # Data: copy everything up to the next IAC
            $iIac = [Array]::IndexOf($Buffer, [byte]255, $i, $Count - $i)
            if ($iIac -lt 0) { $oData.Write($Buffer, $i, $Count - $i); break }
            if ($iIac -gt $i) { $oData.Write($Buffer, $i, $iIac - $i) }
            $Transport.ParseState = 1
            $i = $iIac + 1
            continue
        }
        $iByte = [int]$Buffer[$i]
        $i++
        if ($iState -eq 1) {
            # After IAC
            if ($iByte -eq 255) { $oData.WriteByte(255); $Transport.ParseState = 0 }
            elseif ($iByte -ge 251) { $Transport.ParseCommand = $iByte; $Transport.ParseState = 2 }
            elseif ($iByte -eq 250) { $oSub.SetLength(0); $Transport.ParseState = 3 }
            else { $Transport.ParseState = 0 }
        } elseif ($iState -eq 2) {
            # Option of WILL / WONT / DO / DONT
            $Transport.ParseState = 0
            Invoke-TelnetNegotiation $Transport $Transport.ParseCommand $iByte
        } elseif ($iState -eq 3) {
            # Subnegotiation content
            if ($iByte -eq 255) { $Transport.ParseState = 4 }
            elseif ($oSub.Length -lt 4096) { $oSub.WriteByte($iByte) }
        } else {
            # IAC inside a subnegotiation: SE ends it, IAC IAC is a 0xFF byte
            if ($iByte -eq 240) {
                $Transport.ParseState = 0
                $aSub = $oSub.ToArray()
                if ($aSub.Length -ge 2 -and $aSub[0] -eq 24 -and $aSub[1] -eq 1) {
                    # TTYPE SEND: IAC SB TTYPE IS <terminal type> IAC SE
                    Write-Verbose "Telnet: terminal type $($Transport.TerminalType) sent"
                    $aType = [System.Text.Encoding]::ASCII.GetBytes($Transport.TerminalType.ToUpperInvariant())
                    Send-TelnetCommand $Transport ([byte[]](@(255, 250, 24, 0) + $aType + @(255, 240))) -Raw
                } elseif ($aSub.Length -ge 1) {
                    Write-Verbose "Telnet: subnegotiation of option $($aSub[0]) ignored"
                }
            } else {
                if ($iByte -eq 255) { $oSub.WriteByte(255) }
                $Transport.ParseState = 3
            }
        }
    }
    return ,$oData.ToArray()
}
