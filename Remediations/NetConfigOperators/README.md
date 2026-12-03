# 🔌 NetConfigOperators

Some users need to change the IP address or other network adapter settings on their device, without being local administrators. Windows has a built-in local group for exactly that: **Network Configuration Operators** (`S-1-5-32-556`).

On Microsoft Entra joined devices, there is no direct way to fill this group with an Entra group:

- The Intune profile **Local user group membership** only offers the six built-in groups Administrators, Users, Guests, Power Users, Remote Desktop Users and Remote Management Users.
- You can add an Entra group SID to any local group with a custom OMA-URI, but Windows only evaluates Entra group SIDs at sign-in for those six groups. In all other groups, the Entra group has no effect.
- Entra group SIDs are not in the user's sign-in token, so a script on the device can't check if the user is in an Entra group.

This package solves it with two remediations. **Grant** adds the signed-in user by user SID, and the Intune assignment decides on which devices and for which users. **Cleanup** removes users again when Grant no longer runs for them.

📦 **Download:** [`NetConfigOperators.zip`](./NetConfigOperators.zip) contains all 4 scripts of this package.

## ✨ Features

- Adds the signed-in Entra user by SID to **Network Configuration Operators**, works on every Windows language
- Two assignment options: an Entra **device group** (every Entra user who signs in on these devices gets the right) or an Entra **user group** plus an assignment filter for the allowed devices
- Writes a marker with a UTC timestamp for every user it adds
- Cleanup only removes users that Grant added, members added by someone else stay untouched
- Skips devices with more than one signed-in user, so the wrong user never gets the right
- Only Entra users by default, local accounts are ignored
- Logs every change to the IME log folder, so the log is part of **Collect diagnostics**

## ⚙️ How it works

| Step | Script | What happens |
|---|---|---|
| 1 | Grant Detect | Finds the signed-in Entra user (owner of `explorer.exe`). Exit `0` if nobody or more than one user is signed in |
| 2 | Grant Detect | Exit `1` if the user isn't a member, or if the marker is older than `$MarkerRefreshHours`. Exit `0` if the user is a member without marker (managed outside this package) |
| 3 | Grant Remediate | Adds the user by SID and creates or refreshes the marker |
| 4 | Cleanup Detect | Exit `1` if a marker is older than `$MaxMarkerAgeDays` |
| 5 | Cleanup Remediate | Removes these users from the group and deletes their marker |

| Registry key | Value | Type | Data |
|---|---|---|---|
| `HKLM\SOFTWARE\CompanyName\NetConfigOperators` | User SID, e.g. `S-1-12-1-...` | `REG_SZ` | Last time Grant ran for this user, UTC, ISO 8601 |

### Choose the assignment

| Option | Assign Grant to | Who gets the right | When to use |
|---|---|---|---|
| **A: Device based** | Entra **device group** of the allowed devices, maintained by hand | **Every** Entra user who signs in on one of these devices | The right belongs to the device, for example service, lab or workshop devices. The simplest option |
| **B: User based** | Entra **user group** of the allowed users, plus an assignment filter for the allowed devices | Only users of the group, and only on the devices in the filter | Only certain users may get the right. Without the filter, they would get it on every device they sign in to |

The scripts are the same for both options, only the Intune assignment is different.

One Grant remediation can be assigned to several device groups. Create one Grant per site (for example **NetConfigOperators Grant Vienna** with the device group of Vienna) only if you want to see the status per site in the Intune admin center.

### How the cleanup works

Grant only runs where the assignment applies, and refreshes the marker on every run while the user is signed in.

When a device leaves the device group (option A), or a user leaves the user group or a device leaves the filter (option B), Grant stops running for that user on that device. The marker gets older, and after `$MaxMarkerAgeDays` Cleanup removes the user from the group. The right is gone at the next sign-in.

With option A, a user who no longer signs in on the device also loses the right after `$MaxMarkerAgeDays`.

### Why a remediation

| Option | Why not |
|---|---|
| Local user group membership profile | Network Configuration Operators isn't in the list of supported groups |
| Custom OMA-URI with an Entra group SID | Windows only evaluates Entra group SIDs for the six built-in groups |
| Custom OMA-URI with single users | Works, but every user change means a policy change. Only one LocalUsersAndGroups policy per device is allowed |
| Check the Entra group on the device | Entra group SIDs aren't in the user's token |

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 11, Microsoft Entra joined |
| PowerShell | Windows PowerShell 5.1, 64-bit |
| Context | SYSTEM |
| Intune | Remediations license, Entra device group (option A) or Entra user group plus assignment filter (option B) |

## 🔧 Configuration

| Parameter | Script | Default | Description |
|---|---|---|---|
| `$GroupSid` | All | `S-1-5-32-556` | SID of the local group. The name is resolved from the SID, so it works on every language |
| `$CompanyName` | All | `CompanyName` | Your company name, used for the marker key. Must be the same in all scripts |
| `$MarkerPath` | All | `HKLM:\SOFTWARE\$CompanyName\NetConfigOperators` | Where the markers are stored, built from `$CompanyName`. Must be the same in all scripts |
| `$OnlyEntraUsers` | Grant | `$true` | Only signed-in users with an Entra SID (`S-1-12-1-...`) get the right |
| `$MarkerRefreshHours` | Grant Detect | `20` | Refreshes the marker when it's older than this |
| `$MaxMarkerAgeDays` | Cleanup | `14` | Removes users whose marker is older than this |
| `$LogFile` | Remediate scripts | `NetConfigOperators.log` in the IME log folder | Log file, both remediations write to the same file |

Choose `$MaxMarkerAgeDays` generously. A user who doesn't sign in to the device for longer than this is removed, and gets the right back one sign-in after the next Grant run.

## 🚀 Deployment

### 1. Grant remediation

Intune admin center > **Devices** > **Scripts and remediations** > **Remediations** > **Create**

| Setting | Value |
|---|---|
| Name | NetConfigOperators Grant |
| Detection script file | `NetConfigOperators_Grant_Detection.ps1` |
| Remediation script file | `NetConfigOperators_Grant_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | Option A: **Entra device group** of the allowed devices<br>Option B: **Entra user group** of the allowed users |
| Filter | Option A: none<br>Option B: **Include filtered devices in assignment**, the filter below |
| Schedule | Hourly |

**Option B only, assignment filter for the allowed devices:** Intune admin center > **Tenant administration** > **Filters** > **Create** > **Managed devices**, platform **Windows**:

```
(device.deviceName -in ["PC-0001", "PC-0002", "PC-0003"])
```

Add or remove device names here when the list of allowed devices changes.

### 2. Cleanup remediation

| Setting | Value |
|---|---|
| Name | NetConfigOperators Cleanup |
| Detection script file | `NetConfigOperators_Cleanup_Detection.ps1` |
| Remediation script file | `NetConfigOperators_Cleanup_Remediation.ps1` |
| Run this script using the logged-on credentials | No (SYSTEM) |
| Enforce script signature check | No |
| Run script in 64-bit PowerShell | Yes |
| Assignment | **All devices** (Windows), devices without markers do nothing |
| Schedule | Daily |

## 🧪 Testing

1. Sign in with an allowed user on an allowed device.
2. Run `NetConfigOperators_Grant_Remediation.ps1` as SYSTEM, for example with `psexec -s -i powershell.exe`.
3. Check the group and the marker:

   ```
   net localgroup "Network Configuration Operators"
   reg query "HKLM\SOFTWARE\CompanyName\NetConfigOperators"
   ```

   On a German Windows, the group is called **Netzwerkkonfigurations-Operatoren**.
4. Sign out and in again, then run `whoami /groups`. The group **BUILTIN\Network Configuration Operators** shows up.
5. Open **Control Panel** > **Network Connections** and change the IPv4 settings of an adapter. It works without an admin prompt.
6. To test the cleanup, set the marker of the user to an old date and run `NetConfigOperators_Cleanup_Remediation.ps1` as SYSTEM:

   ```
   reg add "HKLM\SOFTWARE\CompanyName\NetConfigOperators" /v <UserSID> /t REG_SZ /d "2020-01-01T00:00:00.0000000Z" /f
   ```

## 📝 Logging

Both remediation scripts write to `%ProgramData%\Microsoft\IntuneManagementExtension\Logs\NetConfigOperators.log`, with one rotated `.old` file. The detection output is in the Intune admin center, device status of each remediation.

| Exit code | Meaning |
|---|---|
| `0` | Grant Detect: member with fresh marker, managed outside this package, or no single signed-in Entra user. Cleanup Detect: no outdated markers. Remediate: done |
| `1` | Grant Detect: not a member or marker outdated. Cleanup Detect: outdated markers found. Remediate: failed |

## ⚠️ Good to know

- **Sign-in needed.** A new member gets the right at the next sign-in, a removed member loses it at the next sign-in. Lock and unlock isn't enough.
- **Delay when removing.** Removing a user takes the Intune group update, plus `$MaxMarkerAgeDays`, plus the next sign-in. For a right that has to be gone at once, this package is too slow.
- **Grant needs a signed-in user.** The marker is only refreshed while the user is signed in when Grant runs. That's why Grant runs hourly and the cleanup waits for days.
- **More than one user signed in.** Grant does nothing then, so a second session (fast user switching) can't get the right by accident.
- **Option A gives the right to everyone on the device.** Also to a colleague who signs in only once, until `$MaxMarkerAgeDays` after the last sign-in. Use option B if that's not wanted.
- **Members added by hand stay.** Users in the group without a marker are never removed by Cleanup.
- **The group is powerful.** Network Configuration Operators can change TCP/IP settings and release or renew addresses. In January 2025 Microsoft fixed a privilege escalation from this group to SYSTEM. Keep the devices patched and give the right only to users who need it.

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
