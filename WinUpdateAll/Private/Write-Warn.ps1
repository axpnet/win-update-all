function Write-Warn {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [!]  $Text" -ForegroundColor Yellow
}
