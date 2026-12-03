<#
    Script:      DisableFastStartup_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Detects whether Windows Fast Startup (hybrid shutdown) is turned off.
#>

# ==== Parameters ====
$RegPath       = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power"
$ValueName     = "HiberbootEnabled"
$Expected      = 0
$PolicyRegPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"

# ==== Logic ====
try {
    # Step 1: Warn if the policy "Require use of fast startup" forces Fast Startup on
    $Policy = (Get-ItemProperty -Path $PolicyRegPath -Name $ValueName -ErrorAction SilentlyContinue).$ValueName
    if ($Policy -eq 1) {
        Write-Output "Not compliant: policy 'Require use of fast startup' is enabled and overrides the local setting"
        exit 1
    }

    # Step 2: Read current value
    $Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction Stop).$ValueName

    # Step 3: Compare with expected value
    if ($Current -eq $Expected) {
        Write-Output "Compliant: $ValueName is $Current"
        exit 0
    }
    Write-Output "Not compliant: $ValueName is $Current"
    exit 1
}
catch {
    Write-Output "Not compliant: $ValueName not found"
    exit 1
}
