<#
    Script:      Set-AdmxNamespaceVersion.Tests.ps1
    Author:      Daniel Fraubaum
    Blog:        https://headsinthecloud.blog
    Version:     1.1
    Date:        2026-12-01
    Description: Pester 5 tests for Set-AdmxNamespaceVersion.ps1.
                 The script runs as a child process (pwsh -NoProfile -File), so exit codes and
                 WARNING lines can be checked. All output goes to $TestDrive.
                 The Mozilla tests download the Firefox templates from GitHub and are skipped
                 when the download fails (no internet connection).
    Usage:       Invoke-Pester -Path .\Tests -Output Detailed
#>

#Requires -Modules @{ ModuleName = "Pester"; ModuleVersion = "5.0.0" }

BeforeAll {
    # ==== Paths ====
    $ToolFolder   = Split-Path -Path $PSScriptRoot -Parent
    $ScriptPath   = Join-Path -Path $ToolFolder -ChildPath "Set-AdmxNamespaceVersion.ps1"
    $ExamplesPath = Join-Path -Path $ToolFolder -ChildPath "Examples"
    $PwshPath     = (Get-Command -Name "pwsh" -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source

    $PolicyDefinitionsNamespace = "http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions"

    # The WARNING prefix is localized (for example "WARNUNG:" on a German Windows),
    # so read it from the same pwsh that runs the script
    $WarningProbe  = & $PwshPath -NoProfile -NonInteractive -Command "Write-Warning 'PesterProbe'" *>&1 |
        ForEach-Object { "$_" } |
        Where-Object { $_ -like "*PesterProbe" } |
        Select-Object -First 1
    $WarningPrefix = $WarningProbe -replace "PesterProbe$", ""

    # ==== Helper functions ====
    function Invoke-AdmxScript {
        # Runs the script in a child process and returns exit code, all lines and the WARNING lines
        param (
            [string[]]$Arguments,
            [string]$Executable = $PwshPath
        )
        $ExtraArguments = @()
        if ($Executable -like "*powershell.exe") {
            $ExtraArguments = @("-ExecutionPolicy", "Bypass")
        }
        $Output = & $Executable -NoProfile -NonInteractive @ExtraArguments -File $ScriptPath @Arguments *>&1
        $ExitCode = $LASTEXITCODE
        $Lines = @($Output | ForEach-Object { "$_" -replace "\x1b\[[0-9;]*m", "" })
        [pscustomobject]@{
            ExitCode = $ExitCode
            Lines    = $Lines
            Text     = $Lines -join [Environment]::NewLine
            Warnings = @($Lines | Where-Object { $_.StartsWith($WarningPrefix) })
        }
    }

    function Get-AdmxInfo {
        # Reads target namespace, prefix and policy count of an ADMX
        param ([string]$Path)
        $Xml = New-Object System.Xml.XmlDocument
        $Xml.Load($Path)
        $NamespaceManager = New-Object System.Xml.XmlNamespaceManager($Xml.NameTable)
        $NamespaceManager.AddNamespace("pd", $PolicyDefinitionsNamespace)
        $Target = $Xml.SelectSingleNode("/pd:policyDefinitions/pd:policyNamespaces/pd:target", $NamespaceManager)
        [pscustomobject]@{
            Namespace   = $Target.GetAttribute("namespace")
            Prefix      = $Target.GetAttribute("prefix")
            PolicyCount = $Xml.SelectNodes("/pd:policyDefinitions/pd:policies/pd:policy", $NamespaceManager).Count
        }
    }

    function Get-DisplayNameStringIds {
        # Independent of the script: string IDs of all policy display names and of the top-level categories.
        # A category is top-level without parentCategory or with a parent from another namespace (prefix:name).
        param ([string]$Path)
        $Xml = New-Object System.Xml.XmlDocument
        $Xml.Load($Path)
        $NamespaceManager = New-Object System.Xml.XmlNamespaceManager($Xml.NameTable)
        $NamespaceManager.AddNamespace("pd", $PolicyDefinitionsNamespace)
        $Prefix = $Xml.SelectSingleNode("/pd:policyDefinitions/pd:policyNamespaces/pd:target", $NamespaceManager).GetAttribute("prefix")

        $PolicyIds = New-Object System.Collections.Generic.HashSet[string]
        foreach ($Policy in $Xml.SelectNodes("/pd:policyDefinitions/pd:policies/pd:policy", $NamespaceManager)) {
            if ($Policy.GetAttribute("displayName") -match "^\$\(string\.(.+)\)$") {
                [void]$PolicyIds.Add($Matches[1])
            }
        }

        $CategoryIds = New-Object System.Collections.Generic.HashSet[string]
        foreach ($Category in $Xml.SelectNodes("/pd:policyDefinitions/pd:categories/pd:category", $NamespaceManager)) {
            $Parent = $Category.SelectSingleNode("pd:parentCategory", $NamespaceManager)
            $IsTopLevel = ($null -eq $Parent) -or (($Parent.GetAttribute("ref") -split ":", 2).Count -eq 2 -and ($Parent.GetAttribute("ref") -split ":", 2)[0] -cne $Prefix)
            if ($IsTopLevel -and $Category.GetAttribute("displayName") -match "^\$\(string\.(.+)\)$") {
                [void]$CategoryIds.Add($Matches[1])
            }
        }

        $AllIds = New-Object System.Collections.Generic.HashSet[string]
        $AllIds.UnionWith($PolicyIds)
        $AllIds.UnionWith($CategoryIds)
        [pscustomobject]@{
            Policy   = $PolicyIds
            Category = $CategoryIds
            All      = $AllIds
        }
    }

    function Get-AdmlStrings {
        # Returns all strings of an ADML as a case-sensitive dictionary (ID -> text)
        param ([string]$Path)
        $Xml = New-Object System.Xml.XmlDocument
        $Xml.Load($Path)
        $Strings = New-Object "System.Collections.Generic.Dictionary[string,string]"
        foreach ($StringNode in $Xml.SelectNodes("//*[local-name()='stringTable']/*[local-name()='string']")) {
            $Strings[$StringNode.GetAttribute("id")] = $StringNode.InnerText
        }
        , $Strings
    }

    function Get-AdmlPresentationXml {
        # Returns the presentationTable of an ADML as XML text
        param ([string]$Path)
        $Xml = New-Object System.Xml.XmlDocument
        $Xml.Load($Path)
        $Table = $Xml.SelectSingleNode("//*[local-name()='presentationTable']")
        if ($null -eq $Table) {
            return ""
        }
        return $Table.OuterXml
    }

    function Get-DisplayNameSummary {
        # Expected summary line of the script
        param ([int]$PolicyCount, [int]$CategoryCount, [int]$Version)
        $PolicyWord = "policies"
        if ($PolicyCount -eq 1) {
            $PolicyWord = "policy"
        }
        $CategoryWord = "categories"
        if ($CategoryCount -eq 1) {
            $CategoryWord = "category"
        }
        "Display names: $PolicyCount $PolicyWord, $CategoryCount $CategoryWord suffixed with (v$Version)"
    }

    function Get-ExpectedAdmxBytes {
        # Source bytes with only the target namespace value replaced.
        # Latin1 maps every byte to one char and back, so all other bytes stay exactly as they are.
        param (
            [string]$SourcePath,
            [string]$OldNamespace,
            [string]$NewNamespace
        )
        $Latin1  = [System.Text.Encoding]::GetEncoding(28591)
        $Text    = $Latin1.GetString([System.IO.File]::ReadAllBytes($SourcePath))
        $Pattern = "(<target\b[^>]*?\bnamespace="")" + [regex]::Escape($OldNamespace) + "("")"
        $NewText = ([regex]$Pattern).Replace($Text, ('${1}' + $NewNamespace + '${2}'), 1)
        if ($NewText -eq $Text) {
            throw "Namespace $OldNamespace not found in $SourcePath"
        }
        , $Latin1.GetBytes($NewText)
    }

    function Get-FirstByteDifference {
        # Returns the first offset where both byte arrays differ, -1 when they are identical
        param (
            [byte[]]$Expected,
            [byte[]]$Actual
        )
        $Length = [Math]::Min($Expected.Length, $Actual.Length)
        for ($Index = 0; $Index -lt $Length; $Index++) {
            if ($Expected[$Index] -ne $Actual[$Index]) {
                return $Index
            }
        }
        if ($Expected.Length -ne $Actual.Length) {
            return $Length
        }
        return -1
    }

    function Get-XmlHeader {
        # Returns BOM bytes and XML declaration of a file
        param ([string]$Path)
        $Bytes  = [System.IO.File]::ReadAllBytes($Path)
        $HasBom = ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF)
        $Text   = [System.Text.Encoding]::GetEncoding(28591).GetString($Bytes)
        [pscustomobject]@{
            HasBom      = $HasBom
            Declaration = [regex]::Match($Text, "<\?xml[^>]*\?>").Value
        }
    }

    function Find-Ps7OnlySyntax {
        # Finds syntax that Windows PowerShell 5.1 cannot parse: ?: ?? ??= ?. ?[] && ||
        param ([System.Management.Automation.Language.Ast]$Ast)
        $Ast.FindAll({
            param ($Node)
            ($Node -is [System.Management.Automation.Language.TernaryExpressionAst]) -or
            ($Node -is [System.Management.Automation.Language.PipelineChainAst]) -or
            ($Node -is [System.Management.Automation.Language.BinaryExpressionAst] -and $Node.Operator -eq "QuestionQuestion") -or
            ($Node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $Node.Operator -eq "QuestionQuestionEquals") -or
            ($Node -is [System.Management.Automation.Language.MemberExpressionAst] -and $Node.NullConditional) -or
            ($Node -is [System.Management.Automation.Language.IndexExpressionAst] -and $Node.NullConditional)
        }, $true)
    }
}

# ==== Contoso examples ====
Describe "Set-AdmxNamespaceVersion with the Contoso examples" {

    Context "1-Original with -Version 2" {
        BeforeAll {
            $SourceAdmx = Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.admx"
            $SourceAdml = Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.adml"
            $SourceInfo = Get-AdmxInfo -Path $SourceAdmx

            $HashAdmxBefore = (Get-FileHash -Path $SourceAdmx).Hash
            $HashAdmlBefore = (Get-FileHash -Path $SourceAdml).Hash

            $OutputV2 = Join-Path -Path $TestDrive -ChildPath "Contoso-v2"
            $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", $SourceAdmx, "-AdmlPath", $SourceAdml, "-Version", "2", "-OutputFolder", $OutputV2)

            $NewAdmx = Join-Path -Path $OutputV2 -ChildPath "ContosoApp_v2.admx"
            $NewAdml = Join-Path -Path $OutputV2 -ChildPath "ContosoApp_v2.adml"
        }

        It "exits with code 0" {
            $Result.ExitCode | Should -Be 0 -Because $Result.Text
        }

        It "sets the namespace to Contoso.Policies.ContosoApp.v2" {
            (Get-AdmxInfo -Path $NewAdmx).Namespace | Should -BeExactly "Contoso.Policies.ContosoApp.v2"
        }

        It "keeps the prefix" {
            (Get-AdmxInfo -Path $NewAdmx).Prefix | Should -BeExactly $SourceInfo.Prefix
        }

        It "names the files ContosoApp_v2.admx and ContosoApp_v2.adml" {
            $Names = @(Get-ChildItem -LiteralPath $OutputV2 -File | Select-Object -ExpandProperty Name | Sort-Object)
            $Names | Should -Be @("ContosoApp_v2.adml", "ContosoApp_v2.admx")
        }

        It "selects Cat_Contoso as top-level category and Cat_ContosoApp as subcategory" {
            $Ids = Get-DisplayNameStringIds -Path $SourceAdmx
            $Ids.Category.Contains("Cat_Contoso") | Should -BeTrue
            $Ids.All.Contains("Cat_ContosoApp") | Should -BeFalse
        }

        It "adds (v2) to all policy display names and the top-level category" {
            $Ids = Get-DisplayNameStringIds -Path $SourceAdmx
            $SourceStrings = Get-AdmlStrings -Path $SourceAdml
            $NewStrings = Get-AdmlStrings -Path $NewAdml
            $Ids.Policy.Count | Should -BeGreaterThan 0
            foreach ($Id in $Ids.All) {
                $NewStrings[$Id] | Should -BeExactly ($SourceStrings[$Id] + " (v2)") -Because "string $Id"
            }
        }

        It "leaves explain texts, enum items, supportedOn texts and subcategories unchanged" {
            $Ids = Get-DisplayNameStringIds -Path $SourceAdmx
            $SourceStrings = Get-AdmlStrings -Path $SourceAdml
            $NewStrings = Get-AdmlStrings -Path $NewAdml
            $NewStrings.Count | Should -Be $SourceStrings.Count
            foreach ($Id in $SourceStrings.Keys) {
                if (-not $Ids.All.Contains($Id)) {
                    $NewStrings[$Id] | Should -BeExactly $SourceStrings[$Id] -Because "string $Id"
                }
            }
        }

        It "leaves the presentations unchanged" {
            Get-AdmlPresentationXml -Path $NewAdml | Should -BeExactly (Get-AdmlPresentationXml -Path $SourceAdml)
        }

        It "changes nothing else in the ADML (byte level)" {
            $Latin1 = [System.Text.Encoding]::GetEncoding(28591)
            $SourceText = $Latin1.GetString([System.IO.File]::ReadAllBytes($SourceAdml))
            $NewText = $Latin1.GetString([System.IO.File]::ReadAllBytes($NewAdml))
            $SuffixCount = ([regex]::Matches($NewText, [regex]::Escape(" (v2)</string>"))).Count
            $SuffixCount | Should -Be (Get-DisplayNameStringIds -Path $SourceAdmx).All.Count
            $NewText.Replace(" (v2)</string>", "</string>") | Should -BeExactly $SourceText
        }

        It "reports the number of suffixed policies and categories" {
            $Ids = Get-DisplayNameStringIds -Path $SourceAdmx
            $Expected = Get-DisplayNameSummary -PolicyCount $Ids.Policy.Count -CategoryCount $Ids.Category.Count -Version 2
            $Result.Lines | Should -Contain $Expected
        }

        It "changes nothing in the ADMX except the namespace attribute" {
            $Expected = Get-ExpectedAdmxBytes -SourcePath $SourceAdmx -OldNamespace $SourceInfo.Namespace -NewNamespace "Contoso.Policies.ContosoApp.v2"
            $Actual   = [System.IO.File]::ReadAllBytes($NewAdmx)
            Get-FirstByteDifference -Expected $Expected -Actual $Actual | Should -Be -1 -Because "the output must match the source byte by byte (expected $($Expected.Length) bytes, got $($Actual.Length))"
        }

        It "does not change the source files" {
            (Get-FileHash -Path $SourceAdmx).Hash | Should -Be $HashAdmxBefore
            (Get-FileHash -Path $SourceAdml).Hash | Should -Be $HashAdmlBefore
        }

        Context "Output of that run with -Version 3" {
            BeforeAll {
                $OutputV3 = Join-Path -Path $TestDrive -ChildPath "Contoso-v3"
                $ResultV3 = Invoke-AdmxScript -Arguments @("-AdmxPath", $NewAdmx, "-AdmlPath", $NewAdml, "-Version", "3", "-OutputFolder", $OutputV3)
            }

            It "exits with code 0" {
                $ResultV3.ExitCode | Should -Be 0 -Because $ResultV3.Text
            }

            It "replaces .v2 with .v3 instead of appending it" {
                $Namespace = (Get-AdmxInfo -Path (Join-Path -Path $OutputV3 -ChildPath "ContosoApp_v3.admx")).Namespace
                $Namespace | Should -BeExactly "Contoso.Policies.ContosoApp.v3"
                $Namespace | Should -Not -Match "\.v2"
            }

            It "names the files ContosoApp_v3.admx and ContosoApp_v3.adml" {
                $Names = @(Get-ChildItem -LiteralPath $OutputV3 -File | Select-Object -ExpandProperty Name | Sort-Object)
                $Names | Should -Be @("ContosoApp_v3.adml", "ContosoApp_v3.admx")
            }

            It "replaces (v2) with (v3) in the display names, no double suffix" {
                $Ids = Get-DisplayNameStringIds -Path $SourceAdmx
                $SourceStrings = Get-AdmlStrings -Path $SourceAdml
                $V3Strings = Get-AdmlStrings -Path (Join-Path -Path $OutputV3 -ChildPath "ContosoApp_v3.adml")
                foreach ($Id in $Ids.All) {
                    $V3Strings[$Id] | Should -BeExactly ($SourceStrings[$Id] + " (v3)") -Because "string $Id"
                }
                @($V3Strings.Values | Where-Object { $_.Contains("(v2)") }) | Should -BeNullOrEmpty
            }
        }

        Context "With -KeepDisplayNames" {
            BeforeAll {
                $OutputKeep = Join-Path -Path $TestDrive -ChildPath "Contoso-v2-Keep"
                $ResultKeep = Invoke-AdmxScript -Arguments @("-AdmxPath", $SourceAdmx, "-AdmlPath", $SourceAdml, "-Version", "2", "-OutputFolder", $OutputKeep, "-KeepDisplayNames")
            }

            It "exits with code 0 and still changes the namespace" {
                $ResultKeep.ExitCode | Should -Be 0 -Because $ResultKeep.Text
                (Get-AdmxInfo -Path (Join-Path -Path $OutputKeep -ChildPath "ContosoApp_v2.admx")).Namespace | Should -BeExactly "Contoso.Policies.ContosoApp.v2"
            }

            It "copies the ADML byte-identical" {
                (Get-FileHash -Path (Join-Path -Path $OutputKeep -ChildPath "ContosoApp_v2.adml")).Hash | Should -Be (Get-FileHash -Path $SourceAdml).Hash
            }
        }

        Context "Windows PowerShell 5.1" {
            It "creates the same files in Windows PowerShell 5.1" {
                $WindowsPowerShell = Get-Command -Name "powershell.exe" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -eq $WindowsPowerShell) {
                    Set-ItResult -Skipped -Because "Windows PowerShell 5.1 (powershell.exe) is not available on this system"
                    return
                }
                $OutputPs51 = Join-Path -Path $TestDrive -ChildPath "Contoso-v2-PS51"
                $ResultPs51 = Invoke-AdmxScript -Executable $WindowsPowerShell.Source -Arguments @("-AdmxPath", $SourceAdmx, "-AdmlPath", $SourceAdml, "-Version", "2", "-OutputFolder", $OutputPs51)
                $ResultPs51.ExitCode | Should -Be 0 -Because $ResultPs51.Text
                (Get-FileHash -Path (Join-Path -Path $OutputPs51 -ChildPath "ContosoApp_v2.admx")).Hash | Should -Be (Get-FileHash -Path $NewAdmx).Hash
                (Get-FileHash -Path (Join-Path -Path $OutputPs51 -ChildPath "ContosoApp_v2.adml")).Hash | Should -Be (Get-FileHash -Path $NewAdml).Hash
            }
        }
    }

    Context "Error cases" {
        BeforeAll {
            $OriginalAdmx = Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.admx"
            $OriginalAdml = Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.adml"
            $V2Admx       = Join-Path -Path $ExamplesPath -ChildPath "2-NewNamespace" -AdditionalChildPath "ContosoApp_v2.admx"
            $V2Adml       = Join-Path -Path $ExamplesPath -ChildPath "2-NewNamespace" -AdditionalChildPath "ContosoApp_v2.adml"
        }

        It "fails when the ADMX already uses the requested version (2-NewNamespace with -Version 2)" {
            $Output = Join-Path -Path $TestDrive -ChildPath "Error-SameVersion"
            $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", $V2Admx, "-AdmlPath", $V2Adml, "-Version", "2", "-OutputFolder", $Output)
            $Result.ExitCode | Should -Be 1
            $Result.Text | Should -Match "already uses the namespace"
            Get-ChildItem -LiteralPath $Output -File -Recurse -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "fails when the ADMX file is missing" {
            $Output = Join-Path -Path $TestDrive -ChildPath "Error-MissingAdmx"
            $Missing = Join-Path -Path $TestDrive -ChildPath "DoesNotExist.admx"
            $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", $Missing, "-AdmlPath", $OriginalAdml, "-Version", "2", "-OutputFolder", $Output)
            $Result.ExitCode | Should -Be 1
            $Result.Text | Should -Match "ADMX file not found"
            Get-ChildItem -LiteralPath $Output -File -Recurse -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "fails when the ADML file is missing" {
            $Output = Join-Path -Path $TestDrive -ChildPath "Error-MissingAdml"
            $Missing = Join-Path -Path $TestDrive -ChildPath "DoesNotExist.adml"
            $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", $OriginalAdmx, "-AdmlPath", $Missing, "-Version", "2", "-OutputFolder", $Output)
            $Result.ExitCode | Should -Be 1
            $Result.Text | Should -Match "ADML file not found"
            Get-ChildItem -LiteralPath $Output -File -Recurse -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
    }

    Context "Paths with square brackets" {
        It "handles [ ] in input and output paths" {
            $Folder = Join-Path -Path $TestDrive -ChildPath "Bracket [Test]"
            New-Item -ItemType Directory -Path $Folder -Force | Out-Null
            $Admx = Join-Path -Path $Folder -ChildPath "ContosoApp.admx"
            $Adml = Join-Path -Path $Folder -ChildPath "ContosoApp.adml"
            Copy-Item -LiteralPath (Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.admx") -Destination $Admx
            Copy-Item -LiteralPath (Join-Path -Path $ExamplesPath -ChildPath "1-Original" -AdditionalChildPath "ContosoApp.adml") -Destination $Adml
            $Output = Join-Path -Path $Folder -ChildPath "Out [v2]"

            $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", $Admx, "-AdmlPath", $Adml, "-Version", "2", "-OutputFolder", $Output)
            $Result.ExitCode | Should -Be 0 -Because $Result.Text
            Test-Path -LiteralPath (Join-Path -Path $Output -ChildPath "ContosoApp_v2.admx") | Should -BeTrue
            Test-Path -LiteralPath (Join-Path -Path $Output -ChildPath "ContosoApp_v2.adml") | Should -BeTrue
        }
    }
}

# ==== comboBox check ====
Describe "Set-AdmxNamespaceVersion comboBox warning" {
    BeforeAll {
        $ComboFolder = Join-Path -Path $TestDrive -ChildPath "ComboBox"
        New-Item -ItemType Directory -Path $ComboFolder -Force | Out-Null

        $AdmxWithCombo = @"
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitions revision="1.0" schemaVersion="1.0" xmlns="$PolicyDefinitionsNamespace">
  <policyNamespaces>
    <target prefix="combotest" namespace="Contoso.Policies.ComboTest" />
  </policyNamespaces>
  <resources minRequiredRevision="1.0" />
  <categories>
    <category name="ComboTest" displayName="`$(string.Cat_ComboTest)" />
  </categories>
  <policies>
    <policy name="Server" class="Machine" displayName="`$(string.Server)" explainText="`$(string.Server_Explain)" key="Software\Policies\Contoso\ComboTest" presentation="`$(presentation.Server)">
      <parentCategory ref="ComboTest" />
      <elements>
        <comboBox id="Server_Name" valueName="Server" />
      </elements>
    </policy>
  </policies>
</policyDefinitions>
"@

        $AdmxWithoutCombo = $AdmxWithCombo -replace "<comboBox ", "<text "

        $AdmlPlain = @"
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitionResources revision="1.0" schemaVersion="1.0" xmlns="$PolicyDefinitionsNamespace">
  <displayName>Combo test</displayName>
  <description>Combo test</description>
  <resources>
    <stringTable>
      <string id="Cat_ComboTest">Combo test</string>
      <string id="Server">Server</string>
      <string id="Server_Explain">Server name</string>
    </stringTable>
    <presentationTable>
      <presentation id="Server">
        <textBox refId="Server_Name">
          <label>Server</label>
        </textBox>
      </presentation>
    </presentationTable>
  </resources>
</policyDefinitionResources>
"@

        # comboBox is a presentation element, so in real templates it sits in the ADML
        $AdmlWithCombo = $AdmlPlain -replace "<textBox refId=""Server_Name"">\s*<label>Server</label>\s*</textBox>", "<comboBox refId=""Server_Name""><label>Server</label></comboBox>"

        $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "ComboAdmx.admx"), $AdmxWithCombo, $Utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "ComboAdmx.adml"), $AdmlPlain, $Utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "ComboAdml.admx"), $AdmxWithoutCombo, $Utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "ComboAdml.adml"), $AdmlWithCombo, $Utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "NoCombo.admx"), $AdmxWithoutCombo, $Utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path -Path $ComboFolder -ChildPath "NoCombo.adml"), $AdmlPlain, $Utf8NoBom)
    }

    It "warns about a comboBox element in the ADMX" {
        $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", (Join-Path -Path $ComboFolder -ChildPath "ComboAdmx.admx"), "-AdmlPath", (Join-Path -Path $ComboFolder -ChildPath "ComboAdmx.adml"), "-Version", "2", "-OutputFolder", (Join-Path -Path $TestDrive -ChildPath "ComboAdmx-v2"))
        $Result.ExitCode | Should -Be 0 -Because $Result.Text
        @($Result.Warnings | Where-Object { $_ -match "comboBox" }) | Should -Not -BeNullOrEmpty -Because "a WARNING line must mention comboBox. Output: $($Result.Text)"
    }

    It "warns about a comboBox element in the ADML" {
        $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", (Join-Path -Path $ComboFolder -ChildPath "ComboAdml.admx"), "-AdmlPath", (Join-Path -Path $ComboFolder -ChildPath "ComboAdml.adml"), "-Version", "2", "-OutputFolder", (Join-Path -Path $TestDrive -ChildPath "ComboAdml-v2"))
        $Result.ExitCode | Should -Be 0 -Because $Result.Text
        @($Result.Warnings | Where-Object { $_ -match "comboBox" }) | Should -Not -BeNullOrEmpty -Because "a WARNING line must mention comboBox. Output: $($Result.Text)"
    }

    It "does not warn when there is no comboBox" {
        $Result = Invoke-AdmxScript -Arguments @("-AdmxPath", (Join-Path -Path $ComboFolder -ChildPath "NoCombo.admx"), "-AdmlPath", (Join-Path -Path $ComboFolder -ChildPath "NoCombo.adml"), "-Version", "2", "-OutputFolder", (Join-Path -Path $TestDrive -ChildPath "NoCombo-v2"))
        $Result.ExitCode | Should -Be 0 -Because $Result.Text
        @($Result.Warnings | Where-Object { $_ -match "comboBox" }) | Should -BeNullOrEmpty
    }
}

# ==== Shared display name strings ====
Describe "Set-AdmxNamespaceVersion with a display name string that is also used as explainText" {
    BeforeAll {
        $SharedFolder = Join-Path -Path $TestDrive -ChildPath "SharedString"
        New-Item -ItemType Directory -Path $SharedFolder -Force | Out-Null

        $SharedAdmx = @"
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitions revision="1.0" schemaVersion="1.0" xmlns="$PolicyDefinitionsNamespace">
  <policyNamespaces>
    <target prefix="sharedtest" namespace="Contoso.Policies.SharedTest" />
  </policyNamespaces>
  <resources minRequiredRevision="1.0" />
  <categories>
    <category name="SharedTest" displayName="`$(string.Cat_SharedTest)" />
  </categories>
  <policies>
    <policy name="Server" class="Machine" displayName="`$(string.Server)" explainText="`$(string.Server)" key="Software\Policies\Contoso\SharedTest" valueName="Server">
      <parentCategory ref="SharedTest" />
    </policy>
  </policies>
</policyDefinitions>
"@

        $SharedAdml = @"
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitionResources revision="1.0" schemaVersion="1.0" xmlns="$PolicyDefinitionsNamespace">
  <displayName>Shared test</displayName>
  <description>Shared test</description>
  <resources>
    <stringTable>
      <string id="Cat_SharedTest">Shared test</string>
      <string id="Server">Server</string>
    </stringTable>
  </resources>
</policyDefinitionResources>
"@

        $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $SharedAdmxPath = Join-Path -Path $SharedFolder -ChildPath "Shared.admx"
        $SharedAdmlPath = Join-Path -Path $SharedFolder -ChildPath "Shared.adml"
        [System.IO.File]::WriteAllText($SharedAdmxPath, $SharedAdmx, $Utf8NoBom)
        [System.IO.File]::WriteAllText($SharedAdmlPath, $SharedAdml, $Utf8NoBom)

        $SharedOutput = Join-Path -Path $TestDrive -ChildPath "Shared-v2"
        $SharedResult = Invoke-AdmxScript -Arguments @("-AdmxPath", $SharedAdmxPath, "-AdmlPath", $SharedAdmlPath, "-Version", "2", "-OutputFolder", $SharedOutput)
    }

    It "exits with code 0" {
        $SharedResult.ExitCode | Should -Be 0 -Because $SharedResult.Text
    }

    It "warns with the string ID" {
        @($SharedResult.Warnings | Where-Object { $_ -match "\bServer\b" }) | Should -Not -BeNullOrEmpty -Because "a WARNING line must name the string ID. Output: $($SharedResult.Text)"
    }

    It "adds the suffix only once" {
        $Strings = Get-AdmlStrings -Path (Join-Path -Path $SharedOutput -ChildPath "Shared_v2.adml")
        $Strings["Server"] | Should -BeExactly "Server (v2)"
        $SharedResult.Lines | Should -Contain "Display names: 1 policy, 1 category suffixed with (v2)"
    }
}

# ==== Contoso example 2-NewNamespace ====
Describe "Contoso example 2-NewNamespace follows the display name rules" {
    BeforeAll {
        $ExampleAdmx = Join-Path -Path $ExamplesPath -ChildPath "2-NewNamespace" -AdditionalChildPath "ContosoApp_v2.admx"
        $ExampleAdml = Join-Path -Path $ExamplesPath -ChildPath "2-NewNamespace" -AdditionalChildPath "ContosoApp_v2.adml"
        $ExampleIds = Get-DisplayNameStringIds -Path $ExampleAdmx
        $ExampleStrings = Get-AdmlStrings -Path $ExampleAdml
    }

    It "includes the new 1.1 policy AllowPluginInstall" {
        $ExampleIds.Policy.Contains("AllowPluginInstall") | Should -BeTrue
    }

    It "ends every policy display name and top-level category with (v2) exactly once" {
        foreach ($Id in $ExampleIds.All) {
            $ExampleStrings[$Id] | Should -Match " \(v2\)$" -Because "string $Id"
            ([regex]::Matches($ExampleStrings[$Id], "\(v\d+\)")).Count | Should -Be 1 -Because "string $Id"
        }
    }

    It "has no version suffix in any other string" {
        foreach ($Id in $ExampleStrings.Keys) {
            if (-not $ExampleIds.All.Contains($Id)) {
                $ExampleStrings[$Id] | Should -Not -Match "\(v\d+\)" -Because "string $Id"
            }
        }
    }
}

# ==== Mozilla real-world test ====
Describe "Set-AdmxNamespaceVersion with the Mozilla Firefox templates" {
    BeforeAll {
        # -Skip on It is evaluated during discovery, before BeforeAll runs.
        # So every test checks $MozillaAvailable and skips itself with Set-ItResult.
        $MozillaBaseUrl    = "https://raw.githubusercontent.com/mozilla/policy-templates/master/windows/"
        $MozillaFolder     = Join-Path -Path $TestDrive -ChildPath "Mozilla"
        $MozillaAvailable  = $true
        $MozillaSkipReason = ""

        try {
            New-Item -ItemType Directory -Path (Join-Path -Path $MozillaFolder -ChildPath "en-US") -Force | Out-Null
            $ProgressPreference = "SilentlyContinue"
            foreach ($RelativePath in @("mozilla.admx", "firefox.admx", "en-US/mozilla.adml", "en-US/firefox.adml")) {
                $Destination = Join-Path -Path $MozillaFolder -ChildPath $RelativePath
                Invoke-WebRequest -Uri ($MozillaBaseUrl + $RelativePath) -OutFile $Destination -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
            }
        }
        catch {
            $MozillaAvailable  = $false
            $MozillaSkipReason = "Mozilla templates could not be downloaded from $MozillaBaseUrl ($($_.Exception.Message)). These tests need internet access."
        }

        if ($MozillaAvailable) {
            $FirefoxAdmx = Join-Path -Path $MozillaFolder -ChildPath "firefox.admx"
            $FirefoxAdml = Join-Path -Path $MozillaFolder -ChildPath "en-US" -AdditionalChildPath "firefox.adml"
            $MozillaAdmx = Join-Path -Path $MozillaFolder -ChildPath "mozilla.admx"
            $MozillaAdml = Join-Path -Path $MozillaFolder -ChildPath "en-US" -AdditionalChildPath "mozilla.adml"

            $FirefoxSource = Get-AdmxInfo -Path $FirefoxAdmx
            $MozillaSource = Get-AdmxInfo -Path $MozillaAdmx
            $MozillaAdmlHashBefore = (Get-FileHash -Path $MozillaAdml).Hash

            $FirefoxOutput = Join-Path -Path $TestDrive -ChildPath "Firefox-v2"
            $FirefoxResult = Invoke-AdmxScript -Arguments @("-AdmxPath", $FirefoxAdmx, "-AdmlPath", $FirefoxAdml, "-Version", "2", "-OutputFolder", $FirefoxOutput)
            $FirefoxNewAdmx = Join-Path -Path $FirefoxOutput -ChildPath "firefox_v2.admx"
            $FirefoxNewAdml = Join-Path -Path $FirefoxOutput -ChildPath "firefox_v2.adml"

            $MozillaOutput = Join-Path -Path $TestDrive -ChildPath "Mozilla-v2"
            $MozillaResult = Invoke-AdmxScript -Arguments @("-AdmxPath", $MozillaAdmx, "-AdmlPath", $MozillaAdml, "-Version", "2", "-OutputFolder", $MozillaOutput)
            $MozillaNewAdmx = Join-Path -Path $MozillaOutput -ChildPath "mozilla_v2.admx"
        }
    }

    It "firefox.admx with -Version 2 exits with code 0" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $FirefoxResult.ExitCode | Should -Be 0 -Because $FirefoxResult.Text
    }

    It "sets the namespace to the original namespace plus .v2" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $FirefoxSource.Namespace | Should -Not -BeNullOrEmpty
        (Get-AdmxInfo -Path $FirefoxNewAdmx).Namespace | Should -BeExactly "$($FirefoxSource.Namespace).v2"
    }

    It "lists Mozilla.Policies as a dependency" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        @($FirefoxResult.Lines | Where-Object { $_ -match "^Dependency: Mozilla\.Policies\b" }) | Should -Not -BeNullOrEmpty -Because $FirefoxResult.Text
    }

    It "keeps the number of policy elements" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $FirefoxSource.PolicyCount | Should -BeGreaterThan 0
        (Get-AdmxInfo -Path $FirefoxNewAdmx).PolicyCount | Should -Be $FirefoxSource.PolicyCount
    }

    It "writes a well-formed ADMX" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        { $Xml = New-Object System.Xml.XmlDocument; $Xml.Load($FirefoxNewAdmx) } | Should -Not -Throw
    }

    It "keeps the XML declaration and the encoding" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $SourceHeader = Get-XmlHeader -Path $FirefoxAdmx
        $NewHeader    = Get-XmlHeader -Path $FirefoxNewAdmx
        $NewHeader.Declaration | Should -BeExactly $SourceHeader.Declaration
        $NewHeader.HasBom | Should -Be $SourceHeader.HasBom
    }

    It "keeps the XML declaration and the encoding of the ADML" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $SourceHeader = Get-XmlHeader -Path $FirefoxAdml
        $NewHeader    = Get-XmlHeader -Path $FirefoxNewAdml
        $NewHeader.Declaration | Should -BeExactly $SourceHeader.Declaration
        $NewHeader.HasBom | Should -Be $SourceHeader.HasBom
    }

    It "suffixes as many policy names as there are distinct policy display name IDs" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $Ids = Get-DisplayNameStringIds -Path $FirefoxAdmx
        $SourceStrings = Get-AdmlStrings -Path $FirefoxAdml
        $NewStrings = Get-AdmlStrings -Path $FirefoxNewAdml
        $Suffixed = @($Ids.Policy | Where-Object { $NewStrings[$_] -ceq ($SourceStrings[$_] + " (v2)") })
        $Ids.Policy.Count | Should -BeGreaterThan 0
        $Suffixed.Count | Should -Be $Ids.Policy.Count
        $FirefoxResult.Lines | Should -Contain (Get-DisplayNameSummary -PolicyCount $Ids.Policy.Count -CategoryCount $Ids.Category.Count -Version 2)
    }

    It "suffixes the Firefox top-level category" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $Ids = Get-DisplayNameStringIds -Path $FirefoxAdmx
        $SourceStrings = Get-AdmlStrings -Path $FirefoxAdml
        $NewStrings = Get-AdmlStrings -Path $FirefoxNewAdml
        $Ids.Category.Count | Should -BeGreaterThan 0
        foreach ($Id in $Ids.Category) {
            $NewStrings[$Id] | Should -BeExactly ($SourceStrings[$Id] + " (v2)") -Because "category string $Id"
        }
    }

    It "does not touch Cat_Mozilla" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        (Get-FileHash -Path $MozillaAdml).Hash | Should -Be $MozillaAdmlHashBefore
        $MozillaCategoryIds = (Get-DisplayNameStringIds -Path $MozillaAdmx).Category
        $MozillaCategoryIds.Count | Should -BeGreaterThan 0
        $SourceStrings = Get-AdmlStrings -Path $FirefoxAdml
        $NewStrings = Get-AdmlStrings -Path $FirefoxNewAdml
        foreach ($Id in $MozillaCategoryIds) {
            $NewStrings[$Id] | Should -BeExactly $SourceStrings[$Id] -Because "the Mozilla category string $Id belongs to mozilla.admx"
        }
    }

    It "warns about the 1 MB limit exactly when a file is larger than 1 MB" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        foreach ($NewFile in @($FirefoxNewAdmx, $FirefoxNewAdml)) {
            $Name       = Split-Path -Path $NewFile -Leaf
            $IsTooLarge = (Get-Item -LiteralPath $NewFile).Length -gt 1MB
            $HasWarning = @($FirefoxResult.Warnings | Where-Object { $_.Contains($Name) -and $_.Contains("1 MB") }).Count -gt 0
            $HasWarning | Should -Be $IsTooLarge -Because "$Name is $((Get-Item -LiteralPath $NewFile).Length) bytes"
        }
    }

    It "mozilla.admx with -Version 2 sets the original namespace plus .v2" {
        if (-not $MozillaAvailable) { Set-ItResult -Skipped -Because $MozillaSkipReason; return }
        $MozillaResult.ExitCode | Should -Be 0 -Because $MozillaResult.Text
        $MozillaSource.Namespace | Should -Not -BeNullOrEmpty
        (Get-AdmxInfo -Path $MozillaNewAdmx).Namespace | Should -BeExactly "$($MozillaSource.Namespace).v2"
    }
}

# ==== Static check ====
Describe "Set-AdmxNamespaceVersion runs in Windows PowerShell 5.1" {
    It "finds PowerShell 7 only syntax in a sample (self-check of the static check)" {
        $Sample = '$A = $B ? 1 : 2; $C = $D ?? 3; $E ??= 4; ${F}?.Name; ${G}?[0]; Get-Item x && Get-Item y; Get-Item x || Get-Item y'
        $SampleAst = [System.Management.Automation.Language.Parser]::ParseInput($Sample, [ref]$null, [ref]$null)
        @(Find-Ps7OnlySyntax -Ast $SampleAst).Count | Should -Be 7
    }

    It "contains no PowerShell 7 only syntax (?:, ??, ?., &&, ||)" {
        $Tokens = $null
        $ParseErrors = $null
        $ScriptAst = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$Tokens, [ref]$ParseErrors)
        $ParseErrors | Should -BeNullOrEmpty
        $Findings = @(Find-Ps7OnlySyntax -Ast $ScriptAst | ForEach-Object { "line $($_.Extent.StartLineNumber): $($_.Extent.Text)" })
        $Findings | Should -BeNullOrEmpty -Because ($Findings -join "; ")
    }
}
