function Write-Warn {
    param([Parameter(Mandatory)][string]$Text)
    Write-Ui -Text "  [!]  $Text" -Color Yellow
}
