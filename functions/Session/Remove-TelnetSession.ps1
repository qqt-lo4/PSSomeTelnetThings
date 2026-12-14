function Remove-TelnetSession {
    <#
    .SYNOPSIS
        Closes a Telnet session.

    .PARAMETER Session
        Telnet session (New-TelnetSession).

    .EXAMPLE
        Remove-TelnetSession $t

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    [CmdletBinding()]
    Param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [object]$Session
    )
    process {
        if ($Session.PSObject.TypeNames -notcontains "PSSomeTelnetThings.Session") { throw "A Telnet session made by New-TelnetSession is expected." }
        Close-Shell $Session
    }
}
