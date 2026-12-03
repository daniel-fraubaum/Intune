# 🔧 EnsureServicesRunning

Some Windows services must run for a feature to work, and every now and then a tool, a tuning script or a user sets them to Manual or Disabled. This remediation checks a list of services and makes sure each one has the expected startup type and is running.

The list is a parameter, so you can use one package for one service or several services at once. The default example is the Windows Update service (`wuauserv`).

## ✨ Features

- Checks any number of services in one package, with **Automatic** or **Automatic (Delayed Start)** per service
- Sets the startup type with `sc.exe`, so the Service Control Manager applies it right away, no restart needed
- Starts the service and waits up to 30 seconds until it runs
- Lists every service that doesn't match in the detection output
- Exit `1` if one service could not be fixed, so failures show up in Intune as failed
- Services that don't exist on a device are skipped by default

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Detect | Checks for each service whether it exists. Missing services are skipped or reported, depending on `$IgnoreMissing` |
| 2 | Detect | Reads `Start` and `DelayedAutostart` of the service and compares them with the expected startup type |
| 3 | Detect | Checks that the service is running. Exit `0` if all services match, exit `1` with a list of the differences |
| 4 | Remediate | Runs `sc.exe config <name> start= auto` or `start= delayed-auto` per service |
| 5 | Remediate | Starts the service if it isn't running and waits for the status **Running** |
| 6 | Remediate | Exit `0` if all services are fixed, exit `1` with the errors otherwise |

| Startup type | `Start` | `DelayedAutostart` | `sc.exe` |
|---|---|---|---|
| Automatic | `2` | `0` or missing | `start= auto` |
| Automatic (Delayed Start) | `2` | `1` | `start= delayed-auto` |

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 or Windows 11 |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$Services` | Both | `wuauserv`, Automatic | List of services with `Name` (service name, not display name) and `StartupType` (`Automatic` or `AutomaticDelayedStart`). Must be the same in both scripts |
| `$IgnoreMissing` | Both | `$true` | `$true` = skip services that don't exist on the device, `$false` = report them as not compliant / failed. Must be the same in both scripts |

Example with several services:

```powershell
$Services = @(
    @{ Name = "wuauserv";    StartupType = "Automatic" }
    @{ Name = "SCPolicySvc"; StartupType = "AutomaticDelayedStart" }
    @{ Name = "Spooler";     StartupType = "Automatic" }
)
```

Get the service name with `Get-Service -DisplayName "*Update*"`, the `Name` column is the one you need.

## 🚀 Deployment

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Detection script file | `EnsureServicesRunning_Detection.ps1` |
| Remediation script file | `EnsureServicesRunning_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Device groups |
| Schedule | Daily |

Use one package per purpose (for example one for Windows Update, one for a line-of-business agent), so the remediation name in Intune tells you what failed.

## 🧪 Testing

1. Set a test service to Manual and stop it in an elevated PowerShell:

   ```powershell
   Set-Service -Name wuauserv -StartupType Manual
   Stop-Service -Name wuauserv -Force
   ```

2. Run `EnsureServicesRunning_Detection.ps1`. It returns `Not compliant: wuauserv startup type is Manual; wuauserv is Stopped`.
3. Run `EnsureServicesRunning_Remediation.ps1`. It returns `Remediation applied: wuauserv (Automatic, Running)`.
4. Check the service:

   ```powershell
   Get-Service -Name wuauserv | Select-Object Name, StartType, Status
   ```

   It shows `Automatic` and `Running`.
5. Run the detection again. It returns `Compliant`.

## 📝 Logging

The scripts write no log file. The output is in the Intune admin center, device status of the remediation (pre-remediation detection output and remediation output).

| Exit code | Meaning |
|---|---|
| `0` | Detect: all services match. Remediate: all services fixed |
| `1` | Detect: at least one service doesn't match. Remediate: at least one service could not be configured or started |

## ⚠️ Good to know

- **Check the default first.** Many services are **Manual (Trigger Start)** by design, `wuauserv` too. Windows starts them when needed and stops them when idle. Forcing Automatic works, but such a service may stop again on its own and show up as not compliant the next day. Use this package for services that really must run all the time, or accept that the remediation starts them again.
- **Update management.** If Windows Update for Business, Autopatch or another tool manages updates, setting `wuauserv` to Automatic doesn't hurt, but it is rarely needed. A disabled `wuauserv` is the real problem, and that is what this package fixes.
- **Protected services.** Some services can't be changed, even as SYSTEM (for example Defender services protected by tamper protection). The remediation reports them as failed.
- **Disabled by policy.** If a policy (Settings Catalog **System Services**, GPO) sets a service to Disabled, the policy and the remediation fight. Fix the policy instead.
- **Dependencies.** `Start-Service` starts required services too. If a dependency is disabled, the start fails and the output shows the error.

## 📚 References

- [Blog: Using Intune Remediations to ensure Windows services are set to Automatic and running](https://headsinthecloud.blog/2025/11/12/using-intune-remediations-to-ensure-windows-services-are-set-to-automatic-and-running/)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
