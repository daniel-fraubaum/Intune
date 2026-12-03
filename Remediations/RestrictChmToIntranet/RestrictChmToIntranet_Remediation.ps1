<#
    Script:      RestrictChmToIntranet_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Limits HTML Help (.chm) files to the Local Machine and Local intranet zones (ItssRestrictions\MaxAllowedZone).
#>

# ==== Parameters ====
$RegPaths  = @(
    "HKLM:\SOFTWARE\Microsoft\HTMLHelp\1.x\ItssRestrictions",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\HTMLHelp\1.x\ItssRestrictions"
)
$ValueName = "MaxAllowedZone"
$Value     = 1

# ==== Logic ====
try {
    foreach ($RegPath in $RegPaths) {
        # Step 1: Ensure registry path exists
        if (-not (Test-Path -Path $RegPath)) {
            New-Item -Path $RegPath -Force | Out-Null
        }

        # Step 2: Set value
        Set-ItemProperty -Path $RegPath -Name $ValueName -Value $Value -Type DWord -Force
    }

    Write-Output "Remediated: $ValueName set to $Value in all registry views"
    exit 0
}
catch {
    Write-Error "Failed to set ${ValueName}: $($_.Exception.Message)"
    exit 1
}
