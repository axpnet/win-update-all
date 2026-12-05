function Initialize-WinUpdateAllUi {
    <#
        Prepares the console for the run: UTF-8 output, localized window
        title and a wider window for the winget table (~160 columns).

        Under Windows Terminal (the default on Windows 11) these APIs have no
        useful effect and MaxPhysicalWindowSize can return 0: the resize is
        only attempted in the classic console.

        $script:UiReport records what actually happened so -SelfTest can show
        it: the resize cannot be judged from the on-screen text alone.

        The resize runs only with -ResizeConsole: the run owns its window
        (the desktop shortcut passes -ClearScreen). In an integrated
        terminal that does not honour the resize, forcing a ~165-column
        buffer made every later line start near column 160.
    #>
    [CmdletBinding()]
    param(
        [switch]$ResizeConsole
    )
    try {
        [Console]::OutputEncoding = [Text.Encoding]::UTF8
        $OutputEncoding = [Text.Encoding]::UTF8
    }
    catch { }
    try { $Host.UI.RawUI.WindowTitle = $script:Strings['Ui.Title'] } catch { }

    $script:UiReport = $script:Strings['Ui.NotEvaluated']
    if ($env:WT_SESSION) {
        $script:UiReport = $script:Strings['Ui.WtSkipped']
        return
    }

    # Every step has its own guard: what matters is the WIDTH, for the winget
    # table. The height is a bonus and must not take the width down with it
    # if it is refused.
    #
    # MaxPhysicalWindowSize is the theoretical screen maximum and ignores the
    # real window: inside a terminal panel it can overestimate the height, so
    # assigning WindowSize.Height gets refused and the whole block is skipped,
    # width included, silently. The good limit is MaxWindowSize, which takes
    # the current buffer and the screen into account; take the minimum of the
    # two for safety.
    $steps = New-Object System.Collections.ArrayList
    try {
        $ui  = Get-WinUpdateAllRawUi
        $w0  = $ui.WindowSize
        $b0  = $ui.BufferSize
        $cap  = $ui.MaxWindowSize
        $phys = $ui.MaxPhysicalWindowSize

        if (-not $ResizeConsole) {
            [void]$steps.Add($script:Strings['Ui.Step.ResizeSkipped'])
        }
        else {
        $wantW = 165
        $wantH = 45

        try {
            $buf = $ui.BufferSize
            if ($buf.Width -lt $wantW) {
                $buf.Width = $wantW
                $ui.BufferSize = $buf
                [void]$steps.Add($script:Strings['Ui.Step.BufferWidened'])
            }
            else {
                [void]$steps.Add($script:Strings['Ui.Step.BufferAlreadyWide'])
            }
        }
        catch {
            [void]$steps.Add($script:Strings['Ui.Step.BufferFailed'] -f $_.Exception.GetType().Name)
        }

        $tw   = [Math]::Min($wantW, [Math]::Min($cap.Width,  $phys.Width))
        $th   = [Math]::Min($wantH, [Math]::Min($cap.Height, $phys.Height))

        if ($tw -gt 0 -and $th -gt 0) {
            try {
                $win = $ui.WindowSize; $win.Width = $tw; $win.Height = $th
                $ui.WindowSize = $win
                [void]$steps.Add($script:Strings['Ui.Step.WindowResized'])
            }
            catch {
                try {
                    $win = $ui.WindowSize; $win.Width = $tw
                    $ui.WindowSize = $win
                    [void]$steps.Add($script:Strings['Ui.Step.WidthOnly'])
                }
                catch { [void]$steps.Add($script:Strings['Ui.Step.WindowFailed']) }
            }
        }
        else {
            [void]$steps.Add($script:Strings['Ui.Step.LimitsUnusable'])
        }

        try {
            $buf = $ui.BufferSize; $buf.Height = 9999
            $ui.BufferSize = $buf
            [void]$steps.Add($script:Strings['Ui.Step.Scrollback'])
        }
        catch { }

        # The window can come out narrower than the 165 columns asked for
        # (a smaller screen, a remote session). A buffer wider than the
        # window gives a horizontal scroll bar, and conhost may leave the
        # view shifted, so every line loses its first characters: fit the
        # buffer to the window it really got and bring the view to column 0.
        try {
            $win = $ui.WindowSize
            $buf = $ui.BufferSize
            if ($win.Width -gt 0 -and $buf.Width -gt $win.Width) {
                $buf.Width = $win.Width
                $ui.BufferSize = $buf
            }
        }
        catch { }
        try {
            $pos = $ui.WindowPosition
            if ($pos.X -ne 0) {
                $pos.X = 0
                $ui.WindowPosition = $pos
            }
        }
        catch { }
        }

        $script:UiReport = $script:Strings['Ui.ClassicReport'] -f
            $cap.Width, $cap.Height, $phys.Width, $phys.Height,
            $w0.Width, $w0.Height, $ui.WindowSize.Width, $ui.WindowSize.Height,
            $b0.Width, $b0.Height, $ui.BufferSize.Width, $ui.BufferSize.Height,
            ($steps -join '; ')
    }
    catch {
        $script:UiReport = $script:Strings['Ui.ClassicFailed'] -f $_.Exception.Message
    }
}
