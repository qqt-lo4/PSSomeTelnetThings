function ConvertTo-TelnetData {
    <#
    .SYNOPSIS
        Encodes data to send on a Telnet connection (internal).

    .DESCRIPTION
        A 0xFF byte is doubled (IAC IAC), and a carriage return that is not followed by a line feed is
        sent as CR NUL, as the Telnet network virtual terminal requires (RFC 854).

    .PARAMETER Data
        Bytes to send.

    .OUTPUTS
        System.Byte[]

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([byte[]]$Data)
    if ([Array]::IndexOf($Data, [byte]255) -lt 0 -and [Array]::IndexOf($Data, [byte]13) -lt 0) { return ,$Data }
    $oWire = New-Object System.IO.MemoryStream
    for ($i = 0; $i -lt $Data.Length; $i++) {
        $iByte = $Data[$i]
        $oWire.WriteByte($iByte)
        if ($iByte -eq 255) { $oWire.WriteByte(255) }
        elseif ($iByte -eq 13 -and ($i + 1 -ge $Data.Length -or $Data[$i + 1] -ne 10)) { $oWire.WriteByte(0) }
    }
    return ,$oWire.ToArray()
}
