<#
    Script:      NetConfigOperators_Cleanup_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.1
    Date:        2026-12-03
    Description: Detects markers of the NetConfigOperators Grant remediation that are older than
                 the allowed age. An old marker means the Grant remediation no longer runs for that
                 user on this device. Assign to all Windows devices. Runs as SYSTEM.
#>

# ==== Parameters ====
# Must match the values in all NetConfigOperators scripts
$CompanyName      = "CompanyName"
$MarkerPath       = "HKLM:\SOFTWARE\$CompanyName\NetConfigOperators"
$MaxMarkerAgeDays = 14

# ==== Logic ====
try {
    # Step 1: No marker key means nothing to clean up
    if (-not (Test-Path -Path $MarkerPath)) {
        Write-Output "Compliant: no markers"
        exit 0
    }

    # Step 2: Find markers older than the allowed age
    $Key      = Get-Item -Path $MarkerPath -ErrorAction Stop
    $Cutoff   = (Get-Date).ToUniversalTime().AddDays(-$MaxMarkerAgeDays)
    $Outdated = foreach ($Sid in $Key.GetValueNames()) {
        $Value = [string]$Key.GetValue($Sid)
        try {
            $LastSeen = [datetime]::Parse($Value, $null, [System.Globalization.DateTimeStyles]::RoundtripKind)
        }
        catch {
            $LastSeen = [datetime]::MinValue
        }
        if ($LastSeen -lt $Cutoff) { $Sid }
    }

    # Step 3: Report the result
    if (@($Outdated).Count -gt 0) {
        Write-Output "Not compliant: $(@($Outdated).Count) marker(s) older than $MaxMarkerAgeDays days: $($Outdated -join ', ')"
        exit 1
    }
    Write-Output "Compliant: $(@($Key.GetValueNames()).Count) marker(s), none older than $MaxMarkerAgeDays days"
    exit 0
}
catch {
    Write-Output "Not compliant: detection failed: $($_.Exception.Message)"
    exit 1
}
