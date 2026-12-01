<#
    Script:      Set-AdmxNamespaceVersion.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.0
    Date:        2026-12-01
    Description: Creates a versioned copy of an ADMX/ADML pair with a new target namespace
                 (for example Google.Policies.Chrome -> Google.Policies.Chrome.v2), so a newer
                 version of an already imported ADMX can be imported into Intune again.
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
    [string]$OutputFolder = ""
)

$PolicyDefinitionsNamespace = "http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions"
$MaxFileSizeBytes           = 1MB
$VersionSuffixPattern       = "\.v\d+$"
$FileVersionSuffixPattern   = "_v\d+$"

# ==== Logic ====
try {
    # Step 1: Check input files
    if (-not (Test-Path -Path $AdmxPath -PathType Leaf)) {
        throw "ADMX file not found: $AdmxPath"
    }
    if (-not (Test-Path -Path $AdmlPath -PathType Leaf)) {
        throw "ADML file not found: $AdmlPath"
    }
    $AdmxFile = Get-Item -Path $AdmxPath
    $AdmlFile = Get-Item -Path $AdmlPath

    # Step 2: Load the ADMX and keep its formatting
    $AdmxXml = New-Object System.Xml.XmlDocument
    $AdmxXml.PreserveWhitespace = $true
    $AdmxXml.Load($AdmxFile.FullName)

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

    # Step 4: Run the Intune pre-checks
    $ComboBoxNodes = $AdmxXml.SelectNodes("//pd:comboBox", $NamespaceManager)
    if ($ComboBoxNodes.Count -gt 0) {
        Write-Warning "The ADMX contains $($ComboBoxNodes.Count) comboBox element(s). Intune does not support comboBox, the import will fail."
    }

    $UsingNodes = $AdmxXml.SelectNodes("/pd:policyDefinitions/pd:policyNamespaces/pd:using", $NamespaceManager)
    foreach ($UsingNode in $UsingNodes) {
        Write-Output "Dependency: $($UsingNode.GetAttribute("namespace")) (prefix $($UsingNode.GetAttribute("prefix"))) must be imported in Intune first"
    }

    # Step 5: Set the new namespace (the prefix stays, it is only used inside the file)
    $TargetNode.SetAttribute("namespace", $NewNamespace)

    # Step 6: Build output folder and file names
    if ([string]::IsNullOrWhiteSpace($OutputFolder)) {
        $OutputFolder = Join-Path -Path $AdmxFile.DirectoryName -ChildPath "v$Version"
    }
    if (-not (Test-Path -Path $OutputFolder)) {
        New-Item -Path $OutputFolder -ItemType Directory -Force | Out-Null
    }
    $OutputFolder = (Resolve-Path -Path $OutputFolder).Path

    $BaseFileName = $AdmxFile.BaseName -replace $FileVersionSuffixPattern, ""
    $NewAdmxPath = Join-Path -Path $OutputFolder -ChildPath "$($BaseFileName)_v$Version.admx"
    $NewAdmlPath = Join-Path -Path $OutputFolder -ChildPath "$($BaseFileName)_v$Version.adml"

    if ($NewAdmxPath -eq $AdmxFile.FullName -or $NewAdmlPath -eq $AdmlFile.FullName) {
        throw "Output would overwrite the input files. Choose another output folder."
    }

    # Step 7: Save the ADMX and copy the ADML (the ADML has no namespace and stays unchanged)
    $AdmxXml.Save($NewAdmxPath)
    Copy-Item -Path $AdmlFile.FullName -Destination $NewAdmlPath -Force

    # Step 8: Check the Intune file size limit
    foreach ($NewFile in @($NewAdmxPath, $NewAdmlPath)) {
        if ((Get-Item -Path $NewFile).Length -gt $MaxFileSizeBytes) {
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
