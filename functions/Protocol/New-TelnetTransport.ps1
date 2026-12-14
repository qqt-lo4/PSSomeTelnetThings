function New-TelnetTransport {
    <#
    .SYNOPSIS
        Opens the TCP connection of a Telnet session and wraps it as a transport for PSSomeShellThings (internal).

    .DESCRIPTION
        Receive waits for data (socket poll), reads what is available and returns the data without
        the Telnet commands (Read-TelnetData answers them). Send encodes the data (IAC doubled, CR
        NUL) and writes it. Resize sends the new window size (NAWS) when the server accepted it.
        Close closes the TCP connection.

    .PARAMETER ComputerName
        Server name or address.

    .PARAMETER Port
        TCP port.

    .PARAMETER ConnectTimeoutSec
        TCP connection timeout.

    .PARAMETER TimeoutSec
        Read and write timeout of the socket.

    .PARAMETER TerminalType
        Terminal type sent when the server asks for it.

    .PARAMETER Columns
        Terminal width sent with NAWS.

    .PARAMETER Rows
        Terminal height sent with NAWS.

    .OUTPUTS
        PSCustomObject (transport for New-ShellState).

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    Param([string]$ComputerName, [int]$Port, [int]$ConnectTimeoutSec, [int]$TimeoutSec, [string]$TerminalType, [int]$Columns, [int]$Rows)
    $oTcp = New-Object System.Net.Sockets.TcpClient
    $oAsync = $oTcp.BeginConnect($ComputerName, $Port, $null, $null)
    if (-not $oAsync.AsyncWaitHandle.WaitOne($ConnectTimeoutSec * 1000)) {
        $oTcp.Close()
        throw "Cannot connect to $ComputerName on TCP port $Port (timeout)."
    }
    try {
        $oTcp.EndConnect($oAsync)
    } catch {
        $oTcp.Close()
        $oInner = $_.Exception; while ($oInner.InnerException) { $oInner = $oInner.InnerException }
        throw "Cannot connect to $ComputerName on TCP port ${Port}: $($oInner.Message)"
    }
    $oTcp.NoDelay = $true
    $oTcp.ReceiveTimeout = $TimeoutSec * 1000
    $oTcp.SendTimeout = $TimeoutSec * 1000
    return [pscustomobject]@{
        Name          = "Telnet"
        ComputerName  = $ComputerName
        Port          = $Port
        Tcp           = $oTcp
        Socket        = $oTcp.Client
        Stream        = $oTcp.GetStream()
        ReadBuffer    = New-Object byte[] 65536
        Closed        = $false
        TerminalType  = $TerminalType
        Columns       = $Columns
        Rows          = $Rows
        ParseState    = 0
        ParseCommand  = 0
        SubBuffer     = New-Object System.IO.MemoryStream
        LocalOptions  = @{}
        RemoteOptions = @{}
        Receive       = {
            Param($Transport, [int]$WaitMs)
            if ($Transport.Closed) { return ,(New-Object byte[] 0) }
            if (-not $Transport.Stream.DataAvailable) {
                $iMicroseconds = [int][Math]::Min([long][Math]::Max($WaitMs, 0) * 1000, [int]::MaxValue)
                if (-not $Transport.Socket.Poll($iMicroseconds, [System.Net.Sockets.SelectMode]::SelectRead)) { return ,(New-Object byte[] 0) }
            }
            $iRead = 0
            try { $iRead = $Transport.Stream.Read($Transport.ReadBuffer, 0, $Transport.ReadBuffer.Length) } catch { $iRead = 0 }
            if ($iRead -le 0) {
                # Readable without data: the server closed the connection
                $Transport.Closed = $true
                try { $Transport.Tcp.Close() } catch {}
                return ,(New-Object byte[] 0)
            }
            return ,(Read-TelnetData $Transport $Transport.ReadBuffer $iRead)
        }
        Send          = {
            Param($Transport, [byte[]]$Data)
            if ($Transport.Closed) { throw "The Telnet connection to $($Transport.ComputerName) is closed." }
            Send-TelnetCommand $Transport (ConvertTo-TelnetData $Data) -Raw
        }
        Resize        = {
            Param($Transport, [int]$Columns, [int]$Rows)
            $Transport.Columns = $Columns; $Transport.Rows = $Rows
            # The new size is sent only when the server accepted NAWS
            if ($Transport.LocalOptions[31]) { Send-TelnetWindowSize $Transport }
        }
        IsOpen        = {
            Param($Transport)
            -not $Transport.Closed
        }
        Close         = {
            Param($Transport)
            $Transport.Closed = $true
            try { $Transport.Stream.Dispose() } catch {}
            try { $Transport.Tcp.Close() } catch {}
        }
    }
}
