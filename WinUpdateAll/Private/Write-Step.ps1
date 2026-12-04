function Write-Step {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  -> $Text" -ForegroundColor Gray
}
