function Write-Ok {
    param([Parameter(Mandatory)][string]$Text)
    Write-Ui -Text "  [OK] $Text" -Color Green
}
