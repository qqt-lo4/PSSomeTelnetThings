function Send-TelnetCommand {
    <#
    .SYNOPSIS
        Sends a Telnet command (IAC sequence) to the server (internal).

    .PARAMETER Transport
        Telnet transport (New-TelnetTransport).

    .PARAMETER Bytes
        The bytes after IAC (e.g. DO, option), or a whole sequence with -Raw.

    .PARAMETER Raw
        Send the bytes as given (subnegotiations).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param($Transport, [byte[]]$Bytes, [switch]$Raw)
    $aWire = if ($Raw) { $Bytes } else { [byte[]](@([byte]255) + $Bytes) }
    try {
        $Transport.Stream.Write($aWire, 0, $aWire.Length)
    } catch {
        $Transport.Closed = $true
        throw "Telnet connection to $($Transport.ComputerName) lost while sending: $($_.Exception.InnerException.Message)"
    }
}
