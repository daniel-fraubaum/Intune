<#
    Script:      AutoAcceptSsoPermission_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Detects whether the policy AutoAcceptSsoPermission is set to 1, so Windows accepts the
                 EEA single sign-on prompt ("Continue to sign in?") automatically for Entra ID accounts.
                 Reports when the Windows build is too old to honor the value
                 (needs Windows 11 24H2/25H2 with the July 2026 update, build 26100.8875 / 26200.8875).
                 Exit 0 = compliant, exit 1 = remediation required.
#>

# ==============================
# Parameters
# ==============================

$RegPath   = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AAD"
$ValueName = "AutoAcceptSsoPermission"
$Expected  = 1

# Minimum update revision (UBR) per build that honors the value (July 2026 update, KB5101650)
$MinUbr = @{
    "26100" = 8875
    "26200" = 8875
}

# ==============================
# Detection Logic
# ==============================

# Step 1: Check whether this Windows build honors the value
$CurrentVersion = Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
$Build          = "$($CurrentVersion.CurrentBuildNumber)"
$Ubr            = [int]$CurrentVersion.UBR
$BuildInfo      = "$Build.$Ubr"
$BuildNote      = ""

if ([int]$Build -lt 26100) {
    $BuildNote = " (build $BuildInfo does not support the setting, Windows ignores it)"
}
elseif ($MinUbr.ContainsKey($Build) -and $Ubr -lt $MinUbr[$Build]) {
    $BuildNote = " (build $BuildInfo is older than $Build.$($MinUbr[$Build]), Windows ignores the value until the July 2026 update or later is installed)"
}

# Step 2: Read the policy value
$Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction SilentlyContinue).$ValueName

# Step 3: Compare with expected value
if ($Current -eq $Expected) {
    Write-Output "Compliant: $ValueName is $Current$BuildNote"
    exit 0
}

if ($null -eq $Current) {
    Write-Output "Not compliant: $ValueName not found$BuildNote"
}
else {
    Write-Output "Not compliant: $ValueName is $Current$BuildNote"
}
exit 1
