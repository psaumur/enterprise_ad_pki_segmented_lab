<#
.SYNOPSIS
    Joins DC2 (10.10.20.11) to corp.lab.local, promotes it as a replica DC/DNS server, and prevents DNS islanding.
#>

# 1. Assign Static IP & Join Domain
# Here's that script section again...

$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress "10.10.20.11" -PrefixLength 24 -DefaultGateway "10.10.20.1"
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "10.10.20.10"

$Cred = Get-Credential -UserName "CORP\Administrator" -Message "Enter Domain Admin password"
Add-Computer -DomainName "corp.lab.local" -NewName "DC2" -Credential $Cred -Restart -Force

# --- RUN AFTER REBOOT ---
# Previous command FORCES restart after adding DC2 to domain.
# All the machines added to domain need this.

# 2. Install AD DS & DNS Roles and Promote to Replica Domain Controller
Install-WindowsFeature -Name AD-Domain-Services, DNS -IncludeManagementTools

$Cred = Get-Credential -UserName "CORP\Administrator" -Message "Enter Domain Admin password"
$SafeModePass = ConvertTo-SecureString "ReplaceWithStrongPassword!" -AsPlainText -Force

Install-ADDSDomainController `
    -DomainName "corp.lab.local" `
    -Credential $Cred `
    -SafeModeAdministratorPassword $SafeModePass `
    -InstallDns:$true `
    -Force:$true

# --- RUN AFTER PROMOTION REBOOT ---
# Reboot required to establish DC as the Replica of DC1

# 3. Point Primary DNS to DC1 and Secondary to Loopback (Prevents DNS Islanding)
# Loopbacks are designed to always be available in case the system goes down.
# This is something I do for Cisco routers in AS multi-router infrastructure (OSPF)

$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "10.10.20.10", "127.0.0.1"
repadmin /replsummary
