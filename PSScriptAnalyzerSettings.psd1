@{
    # Errors and warnings fail the build; informational rules do not.
    Severity = @('Error', 'Warning')

    ExcludeRules = @(
        # The module is a console UI: colored Write-Host output is the product.
        'PSAvoidUsingWriteHost'
        # Best-effort steps (encoding probes, transcripts, EULA acceptance,
        # optional COM calls) intentionally swallow errors, as in the reference.
        'PSAvoidUsingEmptyCatchBlock'
    )
}
