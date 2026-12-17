## Troubleshooting Log

During the building of this lab, I encountered several real-world Active Directory, PKI, IIS, and firewall issues.
</br>
</br>

<ins>Subordinate CA Startup Blocked by Revocation Check (CRYPT_E_REVOCATION_OFFLINE)</ins>

Issue:
* Running Start-Service CertSvc on SUB-CA1 failed with Event ID 100 (0x80092013 CRYPT_E_REVOCATION_OFFLINE).
  
What caused it?
* When AD CS starts, it validates the Subordinate CA certificate chain up to Corp-Root-CA—including downloading the Root CA's CRL over HTTP. An invalid CDP URI had initially been stamped into the Root CA certificate, preventing CryptoAPI from reaching the CRL.

How it was fixed:</br>
* Corrected the CDP and AIA HTTP URIs on ROOT-CA to point to `http://pki.corp.lab.local<CaName><CRLNameSuffix>.crl` and republished the CRL (certutil -CRL).
* Re-signed `SUB-CA1.req` on ROOT-CA, cleared Windows' negative CRL cache (`certutil -urlcache * delete`), installed the updated .p7b chain, and started CertSvc.

------

<ins>IIS Delta CRL Download Failures (HTTP 404.11 & Folder Permissions)</ins>

Issue:
* Delta CRLs published by Corp-Issuing-CA contain a + character in the filename (e.g., Corp-Issuing-CA+.crl), which IIS blocks by default for security. Additionally, CertSvc requires explicit NTFS permissions to write CRLs into a custom C:\CertEnroll folder.

How it was fixed:</br>
* Enabled allowDoubleEscaping on the CertEnroll IIS virtual directory (`Set-WebConfigurationProperty -Filter "/system.webServer/security/requestFiltering" -Name "allowDoubleEscaping" -Value $true`).
* Granted SYSTEM and NETWORK SERVICE Modify/Full permissions on `C:\CertEnroll` via icacls.

-------
<ins>Enterprise PKI (pkiview.msc) Showing Untrusted Root & Unable to Download</ins>

Issue:
* After re-issuing the Root CA certificate, pkiview.msc on MGMT-PC reported Untrusted Root on Corp-Issuing-CA, and AIA Location #1 reported Unable to Download.

What caused it?
* Both the superseded and current Corp-Root-CA certificates were present in Active Directory's Certification Authorities container.
* Corp-Issuing-CA's own .crt file had not yet been copied from `C:\Windows\System32\CertSrv\CertEnroll\` to the IIS-hosted `C:\CertEnroll\` directory.
  
How it was fixed:</br>
* Removed the superseded Root CA entry via Enterprise PKI → Manage AD Containers → Certification Authorities and forced a Group Policy refresh (gpupdate /force).
* Copied `SUB-CA1_Corp-Issuing-CA.crt` into `C:\CertEnroll\`, turning all AIA, CDP, and Delta CRL health checks green (OK).

--------

<ins>Cross-VLAN HTTPS Connection Timeout (CL1 -> WEB1:443)</ins>

Issue:
* `Test-NetConnection -ComputerName 10.10.20.21 -Port 443` timed out from both CL1 (VLAN30) and DC1 (VLAN20) even though OPNsense firewall rules permitted TCP 443 to WEB1.

What caused it?
* Installing the Web-Server role on Windows Server 2022 enables the inbound Windows Defender Firewall rule for HTTP (Port 80) by default, but leaves the inbound HTTPS (Port 443) rule disabled.

How it was fixed:</br>
* Enabled the host firewall rule on WEB1 (`Enable-NetFirewallRule -DisplayName "World Wide Web Services (HTTPS Traffic-In)"`), allowing CL1 to load `https://intranet.corp.lab.local` with a trusted padlock while keeping RDP (3389) and SMB (445) blocked at the OPNsense firewall.

-------

RSAT Management Failures (RPC Server Unavailable & Local Account Context)

Issue:
* Launching dsa.msc on MGMT-PC threw The RPC server is unavailable, and certsrv.msc reported Specified service does not exist as an installed service.

What caused it?
* MGMT-PC was signed into a local workstation account (MGMT-PC\MGMT-PC) rather than a domain account (CORP\Administrator), preventing Kerberos authentication over RPC.
* `certsrv.msc` defaults to localhost on launch, which does not run CertSvc on a Windows 10 management workstation.

 How it was fixed:</br>
 * Signed into MGMT-PC using CORP\Administrator (Other user) and retargeted `certsrv.msc` to `SUB-CA1.corp.lab.local`.
