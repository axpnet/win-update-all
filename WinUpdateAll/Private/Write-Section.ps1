function Write-Section {
    param([Parameter(Mandatory)][string]$Title)
    Write-Host ''
    Write-Host ('=' * 68) -ForegroundColor DarkCyan
    Write-Host "  $Title"   -ForegroundColor Cyan
    Write-Host ('=' * 68) -ForegroundColor DarkCyan
}
