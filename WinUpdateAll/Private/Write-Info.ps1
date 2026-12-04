function Write-Info {
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [string]$Color = 'DarkGray',
        [switch]$ToConsole
    )
    Write-Ui -Text $Text -Color $Color -ToConsole:$ToConsole
}
