# AD Lab Topology

**Status:** Planned — not deployed

## Design

The baseline is a single forest, single domain, and one domain controller in a two-VM VirtualBox environment. Both servers connect only to the `AD-Lab` Internal Network. A separate management workstation, internet access, site-to-site VPN, and additional domain controllers are out of scope for the first build.

```mermaid
flowchart LR
  DC01["DC01<br/>AD DS + integrated DNS<br/>10.0.10.10/24"] <-->|"LDAP / LDAPS / Kerberos / DNS"| MEMBER01["MEMBER01<br/>Domain member + GPO client<br/>10.0.10.20/24"]
```

## Example IP plan

The private range `10.0.10.0/24` is an example. Confirm it does not overlap a network reachable from the VirtualBox host before deployment. There is no DHCP server or default gateway in this isolated design.

| Host | Role | IPv4 address | Prefix | Gateway | Preferred DNS | Alternate DNS |
|---|---|---:|---:|---|---|---|
| DC01 | Forest root DC, DNS server | 10.0.10.10 | /24 | None | 10.0.10.10 | 127.0.0.1 only for diagnostics |
| MEMBER01 | Domain member, GPO test client | 10.0.10.20 | /24 | None | 10.0.10.10 | None |
| Reserved | Future infrastructure | 10.0.10.1–10.0.10.9 | /24 | None | N/A | N/A |
| Reserved | Future static clients | 10.0.10.21–10.0.10.99 | /24 | None | N/A | N/A |
| Reserved | Future DHCP pool if added | 10.0.10.100–10.0.10.199 | /24 | None | N/A | N/A |
| Reserved | Future static clients | 10.0.10.200–10.0.10.254 | /24 | None | N/A | N/A |

Do not configure DC01 to use itself as its only DNS client setting without also retaining loopback for diagnostics. A domain controller with a single self-referencing DNS client setting can fail its own DCDIAG DNS checks. The preferred setting above points to its real internal address; loopback is optional rather than required.

## DNS design

- DC01 hosts an AD-integrated forward lookup zone for the forest root domain; `lab.local` is only an example.
- Secure dynamic updates are enabled for the integrated zone so domain members can register appropriate records.
- Service records such as `_ldap._tcp.dc._msdcs.<domain>` and `_kerberos._tcp.dc._msdcs.<domain>` allow members to locate domain controllers and KDCs.
- MEMBER01 must use DC01 as its DNS server before domain join. A public resolver or a router address is not a substitute in this design.
- No internet forwarder is configured in the isolated baseline. If offline testing requires one, approve it explicitly, use a controlled resolver, and document the exception.
- A reverse lookup zone is recommended for the lab subnet so that PTR records support troubleshooting. It is not required for a minimal first build.
- After every DNS change, flush the client resolver cache with `ipconfig /flushdns` and repeat the read-only DNS checks.

## AD DS and trust explanation

- `Install-ADDSForest` creates the first domain controller and forest root in one operation. The forest is the security and administrative boundary; the domain is the directory partition used for users, computers, and Group Policy.
- The planned domain is a child of the forest root? **No.** This scaffold uses one forest with one domain whose DNS name is also the forest root name.
- Members authenticate to AD DS over LDAP and obtain Kerberos tickets from a domain controller. DNS is a discovery dependency, not an identity database.
- Domains in one forest have automatic two-way transitive trust. With only one domain, there is no separate parent/child trust to configure.
- No external forest, realm, shortcut, or forest trust is planned. Do not add a trust merely to make lab DNS resolution work.
- Time synchronization matters because Kerberos has clock-skew tolerance. Confirm both VMs use consistent host time before testing authentication.

## VirtualBox networking

1. Create one Internal Network named `AD-Lab` on the VirtualBox host.
2. Attach Adapter 1 of both VMs to it. Do not enable a second NAT or bridged adapter in the baseline.
3. Record each virtual MAC address and confirm the adapter is enabled before assigning the static address.
4. Keep host shared folders, clipboard, and drag-and-drop disabled unless a reviewed file-transfer method is required.
5. Take snapshots before promotion and before applying GPOs. Document any temporary connectivity change and restore the isolated state afterward.

## Validation boundaries

The topology is a design target. Record actual addresses, interface names, DNS records, and any deviations in the evidence checklist only after deployment. Do not replace planned values with invented results.
