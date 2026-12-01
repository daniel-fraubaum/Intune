# 🔁 UpdateImportedADMX

Intune lets you import custom ADMX and ADML files, but it has no update button. When a vendor ships a new version of its ADMX, uploading it fails with a namespace error, because Intune already knows that namespace.

Renaming the file does not help. Intune identifies an ADMX by the **target namespace** inside the file, not by the file name. The workaround is to give the new version its own namespace, for example `Contoso.Policies.ContosoApp.v2`, and import it as a new ADMX.

This folder has the step-by-step guide, a small PowerShell script that creates the versioned copy for you, and example files for all three ways to update an imported ADMX.

## ✨ What's inside

| File | What it is |
|---|---|
| [`Set-AdmxNamespaceVersion.ps1`](./Set-AdmxNamespaceVersion.ps1) | Creates a versioned copy of an ADMX/ADML pair with a new target namespace, runs the Intune pre-checks |
| [`Examples/1-Original`](./Examples/1-Original) | Contoso App 1.0, the version that is already imported |
| [`Examples/2-NewNamespace`](./Examples/2-NewNamespace) | Contoso App 1.1 with the namespace suffix `.v2` (the workaround) |
| [`Examples/3-Delta`](./Examples/3-Delta) | Only the new policy of Contoso App 1.1 as a separate delta ADMX |
| [`Tests/Set-AdmxNamespaceVersion.Tests.ps1`](./Tests/Set-AdmxNamespaceVersion.Tests.ps1) | Pester tests for the script, with the Contoso examples and the Mozilla Firefox templates as a real-world test |

Contoso is a fictional vendor. The examples have no dependency on `Windows.admx`, so you can import them into a test tenant as they are.

## ⚙️ How it works

Every ADMX declares its namespace at the top:

```xml
<policyNamespaces>
  <target prefix="contosoapp" namespace="Contoso.Policies.ContosoApp" />
</policyNamespaces>
```

The **namespace** must be unique in your tenant. The **prefix** is only an alias inside the file, used for references like `<parentCategory ref="contosoapp:ContosoApp" />` in other ADMX files.

Intune blocks a second upload with the same namespace. Change the namespace and Intune treats the file as a new ADMX:

```xml
<policyNamespaces>
  <target prefix="contosoapp" namespace="Contoso.Policies.ContosoApp.v2" />
</policyNamespaces>
```

That one attribute is the whole trick. Leave the prefix as it is, otherwise you have to change every reference to it inside the file.

## 🧭 Three ways to update

| | Option 1: Replace | Option 2: New namespace | Option 3: Delta |
|---|---|---|---|
| What you do | Delete the profiles, delete the old ADMX, import the new one | Import the new version with a versioned namespace (`.v2`) | Import only the new policies as a separate ADMX |
| Existing profiles | Gone, you rebuild them | Stay on the old ADMX until you migrate them | Stay as they are |
| Downtime on clients | Yes, between deleting and reassigning | No, if you migrate in the right order | No |
| Effort | Low, if you have only a few profiles | Medium | Low for a few new settings, messy over time |
| Best for | Lab, or one small profile | Vendor updates with many changes | Vendor adds one or two policies |

Options 1 and 2 are the ones Microsoft documents. Option 3 is a variation of option 2: same idea, but the new ADMX carries only the new settings.

## 🚀 Option 2: Import a new version with a versioned namespace

### Step 1: Check the new ADMX

1. Open the new ADMX in a text editor and look at `policyNamespaces`.
2. Note the `target` namespace. It is the same as the one already imported, otherwise you would not need this guide.
3. Note any `using` entries. These are dependencies that must already be imported, for example `Microsoft.Policies.Windows` or `Mozilla.Policies`.

### Step 2: Create the versioned copy

Run the script:

```powershell
.\Set-AdmxNamespaceVersion.ps1 -AdmxPath ".\chrome.admx" -AdmlPath ".\en-US\chrome.adml" -Version 2
```

The script:

- changes the target namespace to `<namespace>.v2` (an existing `.vN` suffix is replaced, so v2 becomes v3 and not v2.v3)
- changes only that one attribute: the prefix, formatting, comments, encoding and line endings of the ADMX stay byte for byte as they are
- adds the suffix ` (v2)` to the display name of every policy in the ADML, so you find every v2 setting by searching for `(v2)` (an existing ` (vN)` suffix is replaced). Explain texts, options, presentations and categories stay unchanged. Use `-KeepDisplayNames` to copy the ADML unchanged.
- names both files `<name>_v2.admx` and `<name>_v2.adml`, so you can tell them apart in the Intune list
- warns about `comboBox` elements in the ADMX or ADML (not supported by Intune) and files larger than 1 MB
- lists the `using` dependencies

The suffix goes on the policy names only. The categories stay the same on purpose, so the old and the v2 settings show up directly below each other in the existing profile. A renamed category works too, but Intune then shows it as a separate folder (for example `Firefox (v2)` next to `Firefox`), which makes the migration harder.

The original files are not changed. The output goes to a `v2` subfolder next to the ADMX, or to `-OutputFolder`.

You can also do it by hand: change the `namespace` attribute of `target`, add ` (v2)` to the policy names in the ADML, leave the categories as they are, and rename both files.

### Step 3: Import into Intune

1. Intune admin center > **Devices** > **Manage devices** > **Configuration** > **Import ADMX** > **Import**
2. Upload `<name>_v2.admx` and `<name>_v2.adml`, language `en-US`.
3. Select **Refresh** until the status shows **Available**.

You now see the old and the new version in the list. The **Version** column shows the `revision` attribute of the ADMX, so you can tell old and new apart.

Never keep more than two versions of the same ADMX in the tenant: the old one and the new one. A third copy fails with this generic error message:

```
Command error, check your command query for any syntax error or concurrency issues with running commands on the storage
```

Before you upload, delete older versions and failed uploads, wait until they are gone from the list, and upload only one file at a time.

### Step 4: Migrate inside the existing profile

Every v2 setting ends with `(v2)` and shows up directly below the old setting, in the same category of the existing profile.

1. Edit the existing profile and search for `(v2)`.
2. Set every v2 setting to the same value as the old setting. Save and sync a test device.
3. In a second save, set the old settings (the ones without `(v2)`) to **Not configured**. This needs the **Device configurations > Delete** permission. Sync again.
4. Check the registry on a test device (see Testing).
5. Delete the old ADMX in **Import ADMX** once no profile uses it any more.

Alternative: build a new profile with the v2 settings and move the assignments from the old profile to the new one.

### Step 5: Keep the files

Keep the versioned files in your repository or file share, so the next update knows which version is current. Next time the vendor ships an update, run the script with `-Version 3`. The settings then end with `(v3)`.

## 🧩 Option 3: Delta ADMX with only the new settings

When a vendor adds only one or two policies, you can import them as a small extra ADMX and leave the original ADMX and all profiles untouched.

1. Create a new ADMX with only the new policies. Copy them from the vendor's new ADMX.
2. Give it its own target namespace and prefix, for example `Contoso.Policies.ContosoApp.Delta1`.
3. Add a `using` entry for the original namespace, so the new policies can use the original categories:

   ```xml
   <policyNamespaces>
     <target prefix="contosoappdelta1" namespace="Contoso.Policies.ContosoApp.Delta1" />
     <using prefix="contosoapp" namespace="Contoso.Policies.ContosoApp" />
   </policyNamespaces>
   ```

4. Point `parentCategory` to the original category with the prefix: `<parentCategory ref="contosoapp:ContosoApp" />`.
5. Create an ADML with only the strings and presentations of the new policies.
6. Import it and create a new profile with the new settings, or add them to a separate profile.

See [`Examples/3-Delta`](./Examples/3-Delta) for a complete example. After a few vendor updates this gets messy. Then it is time for option 2 and a clean `.v2`.

## 🧪 Testing

1. Import [`Examples/1-Original`](./Examples/1-Original) into a test tenant and create a profile with **Disable telemetry** enabled.
2. Make a copy of [`Examples/2-NewNamespace`](./Examples/2-NewNamespace), remove the `.v2` suffix from the namespace and import it. The upload fails with a namespace error. That is the problem this guide solves.
3. Import [`Examples/2-NewNamespace`](./Examples/2-NewNamespace) as it is. The upload works. Search for `(v2)` in the profile: **Allow plugin installation (v2)** is the new setting of version 1.1.
4. On a test device, sync and check the values:

   ```
   reg query "HKLM\Software\Policies\Contoso\ContosoApp"
   ```

To compare your own files, run the script against the original example and diff the result with the v2 example:

```powershell
.\Set-AdmxNamespaceVersion.ps1 -AdmxPath ".\Examples\1-Original\ContosoApp.admx" -AdmlPath ".\Examples\1-Original\ContosoApp.adml" -Version 2 -OutputFolder "$env:TEMP\ADMXTest"
```

The only difference in `policyNamespaces` is the `.v2` suffix.

## ✅ Running the tests

The script comes with Pester tests. Run them from this folder:

```powershell
Invoke-Pester -Path .\Tests -Output Detailed
```

- You need **Pester 5** or newer: `Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force` (on Windows add `-SkipPublisherCheck`, because Windows ships the old Pester 3.4).
- The tests run the script as a separate `pwsh` process and write all output to the Pester `TestDrive`. Your files are not changed.
- The **Mozilla tests need internet access.** They download the Firefox templates from the [mozilla/policy-templates](https://github.com/mozilla/policy-templates) repository. Without a connection they are skipped, not failed.
- On Windows, one test also runs the script in Windows PowerShell 5.1 and compares the result. It is skipped on macOS and Linux.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Intune role | Policy and Profile Manager, or a custom role with the Device configurations permissions including Delete |
| Script | Windows PowerShell 5.1 or PowerShell 7 |
| ADMX limits | Max. 20 imported ADMX files, max. 1 MB per file, one `en-US` ADML per ADMX, no `comboBox` |

## ⚠️ Good to know

- **Dependencies break when you version a parent.** If another ADMX uses `using` on the namespace you change, it can no longer find it. Chrome uses the Google namespace, Firefox uses the Mozilla namespace. Version the ADMX at the end of the chain, not the parent. If the parent really needs an update, version the children too and point their `using` entry to the new namespace.
- **Every version counts against the 20-file limit.** Delete old versions once they are no longer used.
- **The settings are new definitions.** Reporting and exports treat the v2 settings as different settings than the v1 settings.
- **Profiles do not move to v2 automatically.** Importing the v2 ADMX changes nothing in your profiles. Every profile keeps the old settings until you migrate it (step 4).
- **v1 and v2 write to the same registry values.** Setting the old setting to **Not configured** in step 3 can remove the value on the device. Test in the lab that the value is still there after step 3. Never configure different values in v1 and v2 at the same time, the result then depends on which policy wins on the device.
- **Troubleshooting "Command error, check your command query for any syntax error or concurrency issues with running commands on the storage".** In the lab this came from a third copy of the same ADMX in the tenant. It can also show up while another upload or delete is still running. Delete the extra copies and the failed upload, wait until they are gone from the list, then upload one file at a time.
- **For small vendor updates, the delta option is more pragmatic.** If the vendor only adds one or two policies, import them as a delta ADMX (option 3) and skip the migration.
- **Check the Settings Catalog first.** Intune already has many ADMX built in, for example Google Chrome, Microsoft Edge and Office. These get updated by Microsoft, so you never have this problem with them.
- **Don't import Windows' own ADMX files** from `C:\Windows\PolicyDefinitions` to configure them. Use the Settings Catalog. Import them only when another ADMX needs them as a dependency.
- **Microsoft documentation:** [Import custom ADMX and ADML administrative templates into Microsoft Intune](https://learn.microsoft.com/intune/device-configuration/settings-catalog/import-custom-admx-templates#replace-existing-admx-files)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
