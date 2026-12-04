function Write-Ok {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [OK] $Text" -ForegroundColor Green
}
