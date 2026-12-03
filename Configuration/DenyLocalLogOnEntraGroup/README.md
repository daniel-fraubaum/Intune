# 🚫 DenyLocalLogOnEntraGroup

On a Microsoft Entra joined device every user of the tenant can sign in by default. Blocking a group sounds easy: put the Entra group into **Deny Local Log On** and done. It doesn't work. User rights are checked against the SIDs in the user's sign-in token, and **Entra group SIDs are not in that token**. A group SID (`S-1-12-1-…`) in a user right never matches.

Windows only evaluates Entra groups when they are members of one of the **six built-in local groups**: Administrators, Users, Guests, Power Users, Remote Desktop Users and Remote Management Users. That is the trick here: put the Entra group into the local **Guests** group, and deny local log on to **Guests**. Members of the Entra group get `BUILTIN\Guests` in their token at sign-in, and the deny right matches.

Two policies, no script.

## ✨ Features

- Blocks interactive sign-in for all members of one Entra group on Entra joined devices
- No script, no remediation, only two Intune policies
- Group membership is managed in Entra ID, add a user to block, remove to allow again
- The default stays intact: the local Guest account is still denied, because it is a member of Guests
- Also blocks **Run as different user** for those accounts

## ⚙️ How it works

| Step | Where | What happens |
|---|---|---|
| 1 | Policy 1 | The Entra group SID is added to the local group **Guests** (`S-1-5-32-546`) with the action **Update**. Existing members stay |
| 2 | Policy 2 | The user right **Deny Local Log On** is set to `*S-1-5-32-546` (Guests) |
| 3 | Sign-in | Windows checks whether the user is a member of the Entra groups configured in local groups. Members get `BUILTIN\Guests` in the token |
| 4 | Sign-in | Deny Local Log On matches Guests, the sign-in is blocked |

### Why not an allow list

The other direction (replace the local **Users** group with one Entra group and set **Allow Local Log On** to Administrators and Users) works too, but I don't use it:

- `Authenticated Users` and `INTERACTIVE` must be removed from **Users**, otherwise everybody can still sign in.
- Without these default members, admins with UAC get a **blank desktop**, because their filtered token can't start `explorer.exe`. Every admin SID (Entra roles, admin groups, LAPS account) would have to be in **Users** as well. Local groups can't contain other local groups, so every SID must be added one by one.
- Many file system and registry permissions are based on **Users**. One mistake locks out everyone.

To block a group, **Guests** is the smaller change with the smaller risk.

## 📋 Requirements

| Requirement | Details |
|---|---|
| Windows | Windows 10 20H2 or later, Windows 11 |
| Join type | Microsoft Entra joined (Entra groups in local groups are not supported on hybrid joined or registered devices) |
| Group | Entra security group, assigned or dynamic. I keep it flat, no nested groups |
| Intune | Endpoint security (Account protection) and Settings Catalog |

## 🔑 Get the group SID

Entra groups are added to local groups by their **SID**, not by name. Three ways:

| Way | How |
|---|---|
| **Users** picker in Account protection | Select the Entra group in the picker, Intune resolves the SID. Works for Entra joined devices only |
| SID converter | Paste the group's **Object ID** into my [Entra ID SID Converter](https://headsinthecloud.blog/entra-id-sid-converter/) and copy the `S-1-12-1-…` SID |
| Microsoft Graph | `GET https://graph.microsoft.com/v1.0/groups/{object-id}?$select=securityIdentifier` |

You need the SID for the **Manual** selection type and for the XML template (custom OMA-URI).

## 🚀 Deployment

### Policy 1: Entra group into Guests

Intune admin center > **Endpoint security** > **Account protection** > **Create Policy** > Platform **Windows** > Profile **Local user group membership**

| Setting | Value |
|---|---|
| Local group | **Guests** |
| Group and user action | **Add (Update)** |
| User selection type | **Users** (pick the Entra group) or **Manual** (enter the group SID) |
| Selected user(s) | The Entra group whose members must not sign in |
| Assignment | Device groups |

> ⚠️ **Only one local group membership policy per device.** If you already manage the local Administrators with this profile (or with the LocalUsersAndGroups CSP), add the Guests rule **to the same policy**. Several policies for the same group create a conflict in Intune, and **Replace** always beats **Update**.

Alternative as custom profile: Devices > Configuration > Create > Templates > **Custom**

| Setting | Value |
|---|---|
| OMA-URI | `./Device/Vendor/MSFT/Policy/Config/LocalUsersAndGroups/Configure` |
| Data type | String (XML) |
| Value | Content of [`LocalUsersAndGroups.xml`](./LocalUsersAndGroups.xml) with your group SID |

### Policy 2: Deny Local Log On for Guests

Intune admin center > **Devices** > **Configuration** > **Create** > Windows 10 and later > **Settings catalog**

| Setting | Value |
|---|---|
| Category | **User Rights** |
| Setting | **Deny Local Log On** |
| Value | `*S-1-5-32-546` |
| Assignment | Same device groups as policy 1 |

Always use the **SID**, not the name. The name of the Guests group is localized (`Gäste` on German clients), and name lookups fail there.

The setting replaces the whole list of the user right. The Windows default only contains the local **Guest** account, which is a member of Guests, so it stays covered.

## 🧪 Testing

1. Assign both policies to a test device and sync it.
2. Check the local group on the device:

   ```
   net localgroup Guests
   ```

   The Entra group shows as its SID (`S-1-12-1-…`).
3. Check the user right in an elevated prompt:

   ```
   secedit /export /cfg C:\Temp\secpol.inf /areas USER_RIGHTS
   findstr SeDenyInteractiveLogonRight C:\Temp\secpol.inf
   ```

   The line contains `*S-1-5-32-546`.
4. Add a test user to the Entra group. Group changes reach the device with the next PRT, which can take up to 4 hours. To speed it up on a device where the test user is signed in, run `dsregcmd /refreshprt` and sign out.
5. Try to sign in with the test user. Windows shows **The sign-in method you're trying to use isn't allowed**.
6. Sign in with a user who is not in the group. It works. `whoami /groups` shows no `BUILTIN\Guests`.
7. Remove the test user from the Entra group, wait for the next PRT and sign in again. It works.

## ⚠️ Good to know

- **Not documented by Microsoft as a scenario.** Each piece is documented (Entra groups in Guests are evaluated, Deny Local Log On for Guests), the combination is not. Test it in a pilot before rolling it out.
- **Remote Desktop is not covered.** Entra groups added with the LocalUsersAndGroups policy don't apply to remote desktop connections, and **Deny Remote Desktop Services Log On** is a separate user right anyway.
- **Delay.** Group changes apply with the next PRT, up to 4 hours. A user who is already signed in keeps the session.
- **PIN sign-in.** A blocked Windows Hello PIN sign-in can show a generic "wrong user name or PIN" message, which confuses users. Tell the service desk.
- **Admins.** Test with a user who is in the deny group **and** local admin. Deny normally wins, but verify it in your environment.
- **Keep a way in.** Make sure the Windows LAPS account works before you assign the policies broadly. A wrong group in Deny Local Log On can lock out everyone.
- **No nesting.** I keep the deny group flat with users as direct members. Fewer surprises, easier to audit.
- **Group limit.** Windows evaluates up to 20 Entra groups configured in local groups per device. Count all Entra groups you put into Administrators, Guests and the other built-in groups.

## 📚 References

- [Policy CSP - LocalUsersAndGroups](https://learn.microsoft.com/windows/client-management/mdm/policy-csp-localusersandgroups#configure)
- [Policy CSP - UserRights](https://learn.microsoft.com/windows/client-management/mdm/policy-csp-userrights)
- [Account protection policy in Intune (Local user group membership)](https://learn.microsoft.com/intune/device-configuration/endpoint-security/account-protection#manage-local-groups-on-windows-devices)
- [Manage local administrators on Microsoft Entra joined devices](https://learn.microsoft.com/entra/identity/devices/assign-local-admin#manage-administrator-privileges-using-microsoft-entra-groups)

## 👤 Author

**Daniel Fraubaum**  
Blog: [headsinthecloud.blog](https://headsinthecloud.blog)  
LinkedIn: [daniel-fraubaum](https://www.linkedin.com/in/daniel-fraubaum-b352ba1aa/)

Use at your own risk. Test in a pilot group before rolling out broadly.
