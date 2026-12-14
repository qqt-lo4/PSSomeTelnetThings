@{
    # Module manifest for PSSomeTelnetThings

    # Script module associated with this manifest
    RootModule        = 'PSSomeTelnetThings.psm1'

    # Version number of this module
    ModuleVersion     = '1.0.0'

    # ID used to uniquely identify this module
    GUID              = 'f0e4d807-0515-487d-8507-ea3a8fad86b9'

    # Author of this module
    Author            = 'Loïc Ade'

    # Description of the functionality provided by this module
    Description       = 'Telnet client in PowerShell for network equipment: option negotiation, automatic login, interactive shell with prompt detection and pager answers (PSSomeShellThings).'

    # Minimum version of PowerShell required by this module
    PowerShellVersion = '5.1'

    # Modules that must be imported before this module
    RequiredModules   = @()

    # Functions to export from this module
    FunctionsToExport = '*'

    # Cmdlets to export from this module
    CmdletsToExport   = @()

    # Variables to export from this module
    VariablesToExport  = @()

    # Aliases to export from this module
    AliasesToExport    = @()

    # Private data to pass to the module specified in RootModule
    PrivateData       = @{
        PSData = @{
            Tags       = @('Telnet', 'Network', 'Shell', 'Expect')
            ProjectUri = ''
        }
    }
}
