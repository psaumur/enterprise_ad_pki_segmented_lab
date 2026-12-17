<#
.SYNOPSIS
    Configures WEB1 (10.10.20.21) with IIS, enrolls a SAN TLS certificate from Corp-Issuing-CA, and binds HTTPS (443).
#>
# Final script unless I want to stand up a dedicated FileServer (I MIGHT!)
#
# 1. Assign Static IP & Join Domain
# Last time I have to run this block. Again.
$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress "10.10.20.21" -PrefixLength 24 -DefaultGateway "10.10.20.1"
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "10.10.20.10"

$Cred = Get-Credential -UserName "CORP\Administrator" -Message "Enter Domain Admin password"
Add-Computer -DomainName "corp.lab.local" -NewName "WEB1" -Credential $Cred -Restart -Force

# --- RUN AFTER REBOOT ---

# 2. Install IIS & Enable Inbound HTTPS Firewall Rule
# This is our intranet webpage application
Install-WindowsFeature -Name Web-Server -IncludeManagementTools
Enable-NetFirewallRule -DisplayName "World Wide Web Services (HTTPS Traffic-In)"

# 3. Enroll SAN Certificate from Corp-Issuing-CA & Bind to Port 443
# SAN Certificate helps protect sites, CNAMES, etc. with a single TLS/SSL certificate.
# Using it saves the hassle involved in configuring multiple IP addresses on your server,
# binding each IP address to a different certificate, and trying to piece it all together.

$DnsName1 = "intranet." + "corp.lab.local"
$DnsName2 = "WEB1." + "corp.lab.local"
$Cert = Get-Certificate -Template "Corp-Web-Server" -DnsName $DnsName1, $DnsName2 -CertStoreLocation "Cert:\LocalMachine\My"

New-WebBinding -Name "Default Web Site" -Protocol "https" -Port 443 -IPAddress "*"
$Binding = Get-WebBinding -Name "Default Web Site" -Protocol "https" -Port 443
$Binding.AddSslCertificate($Cert.Certificate.Thumbprint, "My")
