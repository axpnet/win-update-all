function Format-WuHResult {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][int]$HResult)
    $hex = '0x{0:X8}' -f $HResult
    $txt = $script:Strings['HResult.' + $hex]
    if ($txt) { "$hex ($txt)" } else { $hex }
}
