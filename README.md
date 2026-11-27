# Windows Server AD Lab

**Owner:** Mufaddal Hirani, final-year BSc IT student targeting NOC/network/data-centre internships  
**Status:** Scaffold ready — VM build pending

This repository contains a build plan and supporting scripts for an isolated Active Directory learning lab. No VM has been built, no domain has been promoted, and no accounts, policies, verification output, or backup results are claimed.

## Objective

Build and validate a small Windows Server 2025 environment that demonstrates:

- static IPv4 addressing and internal-only DNS;
- an AD DS forest with one domain controller;
- OUs, security groups, users, and a domain-joined member server;
- logon banner, mapped drive, and narrowly scoped USB-restriction GPOs;
- read-only verification, evidence collection, and system-state/GPO backup.

`lab.local` is used only as an example domain name. Choose a different isolated lab name if required and update every reference consistently.

## Planned topology

```mermaid
flowchart TB
  subgraph host["VirtualBox host — isolated lab"]
    subgraph adlab["AD-Lab Internal Network"]
      DC01["DC01<br/>Windows Server 2025 Evaluation<br/>10.0.10.10/24<br/>AD DS / DNS"]
      MEMBER01["MEMBER01<br/>Windows Server 2025 Evaluation<br/>10.0.10.20/24<br/>Domain member / GPO test client"]
    end
  end
  DC01 <-->|"LDAP / Kerberos / DNS"| MEMBER01
```

Both VMs use one VirtualBox **Internal Network** named `AD-Lab`. There is deliberately no WAN adapter, default gateway, port forward, or bridged adapter in the baseline design. See [docs/topology.md](docs/topology.md).

## Requirements

- VirtualBox installed on a host with enough resources for two VMs; 8 GB host RAM or more and 2 vCPU/4 GB RAM per VM are suggested starting points, not measured results.
- An authorized Windows Server 2025 Evaluation ISO for **two VMs**: DC01 and MEMBER01. Use Desktop Experience for the first build so administration is easier to learn.
- Approximately 60 GB dynamically allocated virtual disk per VM as a planning allowance.
- Host-only console access and an approved offline method for transferring the ISO. Do not obtain evaluation media from untrusted sources.
- Acceptance of the evaluation license terms and awareness of the evaluation time limit. No product keys belong in this repository.
- PowerShell 5.1 and the ActiveDirectory management module on the VMs after AD DS/management tools are installed.

## Scaffold contents

- [docs/topology.md](docs/topology.md): addressing, DNS, and trust model.
- [docs/build-checklist.md](docs/build-checklist.md): ordered VM, AD DS, GPO, join, verification, and backup steps.
- [scripts/Verify-Domain.ps1](scripts/Verify-Domain.ps1): read-only membership, DNS, directory, computer/user, and GPO-result checks.
- [scripts/New-LabUser.ps1](scripts/New-LabUser.ps1): lab-only account preview/creation with explicit confirmation and no hard-coded or generated passwords.
- [docs/gpo-tests.md](docs/gpo-tests.md): planned policy tests and evidence requirements.

## Evidence checklist

All items are pending until the lab is actually built.

- [ ] VM settings, virtual NIC names/MACs, and `AD-Lab` Internal Network screenshot.
- [ ] DC01 and MEMBER01 hostname, static IP, mask, DNS, and route output.
- [ ] AD DS role and successful forest/domain promotion output.
- [ ] AD-integrated DNS zone and LDAP/Kerberos SRV records.
- [ ] OU, group, test-user, and member-computer inventory with secrets removed.
- [ ] GPO links, security filtering, and applied-policy output.
- [ ] Banner, mapped-drive, and scoped USB-restriction test evidence.
- [ ] Read-only verification output and any expected failures explained.
- [ ] System-state/GPO backup success evidence and a documented restore check.
- [ ] Final sanitized notes separating planned expectations from observed results.

Keep raw evidence outside this repository. Review screenshots and command output for usernames, internal hostnames, certificate details, password hashes, and other sensitive data before sharing.

## Script usage

Run from an elevated Windows PowerShell session on a domain-joined VM. These examples do not execute user creation.

```powershell
# Read-only checks; substitute the domain name you actually deployed.
.\scripts\Verify-Domain.ps1 -Domain 'lab.local' -ExpectedDnsServer '10.0.10.10'

# Preview only. No account is created.
.\scripts\New-LabUser.ps1 `
  -SamAccountName 'lab.user01' `
  -DisplayName 'Lab User 01' `
  -OUPath 'OU=LabUsers,DC=lab,DC=local'
```

For a confirmed build, follow the script's documentation and the build checklist. Supply the temporary password interactively as a `SecureString`, use `-WhatIf` first, and reset it at first logon. The script never prints a password.

## Security rules

- Keep the lab on an isolated Internal Network; do not expose DC01 to the internet or a production network.
- Never reuse production, school, employer, or personal credentials. Do not put passwords, hashes, DSRM passwords, keys, or real client data in files or screenshots.
- Use a dedicated lab administrator for elevation and ordinary test users for daily testing. Do not grant Domain Admin to routine test accounts.
- Disable unneeded Guest accounts, shared folders, clipboard sharing, drag-and-drop, and unnecessary VirtualBox devices.
- Use fresh snapshots before role promotion and major GPO changes; snapshots are not a substitute for an offline system-state backup.
- Apply the USB policy only to the dedicated member test VM and record a rollback before enforcement.
- Store backups on an approved encrypted external location, not in this repository.

## License

MIT. See [LICENSE](LICENSE).
