# The Telnet client relies on PSSomeShellThings (sibling module folder or PSModulePath)
if (-not (Get-Command New-ShellState -ErrorAction SilentlyContinue)) {
    $sShellModule = Join-Path (Split-Path $PSScriptRoot) 'PSSomeShellThings\PSSomeShellThings.psd1'
    if (Test-Path $sShellModule) { Import-Module $sShellModule -Global -ErrorAction Stop }
    else { Import-Module PSSomeShellThings -Global -ErrorAction Stop }
}

# Load all .ps1 functions from the functions directory and its subdirectories (not the tests)
foreach ($Script in (Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions') -Filter '*.ps1' -File -Recurse -FollowSymlink)) {
    try {
        . $Script.FullName
    } catch {
        Write-Error "Failed to load $($Script.FullName): $_"
    }
}

# Module-wide state: Telnet commands and options
Initialize-TelnetModuleState