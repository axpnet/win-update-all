function Write-Err {
    param([Parameter(Mandatory)][string]$Text)
    Write-Ui -Text "  [X]  $Text" -Color Red
}
