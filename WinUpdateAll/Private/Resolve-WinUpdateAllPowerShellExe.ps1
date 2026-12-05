function Resolve-WinUpdateAllPowerShellExe {
    <#
        Executable for the desktop shortcut and the scheduled task.
        '5.1' is the Windows PowerShell that ships with Windows; '7' is
        pwsh.exe, taken from PATH when present and from the standard
        install folder otherwise. '7' with neither stops with a localized
        error before anything is created.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][ValidateSet('5.1', '7')][string]$PowerShell
    )
    if ($PowerShell -eq '5.1') {
        return (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
    }
    $cmd = Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue |
           Select-Object -First 1
    if ($cmd -and $cmd.Source) { return [string]$cmd.Source }
    $standard = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (Test-Path -LiteralPath $standard) { return $standard }
    throw $script:Strings['Pwsh.NotFound']
}
