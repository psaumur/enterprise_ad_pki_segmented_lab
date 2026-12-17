<#
.SYNOPSIS
    Configures an air-gapped Offline Standalone Root CA (Corp-Root-CA) with HTTP AIA/CDP extensions.
#>

# 1. Rename Server First (Ensures clean <ServerDNSName> in AIA filenames)
Rename-Computer -NewName "ROOT-CA" -Restart -Force

# --- RUN AFTER REBOOT ---

# 2. Create CAPolicy.inf
$CAPolicy = @"
[Version]
Signature="`$Windows NT`$"
[Certsrv_Server]
RenewalKeyLength=4096
RenewalValidityPeriod=Years
RenewalValidityPeriodUnits=10
CRLPeriod=Weeks
CRLPeriodUnits=26
CRLDeltaPeriod=Days
CRLDeltaPeriodUnits=0
LoadDefaultTemplates=0
"@
Set-Content -Path "C:\Windows\CAPolicy.inf" -Value $CAPolicy -Encoding ASCII

# 3. Install Standalone Root CA
Install-WindowsFeature -Name ADCS-Cert-Authority -IncludeManagementTools
Install-AdcsCertificationAuthority `
    -CAType StandaloneRootCA `
    -CACommonName "Corp-Root-CA" `
    -KeyLength 4096 `
    -HashAlgorithmName SHA256 `
    -CryptoProviderName "RSA#Microsoft Software Key Storage Provider" `
    -ValidityPeriod Years `
    -ValidityPeriodUnits 10 `
    -Force

# 4. Configure HTTP AIA & CDP Extensions pointing to pki.corp.lab.local
$BaseHttp = "http://" + "pki.corp.lab.local" + "/CertEnroll/"

Get-CACrlDistributionPoint | Remove-CACrlDistributionPoint -Force
Add-CACrlDistributionPoint -Uri "C:\Windows\System32\CertSrv\CertEnroll\<CaName><CRLNameSuffix>.crl" -PublishToServer -Force
Add-CACrlDistributionPoint -Uri ($BaseHttp + "<CaName><CRLNameSuffix>.crl") -AddToCertificateCdp -Force

Get-CAAuthorityInformationAccess | Remove-CAAuthorityInformationAccess -Force
Add-CAAuthorityInformationAccess -Uri ($BaseHttp + "<ServerDNSName>_<CaName><CertificateName>.crt") -AddToCertificateAia -Force

Restart-Service CertSvc
certutil -CRL

# 5. Export Root Certificate & CRL to Transfer Media (Z:\ Shared Folder)
# The drive Z:\, here, was a Shared Folder I exposed from my Host computer to Vbox VMs
# Provided a way to dump certfiles to/from for SUB-CA1 and ROOT
# Particularly when things went wrong (see Troubleshooting Logs)
Copy-Item "C:\Windows\System32\CertSrv\CertEnroll\*.crt" "Z:\" -Force
Copy-Item "C:\Windows\System32\CertSrv\CertEnroll\*.crl" "Z:\" -Force
