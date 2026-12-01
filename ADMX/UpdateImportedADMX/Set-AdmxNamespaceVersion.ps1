<#
    Script:      Set-AdmxNamespaceVersion.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.1
    Date:        2026-12-01
    Description: Creates a versioned copy of an ADMX/ADML pair with a new target namespace
                 (for example Google.Policies.Chrome -> Google.Policies.Chrome.v2), so a newer
                 version of an already imported ADMX can be imported into Intune again.
                 Only the namespace attribute changes, all other bytes of the ADMX stay as they are
                 (encoding, BOM, line endings, comments). The original files are not changed.
#>

# ==== Parameters ====
param (
    # Path to the new ADMX file from the vendor
    [Parameter(Mandatory = $true)]
    [string]$AdmxPath,

    # Path to the matching en-US ADML file
    [Parameter(Mandatory = $true)]
    [string]$AdmlPath,

    # Version number for the namespace suffix (.v2, .v3, ...)
    [Parameter(Mandatory = $true)]
    [ValidateRange(2, 999)]
    [int]$Version,

    # Output folder for the versioned files. Default: subfolder "v<Version>" next to the ADMX file
    [string]$OutputFolder = ""
)

$PolicyDefinitionsNamespace = "http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions"
$MaxFileSizeBytes           = 1MB
$VersionSuffixPattern       = "\.v\d+$"
$FileVersionSuffixPattern   = "_v\d+$"

# ==== Logic ====
try {
    # Step 1: Check input files (LiteralPath, so [ ] in paths are not treated as wildcards)
    if (-not (Test-Path -LiteralPath $AdmxPath -PathType Leaf)) {
        throw "ADMX file not found: $AdmxPath"
    }
    if (-not (Test-Path -LiteralPath $AdmlPath -PathType Leaf)) {
        throw "ADML file not found: $AdmlPath"
    }
    $AdmxFile = Get-Item -LiteralPath $AdmxPath -ErrorAction Stop
    $AdmlFile = Get-Item -LiteralPath $AdmlPath -ErrorAction Stop

    # Step 2: Load ADMX and ADML (read only, the ADMX is written byte by byte in step 6)
    $AdmxXml = New-Object System.Xml.XmlDocument
    $AdmxXml.Load($AdmxFile.FullName)
    $AdmlXml = New-Object System.Xml.XmlDocument
    $AdmlXml.Load($AdmlFile.FullName)

    $NamespaceManager = New-Object System.Xml.XmlNamespaceManager($AdmxXml.NameTable)
    $NamespaceManager.AddNamespace("pd", $PolicyDefinitionsNamespace)

    # Step 3: Read the target namespace
    $TargetNode = $AdmxXml.SelectSingleNode("/pd:policyDefinitions/pd:policyNamespaces/pd:target", $NamespaceManager)
    if ($null -eq $TargetNode) {
        throw "No <target> node found in policyNamespaces of $($AdmxFile.Name)"
    }
    $OldNamespace = $TargetNode.GetAttribute("namespace")
    $BaseNamespace = $OldNamespace -replace $VersionSuffixPattern, ""
    $NewNamespace = "$BaseNamespace.v$Version"
    if ($NewNamespace -eq $OldNamespace) {
        throw "The ADMX already uses the namespace $OldNamespace. Choose another version number."
    }

    # Step 4: Run the Intune pre-checks (comboBox is a presentation element, so check the ADML too)
    $ComboBoxCount = $AdmxXml.SelectNodes("//*[local-name()='comboBox']").Count + $AdmlXml.SelectNodes("//*[local-name()='comboBox']").Count
    if ($ComboBoxCount -gt 0) {
        Write-Warning "The ADMX/ADML contains $ComboBoxCount comboBox element(s). Intune does not support comboBox, the import will fail."
    }

    $UsingNodes = $AdmxXml.SelectNodes("/pd:policyDefinitions/pd:policyNamespaces/pd:using", $NamespaceManager)
    foreach ($UsingNode in $UsingNodes) {
        Write-Output "Dependency: $($UsingNode.GetAttribute("namespace")) (prefix $($UsingNode.GetAttribute("prefix"))) must be imported in Intune first"
    }

    # Step 5: Replace the namespace in the raw file content (the prefix stays, it is only used inside the file)
    # UTF-16 files are decoded as UTF-16. Everything else is decoded as Latin1, which maps every byte
    # to one char and back, so all other bytes (UTF-8 text, BOM, line endings) stay exactly as they are.
    $AdmxBytes = [System.IO.File]::ReadAllBytes($AdmxFile.FullName)
    if ($AdmxBytes.Length -ge 2 -and $AdmxBytes[0] -eq 0xFF -and $AdmxBytes[1] -eq 0xFE) {
        $FileEncoding = New-Object System.Text.UnicodeEncoding($false, $false)
    }
    elseif ($AdmxBytes.Length -ge 2 -and $AdmxBytes[0] -eq 0xFE -and $AdmxBytes[1] -eq 0xFF) {
        $FileEncoding = New-Object System.Text.UnicodeEncoding($true, $false)
    }
    else {
        $FileEncoding = [System.Text.Encoding]::GetEncoding(28591)
    }
    $AdmxText = $FileEncoding.GetString($AdmxBytes)

    $TargetPattern = "(?s)(<policyNamespaces\b.*?<target\b[^>]*?\bnamespace\s*=\s*)([""'])" + [regex]::Escape($OldNamespace) + "\2"
    $TargetRegex = New-Object System.Text.RegularExpressions.Regex($TargetPattern)
    if (-not $TargetRegex.IsMatch($AdmxText)) {
        throw "The namespace attribute $OldNamespace was not found in the <target> node of $($AdmxFile.Name)"
    }
    $NewAdmxText = $TargetRegex.Replace($AdmxText, ('${1}${2}' + $NewNamespace + '${2}'), 1)
    $NewAdmxBytes = $FileEncoding.GetBytes($NewAdmxText)

    # Check the result before it is written
    $CheckXml = New-Object System.Xml.XmlDocument
    $CheckStream = New-Object System.IO.MemoryStream(, $NewAdmxBytes)
    try {
        $CheckXml.Load($CheckStream)
    }
    finally {
        $CheckStream.Dispose()
    }
    $CheckManager = New-Object System.Xml.XmlNamespaceManager($CheckXml.NameTable)
    $CheckManager.AddNamespace("pd", $PolicyDefinitionsNamespace)
    $CheckTarget = $CheckXml.SelectSingleNode("/pd:policyDefinitions/pd:policyNamespaces/pd:target", $CheckManager)
    if ($null -eq $CheckTarget -or $CheckTarget.GetAttribute("namespace") -ne $NewNamespace) {
        throw "The new namespace could not be verified in the updated ADMX. Nothing was written."
    }

    # Step 6: Build output folder and file names
    if ([string]::IsNullOrWhiteSpace($OutputFolder)) {
        $OutputFolder = Join-Path -Path $AdmxFile.DirectoryName -ChildPath "v$Version"
    }
    if (-not (Test-Path -LiteralPath $OutputFolder)) {
        New-Item -Path $OutputFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    $OutputFolder = (Resolve-Path -LiteralPath $OutputFolder -ErrorAction Stop).ProviderPath

    $BaseFileName = $AdmxFile.BaseName -replace $FileVersionSuffixPattern, ""
    $NewAdmxPath = Join-Path -Path $OutputFolder -ChildPath "$($BaseFileName)_v$Version.admx"
    $NewAdmlPath = Join-Path -Path $OutputFolder -ChildPath "$($BaseFileName)_v$Version.adml"

    if ($NewAdmxPath -eq $AdmxFile.FullName -or $NewAdmlPath -eq $AdmlFile.FullName) {
        throw "Output would overwrite the input files. Choose another output folder."
    }

    # Step 7: Write the ADMX and copy the ADML (the ADML has no namespace and stays unchanged)
    [System.IO.File]::WriteAllBytes($NewAdmxPath, $NewAdmxBytes)
    Copy-Item -LiteralPath $AdmlFile.FullName -Destination $NewAdmlPath -Force -ErrorAction Stop

    # Step 8: Check the Intune file size limit
    foreach ($NewFile in @($NewAdmxPath, $NewAdmlPath)) {
        if ((Get-Item -LiteralPath $NewFile -ErrorAction Stop).Length -gt $MaxFileSizeBytes) {
            Write-Warning "$(Split-Path -Path $NewFile -Leaf) is larger than 1 MB. Intune rejects files above 1 MB."
        }
    }

    Write-Output "Namespace changed: $OldNamespace -> $NewNamespace"
    Write-Output "ADMX: $NewAdmxPath"
    Write-Output "ADML: $NewAdmlPath"
    exit 0
}
catch {
    Write-Error "Failed to create versioned ADMX: $($_.Exception.Message)"
    exit 1
}
