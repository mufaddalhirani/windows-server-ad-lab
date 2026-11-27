# Windows Server AD Lab Build Checklist

**Status:** Scaffold ready — VM build pending  
**Owner:** Mufaddal Hirani

Every step below is planned. Mark an item complete only after observing the result and recording appropriate evidence. `lab.local`, `LAB`, and the `10.0.10.0/24` addresses are examples, not required production values.

## 0. Prepare the isolated host

- [ ] Confirm VirtualBox is installed and the host has sufficient free disk and memory.
- [ ] Obtain an authorized Windows Server 2025 Evaluation ISO and verify its published checksum from a trusted source.
- [ ] Review the evaluation license and expiry implications. Do not store product keys in this repository.
- [ ] Confirm `10.0.10.0/24` does not overlap a host or VPN network that will be reachable during the build.
- [ ] Create a VirtualBox Internal Network named `AD-Lab`.
- [ ] Plan an offline evidence folder outside this repository and an encrypted backup location.
- [ ] Disable shared clipboard, drag-and-drop, and shared folders on both VMs unless explicitly needed.

## 1. Create DC01

- [ ] Create a VM named `DC01` with 2 vCPUs, 4 GB RAM, and an approximately 60 GB dynamically allocated disk as starting values.
- [ ] Attach only Adapter 1 to `AD-Lab`; record its MAC address.
- [ ] Attach the Windows Server 2025 Evaluation ISO and install Desktop Experience on a clean virtual disk.
- [ ] Set a strong, lab-only local Administrator password interactively. Never save it in a script or document.
- [ ] Sign in, install only trusted Guest Additions if required, and disable automatic sleep that would interrupt unattended tests.
- [ ] Confirm the virtual NIC is connected and note its actual interface alias, commonly `Ethernet`.
- [ ] Set the hostname to `DC01` using System Properties or `Rename-Computer -NewName 'DC01' -Restart`, then restart.
- [ ] Confirm `hostname` returns `DC01` and capture a sanitized screenshot.

## 2. Create MEMBER01 before domain join

- [ ] Create a second clean VM named `MEMBER01` with the same starting resource values.
- [ ] Attach only Adapter 1 to `AD-Lab`; record its MAC address.
- [ ] Install Windows Server 2025 Evaluation and set a separate lab-only local Administrator password interactively.
- [ ] Rename the standalone server to `MEMBER01` and restart.
- [ ] Leave it in a workgroup for now. Do not join the domain until DC01 is healthy.

## 3. Configure DC01 networking and DNS prerequisites

- [ ] Open the IPv4 properties of the internal NIC and disable DHCP.
- [ ] Set IP `10.0.10.10`, mask `255.255.255.0`, and no default gateway.
- [ ] Set preferred DNS to `10.0.10.10`. Optionally add `127.0.0.1` as an alternate for local diagnostics.
- [ ] Confirm there is no unintended default route, second NIC, bridge, or internet path.
- [ ] Run `ipconfig /all`, `Get-NetIPAddress`, and `Get-DnsClientServerAddress`; save sanitized output as evidence.
- [ ] Confirm host time is correct and consistent with MEMBER01 before continuing.

## 4. Install and promote AD DS on DC01

- [ ] Take a VM snapshot named `Before AD DS promotion`.
- [ ] In an elevated PowerShell session, install the role and management tools:

  ```powershell
  Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
  ```

- [ ] Confirm the command reports `Success: True` before promotion.
- [ ] Choose the final example values deliberately. For a new isolated lab, the following example creates one forest with one domain:

  ```powershell
  $safeModePassword = Read-Host 'Enter a new DSRM password' -AsSecureString
  Install-ADDSForest `
    -DomainName 'lab.local' `
    -DomainNetbiosName 'LAB' `
    -SafeModeAdministratorPassword $safeModePassword `
    -InstallDns
  $safeModePassword = $null
  ```

- [ ] Do not add `-Force` until the prerequisites and example names have been reviewed. Promotion installs DNS and may warn about delegation; continue only if this is an isolated root domain.
- [ ] Store the DSRM password in an approved offline password manager or sealed lab record, never in this repository.
- [ ] Allow the automatic restart. If promotion does not restart automatically, restart manually and inspect the promotion result.
- [ ] Sign in with the new domain account and confirm DC01 reports the expected domain.
- [ ] Create the `10.0.10.0/24` reverse lookup zone if planned and verify dynamic PTR registration.
- [ ] Confirm the forest/domain names, NetBIOS name, and domain functional level. Keep the default level unless there is a documented reason to change it.

## 5. Configure MEMBER01 static networking

- [ ] Set IP `10.0.10.20`, mask `255.255.255.0`, and no default gateway.
- [ ] Set preferred DNS to `10.0.10.10`; do not use a public resolver.
- [ ] Confirm there is no alternate NIC, default route, or accidental internet connectivity.
- [ ] Test name resolution from MEMBER01:

  ```powershell
  Resolve-DnsName 'DC01.lab.local'
  Resolve-DnsName '_ldap._tcp.dc._msdcs.lab.local' -Type SRV
  ```

- [ ] Confirm the returned address is `10.0.10.10` before attempting the domain join.

## 6. Verify DC01 before adding objects

- [ ] Confirm the ActiveDirectory module loads without error.
- [ ] Run `dcdiag` and review every failure; do not ignore DNS or replication warnings.
- [ ] Run `repadmin /replsummary`; with one DC, confirm it has no unexpected replication partners or errors.
- [ ] Confirm the AD-integrated zone exists and permits secure dynamic updates.
- [ ] Confirm A, PTR if configured, and LDAP/Kerberos SRV records are present.
- [ ] Confirm `Get-ADDomainController -Filter *` returns DC01 and `Get-ADDomain` returns the intended forest/domain.
- [ ] Resolve or document any issue before creating users, joining MEMBER01, or applying GPOs.

## 7. Create the OU and group structure

- [ ] Create an OU structure such as `Lab-Domain` containing `Lab-Admins`, `Lab-Users`, `Lab-Groups`, `Lab-Servers`, and `Lab-Workstations`.
- [ ] Keep domain defaults and built-in containers intact. Do not move or delete them.
- [ ] Create security groups such as `Lab-Users`, `Lab-TestUsers`, and `Lab-Admins`.
- [ ] Add the dedicated lab administrator to `Lab-Admins`; do not make routine test users Domain Admins.
- [ ] Document each OU path and group purpose. Record actual distinguished names after creation.
- [ ] Disable the built-in Guest account if it is not required; do not use it for testing.

## 8. Create lab-only test users

- [ ] Preview an account with the supplied script and check the SamAccountName, display name, UPN suffix, OU, and reset-at-logon setting:

  ```powershell
  .\scripts\New-LabUser.ps1 `
    -SamAccountName 'lab.user01' `
    -DisplayName 'Lab User 01' `
    -OUPath 'OU=LabUsers,OU=Lab-Domain,DC=lab,DC=local'
  ```

- [ ] Run the same command with `-WhatIf`. It must not create an account.
- [ ] Supply a temporary password only through `Read-Host -AsSecureString`; do not type it into a command-line argument or save it in a file.
- [ ] Confirm the exact user identity, then execute with `-ConfirmCreate`. Record the command outcome but not the password.
- [ ] Add the test user to `Lab-TestUsers` and `Lab-Users` as appropriate.
- [ ] Sign in once as the test user, complete the forced password change, and set a different lab-only password interactively.
- [ ] Verify with `Get-ADUser` and group-membership queries. Delete or disable test accounts at the end of the lab if they are no longer needed.

## 9. Join MEMBER01 to the domain

- [ ] Take a VM snapshot named `Before MEMBER01 domain join`.
- [ ] From MEMBER01, confirm DNS still resolves DC01 and the clock is synchronized.
- [ ] Use System Properties to join `lab.local`, or use an elevated PowerShell example:

  ```powershell
  Add-Computer `
    -DomainName 'lab.local' `
    -Credential (Get-Credential) `
    -Restart
  ```

- [ ] Use the delegated lab join account or lab administrator when prompted. Never put credentials in the command text.
- [ ] Restart and sign in with a domain test account, not only the cached local Administrator account.
- [ ] Move the MEMBER01 computer object into `OU=LabWorkstations,OU=Lab-Domain,DC=lab,DC=local` if that OU exists.
- [ ] Confirm MEMBER01 appears in AD DS and that its DNS A/PTR records are correct.

## 10. Configure Group Policy objects

- [ ] Create a share such as `\\DC01\LabShare` with a harmless test file. Grant `Lab-TestUsers` read/share access and record the effective NTFS permissions.
- [ ] Create `LAB-Logon-Banner` and link it to the member-computer OU. Configure message title/text only; avoid confidential or misleading content.
- [ ] Create `LAB-Mapped-Drive` and link it to the test-user OU. Configure a user drive map for drive `M:` to `\\DC01\LabShare`, using `Create` and no embedded credentials.
- [ ] Apply group-based security filtering to `Lab-TestUsers` for the mapped-drive GPO. Keep `Authenticated Users` read/apply access only if the intended design requires it.
- [ ] Create `LAB-USB-Restriction` as a separately linked, easily reversible GPO. Restrict only the approved removable-storage device class/instance needed for the exercise.
- [ ] Record a rollback: unlink the USB GPO or set it to **Not Configured**, then run `gpupdate /force` and reboot the test client.
- [ ] Confirm no policy is linked at the domain root unless there is a documented reason. Broad application increases the risk of locking out the lab.
- [ ] Review [gpo-tests.md](gpo-tests.md) before enforcement.

## 11. Refresh and validate policy

- [ ] On MEMBER01, run `gpupdate /force` from an elevated prompt and confirm both user and computer policy refresh succeeded.
- [ ] Sign out and sign in as the test user. Reboot if computer policy, device restrictions, or drive mapping has not refreshed.
- [ ] Run `gpresult /r` and `rsop.msc`; confirm the expected GPOs are applied and no unexpected policy wins by precedence.
- [ ] Execute each test in [gpo-tests.md](gpo-tests.md), recording expected and observed results separately.
- [ ] Inspect Group Policy operational logs if a setting is absent. Check link, security filtering, WMI filtering, loopback processing, and GPO status.
- [ ] Do not weaken domain-wide security merely to make a test pass. Scope changes to the test user/computer.

## 12. Run read-only domain verification

- [ ] Run `scripts/Verify-Domain.ps1` on DC01 and MEMBER01 using the actual domain name and DNS address.
- [ ] Review every PASS/WARN/FAIL line. A WARN is not a pass and a failed check must be explained or corrected.
- [ ] Confirm DC01 and MEMBER01 appear in the computer inventory and test users appear in the user inventory.
- [ ] Confirm the GPO-result check lists only expected policies. A missing GroupPolicy module or permission error must be recorded, not hidden.
- [ ] Save sanitized output as evidence; the script itself does not write files or change the directory.

## 13. Back up and prove recoverability

- [ ] Install Windows Server Backup and its command-line tools if not already present.
- [ ] Back up DC01 **System State** to an approved encrypted external destination. Record the destination, date, and job result without exposing credentials.
- [ ] Use `Backup-GPO` for each custom GPO to the approved backup location, or export a GPO starter backup through the GPMC.
- [ ] Export a sanitized inventory of OUs, users, groups, links, and security filtering. Do not export password hashes.
- [ ] Verify the backup files can be read and document the exact restore procedure.
- [ ] Perform a restore validation in an isolated spare VM or approved recovery environment before claiming recoverability.
- [ ] Remember that a VM snapshot is not an independent backup and may contain sensitive state.

## 14. Close out the lab

- [ ] Remove test GPO links and restore any USB setting before deleting evidence or leaving the VM running.
- [ ] Disable or remove temporary accounts and verify group memberships.
- [ ] Review all notes and screenshots for secrets, password material, and unintended host details.
- [ ] Record deviations from this plan and label every observed result with its date and source.
- [ ] Export required sanitized evidence, then delete or archive VMs and snapshots according to the owner's retention decision.
- [ ] Keep this repository at **scaffold** status until an actual build and verified evidence exist.
