<#
    Script:      TaskbarAlignmentLeft_Detection.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-03
    Description: Detects whether the Windows 11 taskbar of the signed-in user is aligned to the left
                 (TaskbarAl = 0). A missing value means the Windows default, centered.
                 Windows 10 devices are reported as compliant, they have no taskbar alignment.
                 Exit 0 = compliant, exit 1 = remediation required.
#>

# ==============================
# Parameters
# ==============================

$RegPath   = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
$ValueName = "TaskbarAl"
$Expected  = 0          # 0 = left, 1 = center (Windows default)
$MinBuild  = 22000      # Windows 11

# ==============================
# Detection Logic
# ==============================

# Step 1: Only Windows 11 has the taskbar alignment
$Build = [int](Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue).CurrentBuildNumber
if ($Build -lt $MinBuild) {
    Write-Output "Compliant: build $Build is not Windows 11, nothing to do"
    exit 0
}

# Step 2: Read the current value
$Current = (Get-ItemProperty -Path $RegPath -Name $ValueName -ErrorAction SilentlyContinue).$ValueName

# Step 3: Compare with expected value
if ($Current -eq $Expected) {
    Write-Output "Compliant: $ValueName is $Current"
    exit 0
}

if ($null -eq $Current) {
    Write-Output "Not compliant: $ValueName not found (Windows default, centered)"
}
else {
    Write-Output "Not compliant: $ValueName is $Current"
}
exit 1
