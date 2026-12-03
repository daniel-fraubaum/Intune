<#
    Script:      RemoveWMPLegacy_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Detects whether the Windows optional feature for Windows Media Player Legacy is enabled.
#>

# ==== Parameters ====
$FeatureName = "WindowsMediaPlayer"

# ==== Logic ====
try {
    # Step 1: Read all optional features (language independent, no error if the feature is missing)
    $Feature = Get-WindowsOptionalFeature -Online -ErrorAction Stop |
        Where-Object { $_.FeatureName -eq $FeatureName }

    # Step 2: Feature not present on this build
    if ($null -eq $Feature) {
        Write-Output "Compliant: $FeatureName not present"
        exit 0
    }

    # Step 3: Evaluate feature state
    $State = $Feature.State.ToString()
    if ($State -eq "Enabled" -or $State -eq "EnablePending") {
        Write-Output "Not compliant: $FeatureName is $State"
        exit 1
    }

    # Step 4: Disabled, DisablePending (waiting for reboot) or DisabledWithPayloadRemoved
    Write-Output "Compliant: $FeatureName is $State"
    exit 0
}
catch {
    Write-Error "Failed to query ${FeatureName}: $($_.Exception.Message)"
    exit 1
}
