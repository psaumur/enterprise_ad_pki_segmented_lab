This is a record of the Powershell commands I used to test:

* Active Directory replication
* AD-integrated DNS
* Centralized DHCP Relay
* Two-tier PKI revocation health
* OPNsense inter-VLAN firewall segmentation across the lab.

-----

### Active Directory Multi-Master Replication (DC1 <> DC2)

Run on DC1 or DC2 to confirm bi-directional directory replication with zero errors:


Powershell: `repadmin /replsummary`

Output:
```
Source DSA          largest delta    fails/total %%   error
 DC1                       02m:14s    0 /   5    0
 DC2                       02m:18s    0 /   5    0

Destination DSA     largest delta    fails/total %%   error
 DC1                       02m:18s    0 /   5    0
 DC2                       02m:14s    0 /   5    0
```

------

### AD-Integrated DNS & Service Locator Records

Ran on CL1 (10.10.30.100) to confirm internal A records resolve and Domain Controller SRV records are reachable across VLAN30 >> VLAN20:



To verify internal PKI and Intranet A records

Powershell:
```
Resolve-DnsName ("http://pki.corp.lab.local")
Resolve-DnsName ("https://intranet.corp.lab.local")
```
Output:</br>

* `pki.corp.lab.local` resolves to `10.10.20.20` (SUB-CA1).
* `intranet.corp.lab.local` resolves to `10.10.20.21` (WEB1).
  
To verify Domain Controller discovery via DNS SRV records

Powershell:
`nltest /dsgetdc:corp.lab.local`

Output:</br>

* `nltest` returns DC: `\\DC1.corp.lab.local` or `\\DC2.corp.lab.local` with `The command completed successfully`.

----

### Centralized DHCP Relay (OPNsense >> DC1)

Run on MGMT-PC (VLAN10) and CL1 (VLAN30) to verify that OPNsense relayed broadcast DHCPDISCOVER packets to DC1 (10.10.20.10) and assigned the proper subnet options:

Powershell:
`ipconfig /all`

Output:
MGMT-PC (VLAN10-MGMT):
*  `IPv4 10.10.10.100, Subnet Mask 255.255.255.0, Default Gateway 10.10.10.1, DHCP Server 10.10.20.10, DNS Servers 10.10.20.10, 10.10.20.11.`

CL1 (VLAN30-CLI):
*  `IPv4 10.10.30.100, Subnet Mask 255.255.255.0, Default Gateway 10.10.30.1, DHCP Server 10.10.20.10, DNS Servers 10.10.20.10, 10.10.20.11.`

---

### Two-Tier PKI & HTTP AIA/CDP Verification (SUB-CA1 & MGMT-PC)

HTTP Revocation Endpoint Check
Run on MGMT-PC or CL1 to confirm IIS on SUB-CA1 serves the Root CA's CRL over HTTP

powershell:
`$CrlUrl = "http://pki.corp.lab.local/CertEnroll/Corp-Root-CA.crl"
(Invoke-WebRequest -Uri $CrlUrl -UseBasicParsing).StatusCode`

Output:
`200 (OK)`

---

Enterprise PKI Health Console (pkiview.msc)

Launched `pkiview.msc` from MGMT-PC via RSAT after issuing `gpupdate /force` in Powershell:
```
Corp-Root-CA (Offline Standalone Root): Status OK.
Corp-Issuing-CA (Online Enterprise Subordinate CA):
  • CA Certificate: OK
  • AIA Location #1 (pki.corp.lab.local/CertEnroll/...crt): OK
  • CDP Location #1 (pki.corp.lab.local/CertEnroll/...crl): OK
  • DeltaCRL Location #1 (pki.corp.lab.local/CertEnroll/...+.crl): OK
```
------

### End-to-End HTTPS Trust & Firewall Segmentation (CL1 >> WEB1)

Run on CL1 (10.10.30.100) to verify that OPNsense permits client web traffic (TCP 443) to WEB1 (10.10.20.21) while blocking lateral administrative protocols (RDP 3389 and SMB 445):

Allowed service: HTTPS (TCP 443) to WEB1

Powershell:

`Test-NetConnection -ComputerName 10.10.20.21 -Port 443`

Blocked Administrative protocol ports: RDP (TCP 3389) & SMB (TCP 445)

Powershell:

```
Test-NetConnection -ComputerName 10.10.20.21 -Port 3389
Test-NetConnection -ComputerName 10.10.20.21 -Port 445
```

Output:
```
Port 443 (HTTPS): TcpTestSucceeded : True
#
# Browsing to https://intranet.corp.lab.local in Microsoft Edge displays the IIS welcome page with a valid, trusted TLS padlock chaining Corp-Root-CA >> Corp-Issuing-CA >> intranet.corp.lab.local.
#
Port 3389 (RDP): TcpTestSucceeded : False (dropped by OPNsense CLI firewall policy).
Port 445 (SMB): TcpTestSucceeded : False (dropped by OPNsense CLI firewall policy
```

---

### Role-Based File Services, AGDLP & DFS Access-Based Enumeration (CL1 >> FS-1)

Destination-Pinned SMB Firewall Verification

Run on CL1 (10.10.30.100) to confirm OPNsense allows SMB (TCP 445) specifically to FS-1 (10.10.20.22) while keeping 445 blocked to all other VLAN20 servers:

Powershell:

```
Test-NetConnection -ComputerName 10.10.20.22 -Port 445
Test-NetConnection -ComputerName 10.10.20.21 -Port 445
```

Output:

FS-1 (10.10.20.22:445): `TcpTestSucceeded : True`

WEB1 (10.10.20.21:445): `TcpTestSucceeded : False`

</br></br>
Domain-Based DFS Namespace & Access-Based Enumeration (ABE)

Accessed `\\corp.lab.local\CorpFiles` from CL1 under separate department user sessions:

Powershell:

```
dir \\corp.lab.local\CorpFiles
```

Output:</br>

Signed in as CORP\alice : Displays only "HR" folder ("Finance" folder is hidden by ABE).
Signed in as CORP\bob : Displays only "Finance" folder ("HR" folder is hidden by ABE).
