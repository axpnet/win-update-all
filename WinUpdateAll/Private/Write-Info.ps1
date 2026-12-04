function Write-Info {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [string]$Color = 'DarkGray'
    )
    Write-Ui -Text $Text -Color $Color
}
