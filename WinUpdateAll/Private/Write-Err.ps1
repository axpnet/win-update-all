function Write-Err {
    param([Parameter(Mandatory)][string]$Text)
    Write-Host "  [X]  $Text" -ForegroundColor Red
}
