function Initialize-TelnetModuleState {
    <#
    .SYNOPSIS
        Initializes the module-wide state of PSSomeTelnetThings: Telnet commands and option names.

    .DESCRIPTION
        Called once by the module loader. Telnet commands (RFC 854) and the options the client
        accepts: the server may echo (ECHO) and suppress go-ahead (SGA); the client agrees to send its
        terminal type (TTYPE, RFC 1091), its window size (NAWS, RFC 1073) and to suppress go-ahead.
        Every other option is refused.

    .OUTPUTS
        None.

    .NOTES
        Author  : Loïc Ade
        Version : 1.0.0
    #>
    $script:TelnetIac = 255
    $script:TelnetCommands = @{ SE = 240; NOP = 241; DM = 242; GA = 249; SB = 250; WILL = 251; WONT = 252; DO = 253; DONT = 254; IAC = 255 }
    $script:TelnetOptionNames = @{
        0 = "BINARY"; 1 = "ECHO"; 3 = "SGA"; 5 = "STATUS"; 6 = "TIMING-MARK"; 24 = "TTYPE"; 31 = "NAWS"
        32 = "TSPEED"; 33 = "LFLOW"; 34 = "LINEMODE"; 35 = "XDISPLOC"; 36 = "ENVIRON"; 39 = "NEW-ENVIRON"
    }
    # Options the server may enable on its side (answer DO), options the client enables (answer WILL)
    $script:TelnetRemoteOptions = @(1, 3)
    $script:TelnetLocalOptions = @(3, 24, 31)
}
