<#
    Script:      RestrictChmToIntranet_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Detects whether HTML Help (.chm) files are limited to the Local Machine and Local intranet zones (ItssRestrictions\MaxAllowedZone).
#>

# ==== Parameters ====
$RegPaths  = @(
    "HKLM:\SOFTWARE\Microsoft\HTMLHelp\1.x\ItssRestrictions",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\HTMLHelp\1.x\ItssRestrictions"
)
$ValueName = "MaxAllowedZone"
$Expected  = 1

# ==== Logic ====
$NonCompliant = @()

foreach ($RegPath in $RegPaths) {
    # Step 1: Read current value
    $Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction SilentlyContinue).$ValueName

    # Step 2: Compare with expected value
    if ($null -eq $Current) {
        $NonCompliant += "$RegPath ($ValueName not found)"
    }
    elseif ($Current -ne $Expected) {
        $NonCompliant += "$RegPath ($ValueName is $Current)"
    }
}

# Step 3: Report result
if ($NonCompliant.Count -eq 0) {
    Write-Output "Compliant: $ValueName is $Expected in all registry views"
    exit 0
}

Write-Output "Not compliant: $($NonCompliant -join '; ')"
exit 1
