function Write-Warn {
    param(
        [Parameter(Mandatory)][string]$Text,
        [switch]$ToConsole
    )
    Write-Ui -Text "  [!]  $Text" -Color Yellow -ToConsole:$ToConsole
}
