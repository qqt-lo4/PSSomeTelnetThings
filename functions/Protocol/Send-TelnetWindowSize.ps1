function Send-TelnetWindowSize {
    <#
    .SYNOPSIS
        Sends the terminal size (NAWS subnegotiation, RFC 1073) (internal).

    .PARAMETER Transport
        Telnet transport.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Transport)
    $aSize = [byte[]]@(
        (($Transport.Columns -shr 8) -band 0xFF), ($Transport.Columns -band 0xFF),
        (($Transport.Rows -shr 8) -band 0xFF), ($Transport.Rows -band 0xFF))
    $oWire = New-Object System.IO.MemoryStream
    foreach ($iByte in @(255, 250, 31)) { $oWire.WriteByte($iByte) }
    # A size byte equal to 255 is doubled
    foreach ($iByte in $aSize) { $oWire.WriteByte($iByte); if ($iByte -eq 255) { $oWire.WriteByte(255) } }
    foreach ($iByte in @(255, 240)) { $oWire.WriteByte($iByte) }
    Send-TelnetCommand $Transport $oWire.ToArray() -Raw
}
