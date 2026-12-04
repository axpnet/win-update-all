function Write-Step {
    param(
        [Parameter(Mandatory)][string]$Text,
        [switch]$ToConsole
    )
    Write-Ui -Text "  -> $Text" -Color Gray -ToConsole:$ToConsole
}
