<#
    Minimal Telnet test server emulating a switch, to test PSSomeTelnetThings (Test-Telnet.ps1 starts
    it). Validated independently with PuTTY: plink -telnet works against it. Listens on 127.0.0.1 only.
    Negotiation: DO TTYPE, DO NAWS, WILL ECHO, WILL SGA, DO NEW-ENVIRON (expects a refusal).
    Login: "Username:" / "Password:" (or password only with -PasswordOnly), "% Login invalid" on failure.
    CLI: enable (secret "secret"), show version (45 lines with --More--), show clock, show term
    (negotiated values), show binary (data byte 0xFF sent as IAC IAC), exit.
#>
Param(
    [int]$Port = 2323,
    [string]$UserName = "tester",
    [string]$Password = "test1pass",
    [switch]$PasswordOnly,
    [int]$MaxConnections = 1000
)
$ErrorActionPreference = "Stop"

function Send-Raw($C, [byte[]]$Bytes) { $C.Stream.Write($Bytes, 0, $Bytes.Length); $C.Stream.Flush() }
function Send-Text($C, [string]$Text) {
    $a = [Text.Encoding]::UTF8.GetBytes($Text)
    $o = New-Object IO.MemoryStream
    foreach ($b in $a) { $o.WriteByte($b); if ($b -eq 255) { $o.WriteByte(255) } }
    Send-Raw $C $o.ToArray()
}
# Reads one data byte, handling Telnet commands; returns -1 on close
function Read-DataByte($C) {
    while ($true) {
        $b = $C.Stream.ReadByte()
        if ($b -lt 0) { return -1 }
        if ($b -ne 255) { return $b }
        $cmd = $C.Stream.ReadByte()
        if ($cmd -eq 255) { return 255 }
        if ($cmd -ge 251 -and $cmd -le 254) {
            $opt = $C.Stream.ReadByte()
            $verb = @{ 251 = "WILL"; 252 = "WONT"; 253 = "DO"; 254 = "DONT" }[$cmd]
            $C.Log.Add("$verb $opt")
            if ($cmd -eq 251 -and $opt -eq 24) { Send-Raw $C ([byte[]]@(255, 250, 24, 1, 255, 240)) }
            if ($cmd -eq 252 -and $opt -eq 39) { $C.NewEnv = "refused" }
            continue
        }
        if ($cmd -eq 250) {
            $sub = New-Object Collections.Generic.List[int]
            while ($true) {
                $x = $C.Stream.ReadByte()
                if ($x -eq 255) { $y = $C.Stream.ReadByte(); if ($y -eq 240) { break } else { $sub.Add($y) } } else { $sub.Add($x) }
            }
            if ($sub[0] -eq 24 -and $sub[1] -eq 0) { $C.TermType = -join ($sub[2..($sub.Count - 1)] | ForEach-Object { [char]$_ }) }
            if ($sub[0] -eq 31) { $C.Naws = "{0}x{1}" -f ($sub[1] * 256 + $sub[2]), ($sub[3] * 256 + $sub[4]) }
            continue
        }
        # other commands ignored
    }
}
# Reads a line; echoes it when Echo is on; CR LF, CR NUL, CR and LF end it
function Read-Line($C, [bool]$Echo) {
    $sb = New-Object Text.StringBuilder
    while ($true) {
        $b = Read-DataByte $C
        if ($b -lt 0) { return $null }
        if ($C.SkipNext -and ($b -eq 10 -or $b -eq 0)) { $C.SkipNext = $false; continue }
        $C.SkipNext = $false
        if ($b -eq 13 -or $b -eq 10) {
            if ($b -eq 13) { $C.SkipNext = $true }
            if ($Echo) { Send-Text $C "`r`n" }
            $C.Lines.Add($sb.ToString())
            return $sb.ToString()
        }
        if ($b -eq 0) { continue }
        $null = $sb.Append([char]$b)
        if ($Echo) { Send-Raw $C ([byte[]]@($b)) }
    }
}
function Read-Key($C) {
    while ($true) { $b = Read-DataByte $C; if ($b -lt 0) { return -1 }; if ($C.SkipNext -and ($b -eq 10 -or $b -eq 0)) { $C.SkipNext = $false; continue }; $C.SkipNext = $false; return $b }
}

$oListener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback, $Port)
$oListener.Start()
Write-Host "Telnet test server on 127.0.0.1:$Port, user $UserName$(if ($PasswordOnly) { ' (password only)' })"
for ($n = 0; $n -lt $MaxConnections; $n++) {
    $oTcp = $oListener.AcceptTcpClient()
    $oTcp.ReceiveTimeout = 60000
    $C = [pscustomobject]@{ Stream = $oTcp.GetStream(); Log = New-Object Collections.Generic.List[string]; Lines = New-Object Collections.Generic.List[string]; TermType = $null; Naws = $null; NewEnv = $null; SkipNext = $false }
    Write-Host "Connection $n"
    try {
        # Option requests; the first IAC is sent alone to cut a command between two reads
        Send-Raw $C ([byte[]]@(255)); Start-Sleep -Milliseconds 80
        Send-Raw $C ([byte[]]@(253, 24, 255, 253, 31, 255, 251, 1, 255, 251, 3, 255, 253, 39))
        Send-Text $C "`r`nUser Access Verification`r`n`r`n"
        $bOk = $false
        for ($iTry = 0; $iTry -lt 3 -and -not $bOk; $iTry++) {
            $sUser = $UserName
            if (-not $PasswordOnly) {
                Send-Text $C "Username: "
                $sUser = Read-Line $C $true; if ($null -eq $sUser) { throw "closed" }
            }
            Send-Text $C "Password: "
            $sPass = Read-Line $C $false; if ($null -eq $sPass) { throw "closed" }
            Send-Text $C "`r`n"
            if ($sUser -eq $UserName -and $sPass -eq $Password) { $bOk = $true } else { Send-Text $C "% Login invalid`r`n`r`n" }
        }
        if (-not $bOk) { Send-Text $C "% Bad passwords`r`n"; throw "login failed" }
        Write-Host "  logged in; options: $($C.Log -join ', '); term $($C.TermType) $($C.Naws)"
        $sPrompt = "sw1>"
        Send-Text $C "`r`n$sPrompt"
        while ($true) {
            $sCmd = Read-Line $C $true
            if ($null -eq $sCmd) { break }
            $sCmd = $sCmd.Trim()
            Write-Host "  command: $sCmd"
            switch -Regex ($sCmd) {
                '^$' { Send-Text $C $sPrompt }
                '^en(able)?$' {
                    Send-Text $C "Password: "
                    $s = Read-Line $C $false
                    Send-Text $C "`r`n"
                    if ($s -eq "secret") { $sPrompt = "sw1#" } else { Send-Text $C "% Access denied`r`n" }
                    Send-Text $C $sPrompt
                }
                '^sh(ow)? clock$' { Send-Text $C "*10:00:00.000 UTC Mon Dec 14 2026`r`n$sPrompt" }
                '^sh(ow)? term$' { Send-Text $C "TTYPE=$($C.TermType) NAWS=$($C.Naws) NEWENV=$($C.NewEnv)`r`n$sPrompt" }
                '^sh(ow)? binary$' { Send-Raw $C ([byte[]]@(65, 255, 255, 66, 13, 10)); Send-Text $C $sPrompt }
                '^sh(ow)? ver(sion)?$' {
                    $aLines = @(1..45 | ForEach-Object { "version line $_" })
                    $iAt = 0
                    while ($iAt -lt $aLines.Count) {
                        Send-Text $C ((($aLines[$iAt..([Math]::Min($iAt + 19, $aLines.Count - 1))]) -join "`r`n") + "`r`n")
                        $iAt += 20
                        if ($iAt -lt $aLines.Count) {
                            Send-Text $C " --More-- "
                            if ((Read-Key $C) -lt 0) { throw "closed" }
                            Send-Text $C ("`b" * 10 + " " * 10 + "`b" * 10)
                        }
                    }
                    Send-Text $C $sPrompt
                }
                '^(exit|logout|quit)$' { throw "bye" }
                default { Send-Text $C "% Invalid input detected at '^' marker.`r`n$sPrompt" }
            }
        }
    } catch {
        Write-Host "  end: $_"
    } finally {
        $oTcp.Close()
    }
}

