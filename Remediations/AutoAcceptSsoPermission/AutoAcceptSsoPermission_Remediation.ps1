<#
    Script:      AutoAcceptSsoPermission_Remediation.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Sets the policy AutoAcceptSsoPermission to 1, so Windows accepts the EEA single sign-on
                 prompt ("Continue to sign in?") automatically for Entra ID accounts.
                 Honored by Windows 11 24H2/25H2 with the July 2026 update (KB5101650) or later.
#>

# ==============================
# Parameters
# ==============================

$RegPath   = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AAD"
$ValueName = "AutoAcceptSsoPermission"
$Value     = 1

# ==============================
# Remediation Logic
# ==============================

try {
    # Step 1: Create the policy key if needed
    if (-not (Test-Path -Path $RegPath)) {
        New-Item -Path $RegPath -Force -ErrorAction Stop | Out-Null
    }

    # Step 2: Set the value
    New-ItemProperty -Path $RegPath -Name $ValueName -Value $Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null

    # Step 3: Verify
    $Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction Stop).$ValueName
    if ($Current -ne $Value) {
        Write-Error "Remediation failed: $ValueName is $Current after the update"
        exit 1
    }

    Write-Output "Remediation applied: $ValueName set to $Value"
    exit 0
}
catch {
    Write-Error "Remediation failed: $($_.Exception.Message)"
    exit 1
}
