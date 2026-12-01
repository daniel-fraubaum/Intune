# 🔁 UpdateImportedADMX

Intune has no update button for imported ADMX files. When a vendor ships a new version, the upload fails because Intune already knows the file. Renaming the file does not help.

This script makes the new version importable next to the old one. In your existing profile you then see every setting twice, the new one marked with `(v2)`, and you switch over setting by setting.

![Old and new settings side by side in the existing profile](./images/side-by-side.png)
*Firefox in my lab: old settings and the new version (here `v6`) directly below each other.*

## 🚀 How to update an imported ADMX

1. **Create the v2 files** with the script.
2. **Import them** into Intune next to the old version.
3. **Switch the settings** in your existing profile from old to `(v2)`.
4. **Delete the old ADMX.**

### 1️⃣ Create the v2 files

```powershell
.\Set-AdmxNamespaceVersion.ps1 -AdmxPath ".\firefox.admx" -AdmlPath ".\en-US\firefox.adml" -Version 2
```

You get `firefox_v2.admx` and `firefox_v2.adml` in a `v2` subfolder. Your original files stay untouched.

Next vendor update: same command with `-Version 3`.

### 2️⃣ Import into Intune

**Devices** > **Configuration** > **Import ADMX** > **Import**, upload `firefox_v2.admx` and `firefox_v2.adml`, wait for **Available**.

> [!IMPORTANT]
> **Only two versions of the same ADMX at a time: old and new.** A third copy fails with a generic error (see [Troubleshooting](#-troubleshooting)). Delete older versions and failed uploads first and upload one file at a time.

### 3️⃣ Switch the settings in your profile

Open your existing profile. Old and new settings show up directly below each other, the new ones end with `(v2)`.

1. Search for `(v2)` and set every v2 setting to the **same value** as the old one. Save, sync a test device.
2. Set the old settings (without `(v2)`) to **Not configured**. Save, sync again.
3. Check on the test device that the values are still there, for example with `reg query "HKLM\Software\Policies\Mozilla\Firefox" /s`.

### 4️⃣ Delete the old ADMX

Once no profile uses the old settings any more, delete the old ADMX under **Import ADMX**.

## ⚠️ Good to know

- **Profiles don't switch on their own.** Importing v2 changes nothing in your profiles until you do step 3.
- **Old and v2 write the same registry values.** Never configure different values in both at the same time.
- **Dependencies:** Some ADMX need another ADMX first, for example Firefox needs `mozilla.admx`. Only version the file you update (`firefox.admx`), not the one it depends on. The script lists the dependencies.
- **Check the Settings Catalog first.** Chrome, Edge, Office and many more are built into Intune and updated by Microsoft. There you never have this problem.
- **Limits:** max. 20 imported ADMX, max. 1 MB per file, only `en-US`, no `comboBox` settings. The script warns about size and comboBox.

## 🩺 Troubleshooting

**Upload fails with:**

```
Command error, check your command query for any syntax error or concurrency issues with running commands on the storage
```

In my lab this came from a **third copy** of the same ADMX in the tenant. It can also happen while another upload or delete is still running. Delete the extra copies and the failed upload, wait until they are gone from the list, then upload again.

**Upload fails with a namespace error:** you uploaded the vendor file without the script. Run the script first.

## ⚙️ What the script changes

Intune identifies an ADMX by the **namespace** inside the file, not by the file name:

```xml
<target prefix="firefox" namespace="Mozilla.Policies.Firefox" />
```

The script changes exactly two things:

| File | Change | Why |
|---|---|---|
| ADMX | Namespace gets `.v2`, for example `Mozilla.Policies.Firefox.v2` | Intune accepts it as a new file |
| ADML | Every policy name gets ` (v2)`, for example `Allowed Sites (v2)` | You can tell old and new apart in the profile |

Everything else stays byte for byte the same. Categories are not renamed on purpose, so old and new settings stay in the same folder next to each other. With `-KeepDisplayNames` the ADML is copied without the `(v2)` names.

To do it by hand: change the `namespace` attribute, add ` (v2)` to the policy names in the ADML, rename both files.

## 🧩 Other ways to update

- **Delete and re-import:** delete all profiles that use the ADMX, delete the ADMX, import the new one, rebuild the profiles. Only worth it in a lab or for one small profile.
- **Delta ADMX:** if the vendor only adds one or two policies, put just those into a small extra ADMX with its own namespace. Old ADMX and profiles stay as they are. See [`Examples/3-Delta`](./Examples/3-Delta).

## 📁 Files

| File | What it is |
|---|---|
| [`Set-AdmxNamespaceVersion.ps1`](./Set-AdmxNamespaceVersion.ps1) | The script (Windows PowerShell 5.1 or PowerShell 7) |
| [`Examples/1-Original`](./Examples/1-Original) | Fictional "Contoso App" 1.0, the version that is already imported |
| [`Examples/2-NewNamespace`](./Examples/2-NewNamespace) | Contoso App 1.1 as v2, with one new setting |
| [`Examples/3-Delta`](./Examples/3-Delta) | Only the new setting of Contoso App 1.1 as a delta ADMX |
| [`Tests`](./Tests) | Pester tests for the script |

The Contoso examples import into any test tenant as they are, no other ADMX needed.

### Running the tests

```powershell
Invoke-Pester -Path .\Tests -Output Detailed
```

Needs Pester 5 or newer. The Firefox tests download the templates from [mozilla/policy-templates](https://github.com/mozilla/policy-templates) and are skipped without internet.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
