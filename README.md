# Enterprise Segmented Active Directory, Two-Tier PKI & OPNsense Lab


<img width="3040" height="3448" alt="image" src="https://github.com/user-attachments/assets/ff14aedb-b23d-430b-b415-c9bdc31e36a2" />
</br></br>


A personal homelab simulating a segmented enterprise network built using VirtualBox, Windows Server 2022, Windows 10 Pro, and OPNsense.
</br></br>

<ins>This environment demonstrates</ins> :
* Least-privilege inter-VLAN firewalling
* Multi-master Active Directory replication
* A centralized DHCP Relay
* An Air-gapped, two-tier Public Key Infrastructure (AD CS + IIS) serving trusted internal HTTPS certificates.</br></br>

<ins>Network & Host Architecture</ins> :

| Hostname | OS                  | VLAN/Interface              | IP Address          | Roles & Services                                                                                   |
|----------|---------------------|-----------------------------|---------------------|----------------------------------------------------------------------------------------------------|
| RTR1     | OPNsense            | WAN / MGMT / SRV / CLI      | .1 on each VLAN     | Inter-VLAN Router, Stateful Firewall<br>Outbound NAT, DHCP Relay                                   |
| DC1      | Windows Server 2022 | VLAN20-SRV (10.10.20.0/24)  | 10.10.20.10         | Primary Domain Controller (corp.local.lab), AD-Integrated DNS, DHCP Server                         |
| DC2      | Windows Server 2022 | VLAN20-SRV (10.10.20.0/24)  | 10.10.20.11         | Secondary Domain Controller, Multi-Master AD/DNS Replication                                       |
| ROOT-CA  | Windows Server 2022 | Air-Gapped (Offline)        | None                | Standalone Offline Root CA (Corp-Root-CA) -- Powered off after signing                             |
| SUB-CA1  | Windows Server 2022 | VLAN20-SRV (10.10.20.0/24)  | 10.10.20.20         | Enterprise Subordinate Issuing CA (Corp-Issuing-CA) & IIS HTTP AIA/CDP<br><br>(pki.corp.lab.local) |
| WEB1     | Windows Server 2022 | VLAN20-SRV (10.10.20.0/24)  | 10.10.20.21         | Internal IIS Web Server (intranet.corp.lab.local) with SAN TLS Certificate (HTTPS 443)             |
| MGMT-PC  | Windows 10 Pro      | VLAN10-MGMT (10.10.10.0/24) | 10.10.10.100 (DHCP) | Dedicated Tiered Admin Workstation (RSAT, mmc, OPNsense Management)                                |
| CL1      | Windows 10 Pro      | VLAN30-CLI (10.10.30.0/24)  | 10.10.30.100 (DHCP) | Domain-Joined End-User Client (corp.lab.local)                                                     |

------------------

### <ins>Key Components</ins>

Zero-Trust VLAN Segmentation & Stateful Firewalling (OPNsense):
* Isolated Administration (VLAN10), Core Servers (VLAN20), and User Endpoints (VLAN30).
* Client traffic is restricted to DNS/AD Authentication and HTTP/HTTPS (80/443) to SUB-CA1 and WEB1, while lateral Administrative protocols (RDP 3389, SMB 445, WinRM 5985) are explicitly blocked from VLAN30.
</br>
Redundant Identity & Name Resolution (AD DS & DNS):</br>

* Deployed multi-master Domain Controllers (DC1, DC2) with AD-integrated DNS zones
* External DNS forwarders (1.1.1.1, 8.8.8.8)
* Anti-islanding DNS client configurations.
</br>
Centralized Multi-Subnet IP Management (DHCP Relay):</br>

* Configured OPNsense DHCP Relay (IP Helper) on VLAN10 and VLAN30 to forward client broadcasts (giaddr stamping) to centralized Windows DHCP scopes on DC1.
</br>
Air-Gapped Two-Tier PKI (AD CS + IIS):</br>

* Separated the offline 4096-bit Standalone Root CA (Corp-Root-CA) from the online Enterprise Issuing CA (Corp-Issuing-CA).
* Published Root CA trust to domain endpoints via Active Directory GPO
* Hosted HTTP AIA/CDP revocation endpoints on IIS (`http://pki.corp.lab.local`).
</br>
End-to-End Trusted Internal HTTPS (WEB1):</br>

* Created a custom Corp-Web-Server certificate template supporting Subject Alternative Names (SAN)
* Enrolled intranet.corp.lab.local on WEB1
* Bound TLS on port 443.

-------------------------

### <ins>Validation Testing</ins> : </br>

Active Directory Replication
* Confirmed 0 replication errors between DC1 and DC2 via repadmin /replsummary.
</br>

PKI Chain & Revocation Health
* Verified green OK status across all CA certificates, HTTP AIA locations, and Base/Delta CRL endpoints in pkiview.msc.
</br>

Firewall Segmentation Enforcement
* Verified from CL1 (10.10.30.100) that `https://intranet.corp.lab.local` loaded with a trusted padlock (TCP 443 -> True), while `Test-NetConnection 10.10.20.21 -Port 3389` and `445` returned `False`.
</br>

Troubleshooting Log
* Documented root-cause fixes for CRYPT_E_REVOCATION_OFFLINE startup blocks
* IIS allowDoubleEscaping for + Delta CRL URLs (truncated strings)
* AD Certification Authorities container cleanup.

-------------------------

<ins>Repository Contents</ins> : </br>

• `diagrams/` — Draw.io network and PKI architecture diagram (.png and .drawio).

• `scripts/` — PowerShell deployment scripts used to configure AD DS, DNS, DHCP, Two-Tier PKI, and IIS HTTPS bindings.

• `docs/` — Verification command outputs and troubleshooting notes.
