<#
.SYNOPSIS
    Configures SUB-CA1 (10.10.20.20) as an Enterprise Issuing CA and IIS HTTP PKI Distribution Point.
#>

#
# This was possibly the most complex part of configuration and, of course, encountered issues between
# ROOT certs and SUB-CA1 (see Troubleshooter Logs)
# It felt like I was "chasing my tail" trying to figure out what when wrong where.
# Eventually burned everything down and rebuilt it.

# 1. Assign Static IP, Join Domain & Rename
$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress "10.10.20.20" -PrefixLength 24 -DefaultGateway "10.10.20.1"
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "10.10.20.10"

$Cred = Get-Credential -UserName "CORP\Administrator" -Message "Enter Domain Admin password"
Add-Computer -DomainName "corp.lab.local" -NewName "SUB-CA1" -Credential $Cred -Restart -Force

# --- RUN AFTER REBOOT ---

# 2. Install IIS + AD CS & Configure CertEnroll Virtual Directory (Enable Double Escaping for Delta CRLs)
# Z:\ was the drive letter used for my Host's Virtualbox fileshare directory.
# Was only exposed to SUB-CA1 and ROOT-CA
#
Install-WindowsFeature -Name Web-Server, ADCS-Cert-Authority -IncludeManagementTools
New-Item -Path "C:\CertEnroll" -ItemType Directory -Force
Copy-Item "Z:\*.crt" "C:\CertEnroll\" -Force
Copy-Item "Z:\*.crl" "C:\CertEnroll\" -Force

New-WebVirtualDirectory -Site "Default Web Site" -Name "CertEnroll" -PhysicalPath "C:\CertEnroll"
Set-WebConfigurationProperty -Filter "/system.webServer/security/requestFiltering" -Name "allowDoubleEscaping" -Value $true -PSPath "IIS:\Sites\Default Web Site\CertEnroll"
icacls "C:\CertEnroll" /grant "SYSTEM:(OI)(CI)F" "NETWORK SERVICE:(OI)(CI)M"

# 3. Publish Root CA Certificate into Active Directory for Domain-Wide Trust
$RootCrt = (Get-ChildItem "C:\CertEnroll\*.crt")[0].FullName
certutil -dspublish -f $RootCrt RootCA

# 4. Generate Subordinate CA Request (Sign SUB-CA1.req on Offline ROOT-CA)
$SubPolicy = @"
[Version]
Signature="`$Windows NT`$"
[Certsrv_Server]
RenewalKeyLength=2048
RenewalValidityPeriod=Years
RenewalValidityPeriodUnits=5
CRLPeriod=Weeks
CRLPeriodUnits=1
CRLDeltaPeriod=Days
CRLDeltaPeriodUnits=1
"@
Set-Content -Path "C:\Windows\CAPolicy.inf" -Value $SubPolicy -Encoding ASCII

Install-AdcsCertificationAuthority `
    -CAType EnterpriseSubordinateCA `
    -CACommonName "Corp-Issuing-CA" `
    -KeyLength 2048 `
    -HashAlgorithmName SHA256 `
    -CryptoProviderName "RSA#Microsoft Software Key Storage Provider" `
    -OutputCertRequestFile "Z:\SUB-CA1.req" `
    -Force

# --- SIGN Z:\SUB-CA1.req ON ROOT-CA, EXPORT Z:\SUB-CA1.p7b, THEN RUN BELOW ---

# 5. Install Signed Subordinate Certificate, Start Service & Configure HTTP AIA/CDP
certutil -installcert "Z:\SUB-CA1.p7b"
Start-Service CertSvc

# This had caused problems. For something reason, the http:// was truncating pki.corp from the url.
# This of course broke the configuration and why I had to double back and check what was happening.
$BaseHttp = "http://" + "pki.corp.lab.local" + "/CertEnroll/"

Get-CACrlDistributionPoint | Remove-CACrlDistributionPoint -Force
Add-CACrlDistributionPoint -Uri "C:\CertEnroll\<CaName><CRLNameSuffix><DeltaCRLAllowed>.crl" -PublishToServer -PublishDeltaToServer -Force
Add-CACrlDistributionPoint -Uri ($BaseHttp + "<CaName><CRLNameSuffix><DeltaCRLAllowed>.crl") -AddToCertificateCdp -Force

Get-CAAuthorityInformationAccess | Remove-CAAuthorityInformationAccess -Force
Add-CAAuthorityInformationAccess -Uri ($BaseHttp + "<ServerDNSName>_<CaName><CertificateName>.crt") -AddToCertificateAia -Force

Restart-Service CertSvc
certutil -CRL
Copy-Item "C:\Windows\System32\CertSrv\CertEnroll\*.crt" "C:\CertEnroll\" -Force
Add-CATemplate -Name "Corp-Web-Server" -Force
