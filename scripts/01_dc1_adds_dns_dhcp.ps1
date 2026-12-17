<#
.SYNOPSIS
    Configures DC1 (10.10.20.10) with AD DS, AD-Integrated DNS, Forwarders, and Multi-Subnet DHCP Scopes.
#>

# 1. Assign Static IP & Rename
# This script happens alot. Wish there was a way to automate
# across all hosts since it follows the same format for each end host.

$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress "10.10.20.10" -PrefixLength 24 -DefaultGateway "10.10.20.1"
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "127.0.0.1"
Rename-Computer -NewName "DC1" -Force

# 2. Install AD DS, DNS, and DHCP Roles
Install-WindowsFeature -Name AD-Domain-Services, DNS, DHCP -IncludeManagementTools

# 3. Promote to Forest Root Domain Controller (corp.lab.local)
$SafeModePass = ConvertTo-SecureString "NeedStrongPasswordHere!" -AsPlainText -Force
Install-ADDSForest `
    -DomainName "corp.lab.local" `
    -DomainNetbiosName "CORP" `
    -SafeModeAdministratorPassword $SafeModePass `
    -InstallDns:$true `
    -Force:$true

# --- RUN AFTER REBOOTING THE MACHINE ---
# So much rebooting. Some machines rebooted 2-3x when configuring.
# Luckily, the Windows Server machines were quicker to boot up than
# The Windows Client systems.

# 4. Configure External DNS Forwarders & Internal Service A Records
Add-DnsServerForwarder -IPAddress "1.1.1.1", "8.8.8.8" #Cloudflare and Google DNS Servers
Add-DnsServerResourceRecordA -ZoneName "corp.lab.local" -Name "pki" -IPv4Address "10.10.20.20"
Add-DnsServerResourceRecordA -ZoneName "corp.lab.local" -Name "intranet" -IPv4Address "10.10.20.21"

# 5. Authorize DHCP in AD & Create Scopes for VLAN10 (MGMT) and VLAN30 (CLI)
Add-DhcpServerInDC -DnsName "DC1.corp.lab.local" -IPAddress "10.10.20.10"

# These are our DHCP IP Pools. This is similar to how DHCP Server on a router is configured.
# Establish what network and reserve a range of IPs for a given network; in this case, our VLANS.
# This allows us to designate our DNS Domain nameserver for resolution
Add-DhcpServerv4Scope -Name "VLAN10-Management" -StartRange "10.10.10.100" -EndRange "10.10.10.150" -SubnetMask "255.255.255.0" -State Active
Set-DhcpServerv4OptionValue -ScopeId "10.10.10.0" -Router "10.10.10.1" -DnsServer "10.10.20.10", "10.10.20.11" -DnsDomain "corp.lab.local"

Add-DhcpServerv4Scope -Name "VLAN30-Clients" -StartRange "10.10.30.100" -EndRange "10.10.30.200" -SubnetMask "255.255.255.0" -State Active
Set-DhcpServerv4OptionValue -ScopeId "10.10.30.0" -Router "10.10.30.1" -DnsServer "10.10.20.10", "10.10.20.11" -DnsDomain "corp.lab.local"

Restart-Service DHCPServer
