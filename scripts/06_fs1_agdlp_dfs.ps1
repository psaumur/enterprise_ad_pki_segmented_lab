<#
.SYNOPSIS
    Configures FS-1 (10.10.20.22) with File Server & DFS roles, AGDLP security groups,
    NTFS/SMB share permissions, and a Domain-Based DFS Namespace with Access-Based Enumeration (ABE).
#>

# 1: Assign Static IP, Join Domain & Rename to FS-1 (Run on FS-1)
# ==============================================================================
$Adapter = (Get-NetAdapter | Where-Object Status -eq "Up")[0].Name
New-NetIPAddress -InterfaceAlias $Adapter -IPAddress "10.10.20.22" -PrefixLength 24 -DefaultGateway "10.10.20.1"
Set-DnsClientServerAddress -InterfaceAlias $Adapter -ServerAddresses "10.10.20.10", "10.10.20.11"

$Cred = Get-Credential -UserName "CORP\Administrator" -Message "Enter Domain Admin password"
Add-Computer -DomainName "corp.lab.local" -NewName "FS-1" -Credential $Cred -Restart -Force

# 2: Create Test Users & AGDLP Security Groups (Run on DC1 or MGMT-PC)
# ==============================================================================
$Pass = ConvertTo-SecureString "ReplaceWithUserPassword!" -AsPlainText -Force
New-ADUser -Name "Alice HR" -SamAccountName "alice" -UserPrincipalName "alice@corp.lab.local" -AccountPassword $Pass -Enabled $true
New-ADUser -Name "Bob Finance" -SamAccountName "bob" -UserPrincipalName "bob@corp.lab.local" -AccountPassword $Pass -Enabled $true

# Global Groups (Department / Role Membership)
New-ADGroup -Name "GG_HR_Staff" -GroupScope Global -GroupCategory Security
New-ADGroup -Name "GG_Finance_Staff" -GroupScope Global -GroupCategory Security
Add-ADGroupMember -Identity "GG_HR_Staff" -Members "alice"
Add-ADGroupMember -Identity "GG_Finance_Staff" -Members "bob"

# Domain Local Groups (Resource Permissions on FS-1)
New-ADGroup -Name "DL_Share_HR_Modify" -GroupScope DomainLocal -GroupCategory Security
New-ADGroup -Name "DL_Share_Finance_Modify" -GroupScope DomainLocal -GroupCategory Security

# Nest Global Groups into Domain Local Groups (AGDLP)
Add-ADGroupMember -Identity "DL_Share_HR_Modify" -Members "GG_HR_Staff"
Add-ADGroupMember -Identity "DL_Share_Finance_Modify" -Members "GG_Finance_Staff"

# 3: Install Roles, Configure NTFS/SMB & Create DFS Namespace (Run on FS-1)
# ==============================================================================
Install-WindowsFeature -Name FS-FileServer, FS-DFS-Namespace, RSAT-DFS-Mgmt-Con -IncludeManagementTools

# 3a. Create Department Share Directories & DFS Root Folder
New-Item -Path "C:\Shares\HR", "C:\Shares\Finance", "C:\DFSRoots\CorpFiles" -ItemType Directory -Force

# 3b. Enforce Explicit NTFS ACLs (Disable Inheritance, Grant AGDLP Domain Local Groups Modify)
$RuleSystem = New-Object System.Security.AccessControl.FileSystemAccessRule("NT AUTHORITY\SYSTEM", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")
$RuleAdmins = New-Object System.Security.AccessControl.FileSystemAccessRule("CORP\Domain Admins", "FullControl", "ContainerInherit,ObjectInherit", "None", "Allow")

foreach ($Dept in @("HR", "Finance")) {
    $Path = "C:\Shares\$Dept"
    $Acl = Get-Acl $Path
    $Acl.SetAccessRuleProtection($true, $false)

    $RuleDept = New-Object System.Security.AccessControl.FileSystemAccessRule("CORP\DL_Share_${Dept}_Modify", "Modify", "ContainerInherit,ObjectInherit", "None", "Allow")
    $Acl.AddAccessRule($RuleSystem)
    $Acl.AddAccessRule($RuleAdmins)
    $Acl.AddAccessRule($RuleDept)
    Set-Acl -Path $Path -AclObject $Acl
}

# 3c. Create Administrative SMB Shares with Access-Based Enumeration
New-SmbShare -Name "HR$" -Path "C:\Shares\HR" -FullAccess "Authenticated Users" -FolderEnumerationMode AccessBased
New-SmbShare -Name "Finance$" -Path "C:\Shares\Finance" -FullAccess "Authenticated Users" -FolderEnumerationMode AccessBased
New-SmbShare -Name "CorpFiles" -Path "C:\DFSRoots\CorpFiles" -FullAccess "Authenticated Users"

# 3d. Create Domain-Based DFS Namespace (\\corp.lab.local\CorpFiles) & Set Explicit ABE Access
New-DfsnRoot -Path "\\corp.lab.local\CorpFiles" -TargetPath "\\FS-1\CorpFiles" -Type DomainV2 -EnableAccessBasedEnumeration $true
New-DfsnFolder -Path "\\corp.lab.local\CorpFiles\HR" -TargetPath "\\FS-1\HR$"
New-DfsnFolder -Path "\\corp.lab.local\CorpFiles\Finance" -TargetPath "\\FS-1\Finance$"

Grant-DfsnAccess -Path "\\corp.lab.local\CorpFiles\HR" -AccountName "CORP\DL_Share_HR_Modify"
Grant-DfsnAccess -Path "\\corp.lab.local\CorpFiles\HR" -AccountName "CORP\Domain Admins"

Grant-DfsnAccess -Path "\\corp.lab.local\CorpFiles\Finance" -AccountName "CORP\DL_Share_Finance_Modify"
Grant-DfsnAccess -Path "\\corp.lab.local\CorpFiles\Finance" -AccountName "CORP\Domain Admins"

Restart-Service Dfs
