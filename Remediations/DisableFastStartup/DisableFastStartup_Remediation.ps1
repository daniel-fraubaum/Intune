<#
    Script:      DisableFastStartup_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Turns off Windows Fast Startup (hybrid shutdown), so a shutdown is a full shutdown.
#>

# ==== Parameters ====
$RegPath   = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power"
$ValueName = "HiberbootEnabled"
$Value     = 0

# ==== Logic ====
try {
    # Step 1: Ensure registry path exists
    if (-not (Test-Path -Path $RegPath)) {
        New-Item -Path $RegPath -Force | Out-Null
    }

    # Step 2: Set value
    Set-ItemProperty -Path $RegPath -Name $ValueName -Value $Value -Type DWord -Force

    Write-Output "Remediated: $ValueName set to $Value"
    exit 0
}
catch {
    Write-Error "Failed to set ${ValueName}: $($_.Exception.Message)"
    exit 1
}
