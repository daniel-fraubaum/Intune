<#
    Script:      RemoveWMPLegacy_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Disables the Windows optional feature for Windows Media Player Legacy without forcing a restart.
#>

# ==== Parameters ====
$FeatureName = "WindowsMediaPlayer"

# ==== Logic ====
try {
    # Step 1: Read current feature state
    $Feature = Get-WindowsOptionalFeature -Online -ErrorAction Stop |
        Where-Object { $_.FeatureName -eq $FeatureName }

    if ($null -eq $Feature) {
        Write-Output "Nothing to do: $FeatureName not present"
        exit 0
    }

    $State = $Feature.State.ToString()
    if ($State -ne "Enabled" -and $State -ne "EnablePending") {
        Write-Output "Nothing to do: $FeatureName is already $State"
        exit 0
    }

    # Step 2: Disable feature without restart
    $Result = Disable-WindowsOptionalFeature -Online -FeatureName $FeatureName -NoRestart -ErrorAction Stop

    # Step 3: Report result
    if ($Result.RestartNeeded) {
        Write-Output "Remediated: $FeatureName disabled, restart required to complete"
    }
    else {
        Write-Output "Remediated: $FeatureName disabled"
    }
    exit 0
}
catch {
    Write-Error "Failed to disable ${FeatureName}: $($_.Exception.Message)"
    exit 1
}
