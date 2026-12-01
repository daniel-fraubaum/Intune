<#
    Script:      Set-AdmxNamespaceVersion.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.2
    Date:        2026-12-01
    Description: Creates a versioned copy of an ADMX/ADML pair with a new target namespace
                 (for example Google.Policies.Chrome -> Google.Policies.Chrome.v2), so a newer
                 version of an already imported ADMX can be imported into Intune again.
                 In the ADMX only the namespace attribute changes. In the ADML the display names
                 of all policies and of the top-level categories get the suffix " (v<Version>)",
                 so the new settings are easy to find in Intune (-KeepDisplayNames turns this off).
                 All other bytes stay as they are (encoding, BOM, line endings, comments, entities).
                 The original files are not changed.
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
    [string]$OutputFolder = "",

    # Copy the ADML unchanged instead of adding " (v<Version>)" to the display names
    [switch]$KeepDisplayNames
)

$PolicyDefinitionsNamespace = "http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions"
$MaxFileSizeBytes           = 1MB
$VersionSuffixPattern       = "\.v\d+$"
$FileVersionSuffixPattern   = "_v\d+$"
$DisplayNameSuffixPattern   = " \(v\d+\)$"
$StringReferencePattern     = "^\$\(string\.(.+)\)$"
$DisplayNameSuffix          = " (v$Version)"

# ==== Functions ====
function Get-ByteTransparentEncoding {
    # UTF-16 files are decoded as UTF-16. Everything else is decoded as Latin1, which maps every byte
    # to one char and back, so all other bytes (UTF-8 text, BOM, line endings) stay exactly as they are.
    param ([byte[]]$Bytes)
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) {
        return New-Object System.Text.UnicodeEncoding($false, $false)
    }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) {
        return New-Object System.Text.UnicodeEncoding($true, $false)
    }
    return [System.Text.Encoding]::GetEncoding(28591)
}

function Read-XmlBytes {
    # Loads XML from bytes, so a changed file can be checked before it is written
    param ([byte[]]$Bytes)
    $Xml = New-Object System.Xml.XmlDocument
    $Stream = New-Object System.IO.MemoryStream(, $Bytes)
    try {
        $Xml.Load($Stream)
    }
    finally {
        $Stream.Dispose()
    }
    return $Xml
}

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

    # Step 2: Load ADMX and ADML (read only, both files are written byte by byte in step 8)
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
    $TargetPrefix = $TargetNode.GetAttribute("prefix")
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

    # Step 5: Replace the namespace in the raw ADMX content (the prefix stays, it is only used inside the file)
    $AdmxBytes = [System.IO.File]::ReadAllBytes($AdmxFile.FullName)
    $AdmxEncoding = Get-ByteTransparentEncoding -Bytes $AdmxBytes
    $AdmxText = $AdmxEncoding.GetString($AdmxBytes)

    $TargetPattern = "(?s)(<policyNamespaces\b.*?<target\b[^>]*?\bnamespace\s*=\s*)([""'])" + [regex]::Escape($OldNamespace) + "\2"
    $TargetRegex = New-Object System.Text.RegularExpressions.Regex($TargetPattern)
    if (-not $TargetRegex.IsMatch($AdmxText)) {
        throw "The namespace attribute $OldNamespace was not found in the <target> node of $($AdmxFile.Name)"
    }
    $NewAdmxBytes = $AdmxEncoding.GetBytes($TargetRegex.Replace($AdmxText, ('${1}${2}' + $NewNamespace + '${2}'), 1))

    $CheckXml = Read-XmlBytes -Bytes $NewAdmxBytes
    $CheckManager = New-Object System.Xml.XmlNamespaceManager($CheckXml.NameTable)
    $CheckManager.AddNamespace("pd", $PolicyDefinitionsNamespace)
    $CheckTarget = $CheckXml.SelectSingleNode("/pd:policyDefinitions/pd:policyNamespaces/pd:target", $CheckManager)
    if ($null -eq $CheckTarget -or $CheckTarget.GetAttribute("namespace") -ne $NewNamespace) {
        throw "The new namespace could not be verified in the updated ADMX. Nothing was written."
    }

    # Step 6: Add the version suffix to the display names in the ADML
    $NewAdmlBytes = $null
    $DisplayNameSummary = "Display names: unchanged (-KeepDisplayNames)"
    if (-not $KeepDisplayNames) {
        # 6a: Collect the string IDs of all policy display names and of the top-level categories.
        # A category is top-level when it has no parentCategory or a parent from another namespace (for example Mozilla:Cat_Mozilla).
        $PolicyStringIds   = New-Object System.Collections.Generic.HashSet[string]
        $CategoryStringIds = New-Object System.Collections.Generic.HashSet[string]
        $RenameAttributes  = New-Object System.Collections.Generic.HashSet[System.Xml.XmlNode]

        foreach ($PolicyNode in $AdmxXml.SelectNodes("/pd:policyDefinitions/pd:policies/pd:policy", $NamespaceManager)) {
            $DisplayNameAttribute = $PolicyNode.GetAttributeNode("displayName")
            if ($null -ne $DisplayNameAttribute -and $DisplayNameAttribute.Value -match $StringReferencePattern) {
                [void]$PolicyStringIds.Add($Matches[1])
                [void]$RenameAttributes.Add($DisplayNameAttribute)
            }
        }

        foreach ($CategoryNode in $AdmxXml.SelectNodes("/pd:policyDefinitions/pd:categories/pd:category", $NamespaceManager)) {
            $IsTopLevel = $true
            $ParentNode = $CategoryNode.SelectSingleNode("pd:parentCategory", $NamespaceManager)
            if ($null -ne $ParentNode) {
                $ParentRef = $ParentNode.GetAttribute("ref")
                $IsTopLevel = ($ParentRef -match "^([^:]+):" -and $Matches[1] -cne $TargetPrefix)
            }
            $DisplayNameAttribute = $CategoryNode.GetAttributeNode("displayName")
            if ($IsTopLevel -and $null -ne $DisplayNameAttribute -and $DisplayNameAttribute.Value -match $StringReferencePattern) {
                [void]$CategoryStringIds.Add($Matches[1])
                [void]$RenameAttributes.Add($DisplayNameAttribute)
            }
        }

        $RenameStringIds = New-Object System.Collections.Generic.HashSet[string]
        $RenameStringIds.UnionWith($PolicyStringIds)
        $RenameStringIds.UnionWith($CategoryStringIds)

        # 6b: Warn when a display name string is also used elsewhere (explainText, item, subcategory, ...)
        $OtherStringIds = New-Object System.Collections.Generic.HashSet[string]
        foreach ($Attribute in $AdmxXml.SelectNodes("//@*")) {
            if (-not $RenameAttributes.Contains($Attribute) -and $Attribute.Value -match $StringReferencePattern) {
                [void]$OtherStringIds.Add($Matches[1])
            }
        }
        foreach ($StringId in $RenameStringIds) {
            if ($OtherStringIds.Contains($StringId)) {
                Write-Warning "String $StringId is a display name and is also used elsewhere in the ADMX (for example as explainText). The suffix$DisplayNameSuffix is added once and shows up there too."
            }
        }

        # 6c: Insert the suffix directly before </string> of the affected IDs, by text only
        $AdmlBytes = [System.IO.File]::ReadAllBytes($AdmlFile.FullName)
        $AdmlEncoding = Get-ByteTransparentEncoding -Bytes $AdmlBytes
        $AdmlText = $AdmlEncoding.GetString($AdmlBytes)

        $StringPattern = "(?s)<string\b[^>]*?\bid\s*=\s*([""'])(?<Id>[^""']*)\1[^>]*?(?<!/)>(?<Content>.*?)</string>"
        $StringRegex = New-Object System.Text.RegularExpressions.Regex($StringPattern)
        $RenamedStringIds = New-Object System.Collections.Generic.HashSet[string]
        $Builder = New-Object System.Text.StringBuilder
        $Position = 0
        foreach ($StringMatch in $StringRegex.Matches($AdmlText)) {
            $StringId = $StringMatch.Groups["Id"].Value
            if (-not $RenameStringIds.Contains($StringId) -or $RenamedStringIds.Contains($StringId)) {
                continue
            }
            $Content = $StringMatch.Groups["Content"]
            $NewContent = ($Content.Value -replace $DisplayNameSuffixPattern, "") + $DisplayNameSuffix
            [void]$Builder.Append($AdmlText, $Position, $Content.Index - $Position)
            [void]$Builder.Append($NewContent)
            $Position = $Content.Index + $Content.Length
            [void]$RenamedStringIds.Add($StringId)
        }
        [void]$Builder.Append($AdmlText, $Position, $AdmlText.Length - $Position)

        foreach ($StringId in $RenameStringIds) {
            if (-not $RenamedStringIds.Contains($StringId)) {
                Write-Warning "String $StringId was not found in $($AdmlFile.Name). Its display name stays unchanged."
            }
        }

        # 6d: Check the result before it is written
        $NewAdmlBytes = $AdmlEncoding.GetBytes($Builder.ToString())
        Read-XmlBytes -Bytes $NewAdmlBytes | Out-Null

        $RenamedPolicyCount = 0
        $RenamedCategoryCount = 0
        foreach ($StringId in $RenamedStringIds) {
            if ($PolicyStringIds.Contains($StringId)) {
                $RenamedPolicyCount++
            }
            else {
                $RenamedCategoryCount++
            }
        }
        $PolicyWord = "policies"
        if ($RenamedPolicyCount -eq 1) {
            $PolicyWord = "policy"
        }
        $CategoryWord = "categories"
        if ($RenamedCategoryCount -eq 1) {
            $CategoryWord = "category"
        }
        $DisplayNameSummary = "Display names: $RenamedPolicyCount $PolicyWord, $RenamedCategoryCount $CategoryWord suffixed with (v$Version)"
    }

    # Step 7: Build output folder and file names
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

    # Step 8: Write the ADMX and the ADML (with -KeepDisplayNames the ADML is copied unchanged)
    [System.IO.File]::WriteAllBytes($NewAdmxPath, $NewAdmxBytes)
    if ($KeepDisplayNames) {
        Copy-Item -LiteralPath $AdmlFile.FullName -Destination $NewAdmlPath -Force -ErrorAction Stop
    }
    else {
        [System.IO.File]::WriteAllBytes($NewAdmlPath, $NewAdmlBytes)
    }

    # Step 9: Check the Intune file size limit
    foreach ($NewFile in @($NewAdmxPath, $NewAdmlPath)) {
        if ((Get-Item -LiteralPath $NewFile -ErrorAction Stop).Length -gt $MaxFileSizeBytes) {
            Write-Warning "$(Split-Path -Path $NewFile -Leaf) is larger than 1 MB. Intune rejects files above 1 MB."
        }
    }

    Write-Output "Namespace changed: $OldNamespace -> $NewNamespace"
    Write-Output $DisplayNameSummary
    Write-Output "ADMX: $NewAdmxPath"
    Write-Output "ADML: $NewAdmlPath"
    exit 0
}
catch {
    Write-Error "Failed to create versioned ADMX: $($_.Exception.Message)"
    exit 1
}
