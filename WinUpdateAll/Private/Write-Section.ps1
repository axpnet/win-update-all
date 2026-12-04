function Write-Section {
    param([Parameter(Mandatory)][string]$Title)
    Write-Ui -Text ''
    Write-Ui -Text ('=' * 68) -Color DarkCyan
    Write-Ui -Text "  $Title"   -Color Cyan
    Write-Ui -Text ('=' * 68) -Color DarkCyan
}
