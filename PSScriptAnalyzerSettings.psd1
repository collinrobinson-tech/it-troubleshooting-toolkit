@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # Reports are written to the console for technicians running the scripts interactively.
        'PSAvoidUsingWriteHost'
    )
}
