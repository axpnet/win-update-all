function Write-Step {
    param([Parameter(Mandatory)][string]$Text)
    Write-Ui -Text "  -> $Text" -Color Gray
}
