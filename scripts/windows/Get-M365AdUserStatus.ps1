<#
.SYNOPSIS
    Looks up a user's Active Directory or Microsoft 365 account status without making changes.

.DESCRIPTION
    Read-only helper for service desk triage. Reports whether an account is
    enabled, locked out, password-expired, last logon details when available,
    and group membership.

    The script never unlocks accounts, resets passwords, or changes group
    membership.

    Prerequisites
    -------------
    Active Directory source
      - RSAT Active Directory PowerShell module (Get-ADUser)
      - Domain connectivity, or a reachable domain controller
      - An account that can read user and group objects

    Microsoft Graph source
      - Microsoft.Graph.Users and Microsoft.Graph.Groups modules
      - Connect-MgGraph with delegated or application permissions such as:
          User.Read.All
          GroupMember.Read.All
      - Optional: AuditLog.Read.All if you later extend sign-in lookups

    Auto source tries Active Directory first, then Microsoft Graph.

.PARAMETER Identity
    User principal name, sAMAccountName, mail address, or object ID.

.PARAMETER Source
    Directory source: Auto, ActiveDirectory, or MicrosoftGraph. Default: Auto.

.PARAMETER Server
    Optional domain controller host name for Active Directory lookups.

.PARAMETER OutputDirectory
    Folder for the timestamped report. Created if it does not exist.
    Default: .\Reports under the current working directory.

.PARAMETER Help
    Show this help text and exit.

.EXAMPLE
    .\Get-M365AdUserStatus.ps1 -Identity alex.lee

.EXAMPLE
    .\Get-M365AdUserStatus.ps1 -Identity alex.lee@contoso.com -Source MicrosoftGraph

.EXAMPLE
    .\Get-M365AdUserStatus.ps1 -Help

.NOTES
    Read-only. Requires directory read permissions. Does not store credentials.
    Personal portfolio project. Not an official employer tool.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateLength(0, 256)]
    [string]$Identity = '',

    [Parameter()]
    [ValidateSet('Auto', 'ActiveDirectory', 'MicrosoftGraph')]
    [string]$Source = 'Auto',

    [Parameter()]
    [ValidateLength(0, 253)]
    [string]$Server = '',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$OutputDirectory = (Join-Path -Path (Get-Location).Path -ChildPath 'Reports'),

    [Parameter()]
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-ScriptHelp {
    Get-Help -Name $PSCommandPath -Full | Out-String | Write-Output
}

function Write-ReportLine {
    param(
        [AllowEmptyString()]
        [string]$Message = ''
    )
    $script:ReportLines.Add($Message) | Out-Null
    Write-Output $Message
}

function Write-ReportSection {
    param([string]$Title)
    Write-ReportLine ''
    Write-ReportLine ('=' * 72)
    Write-ReportLine $Title
    Write-ReportLine ('=' * 72)
}

function Test-ModuleAvailable {
    param([string]$Name)
    $module = Get-Module -ListAvailable -Name $Name | Select-Object -First 1
    return ($null -ne $module)
}

function Get-ActiveDirectoryUserStatus {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UserIdentity,

        [Parameter()]
        [string]$DomainController = ''
    )

    if (-not (Test-ModuleAvailable -Name 'ActiveDirectory')) {
        throw 'The ActiveDirectory module is not installed. Install RSAT: Active Directory Domain Services and Lightweight Directory Services Tools.'
    }

    Import-Module -Name ActiveDirectory -ErrorAction Stop

    $properties = @(
        'DisplayName',
        'UserPrincipalName',
        'SamAccountName',
        'Enabled',
        'LockedOut',
        'PasswordExpired',
        'PasswordLastSet',
        'LastLogonDate',
        'AccountExpirationDate',
        'mail',
        'DistinguishedName',
        'CanonicalName'
    )

    $adParams = @{
        Identity   = $UserIdentity
        Properties = $properties
        ErrorAction = 'Stop'
    }
    if (-not [string]::IsNullOrWhiteSpace($DomainController)) {
        $adParams['Server'] = $DomainController
    }

    $user = Get-ADUser @adParams
    $groups = @()
    try {
        $groupParams = @{
            Identity    = $user.DistinguishedName
            ErrorAction = 'Stop'
        }
        if (-not [string]::IsNullOrWhiteSpace($DomainController)) {
            $groupParams['Server'] = $DomainController
        }
        $groups = @(Get-ADPrincipalGroupMembership @groupParams | Sort-Object -Property Name)
    }
    catch {
        $groups = @()
        Write-ReportLine "Group membership lookup failed: $($_.Exception.Message)"
    }

    return [pscustomobject]@{
        Source                 = 'ActiveDirectory'
        DisplayName            = $user.DisplayName
        UserPrincipalName      = $user.UserPrincipalName
        SamAccountName         = $user.SamAccountName
        Mail                   = $user.mail
        Enabled                = $user.Enabled
        LockedOut              = $user.LockedOut
        PasswordExpired        = $user.PasswordExpired
        PasswordLastSet        = $user.PasswordLastSet
        LastLogonDate          = $user.LastLogonDate
        AccountExpirationDate  = $user.AccountExpirationDate
        DistinguishedName      = $user.DistinguishedName
        Groups                 = @($groups | ForEach-Object { $_.Name })
    }
}

function Get-MicrosoftGraphUserStatus {
    param(
        [Parameter(Mandatory = $true)]
        [string]$UserIdentity
    )

    if (-not (Test-ModuleAvailable -Name 'Microsoft.Graph.Users')) {
        throw 'Microsoft.Graph.Users is not installed. Install-Module Microsoft.Graph.Users, Microsoft.Graph.Groups -Scope CurrentUser'
    }

    Import-Module -Name Microsoft.Graph.Users -ErrorAction Stop
    Import-Module -Name Microsoft.Graph.Authentication -ErrorAction SilentlyContinue

    $context = $null
    $mgContext = Get-Command -Name Get-MgContext -ErrorAction SilentlyContinue
    if ($null -ne $mgContext) {
        $context = Get-MgContext
    }
    if ($null -eq $context) {
        throw 'No Microsoft Graph session. Run Connect-MgGraph -Scopes User.Read.All, GroupMember.Read.All and retry. This script does not prompt for credentials.'
    }

    $escaped = $UserIdentity.Replace("'", "''")
    $filter = "userPrincipalName eq '$escaped' or mail eq '$escaped' or id eq '$escaped'"
    $user = $null
    try {
        $user = Get-MgUser -UserId $UserIdentity -Property 'id,displayName,userPrincipalName,mail,accountEnabled,onPremisesSamAccountName,onPremisesSyncEnabled,lastPasswordChangeDateTime,createdDateTime' -ErrorAction Stop
    }
    catch {
        $graphUsers = @(Get-MgUser -Filter $filter -Property 'id,displayName,userPrincipalName,mail,accountEnabled,onPremisesSamAccountName,onPremisesSyncEnabled,lastPasswordChangeDateTime,createdDateTime' -ErrorAction Stop)
        if ($graphUsers.Count -eq 1) {
            $user = $graphUsers[0]
        }
        elseif ($graphUsers.Count -gt 1) {
            throw "Multiple Microsoft Graph users matched '$UserIdentity'. Use a unique UPN or object ID."
        }
        else {
            throw "No Microsoft Graph user matched '$UserIdentity'."
        }
    }

    $groups = @()
    try {
        if (Test-ModuleAvailable -Name 'Microsoft.Graph.Groups') {
            Import-Module -Name Microsoft.Graph.Groups -ErrorAction SilentlyContinue
        }
        $memberOf = @(Get-MgUserMemberOf -UserId $user.Id -ErrorAction Stop)
        $groups = @(
            foreach ($entry in $memberOf) {
                if ($entry.AdditionalProperties -and $entry.AdditionalProperties.ContainsKey('displayName')) {
                    $entry.AdditionalProperties['displayName']
                }
                else {
                    $entry.Id
                }
            }
        )
    }
    catch {
        Write-ReportLine "Group membership lookup failed: $($_.Exception.Message)"
    }

    $lockedOut = 'Not available from this Graph lookup'
    return [pscustomobject]@{
        Source                 = 'MicrosoftGraph'
        DisplayName            = $user.DisplayName
        UserPrincipalName      = $user.UserPrincipalName
        SamAccountName         = $user.OnPremisesSamAccountName
        Mail                   = $user.Mail
        Enabled                = $user.AccountEnabled
        LockedOut              = $lockedOut
        PasswordExpired        = 'Not available from this Graph lookup'
        PasswordLastSet        = $user.LastPasswordChangeDateTime
        LastLogonDate          = 'Requires AuditLog.Read.All / sign-in logs; not queried'
        AccountExpirationDate  = $null
        DistinguishedName      = $user.Id
        Groups                 = $groups
        OnPremisesSyncEnabled  = $user.OnPremisesSyncEnabled
    }
}

if ($Help) {
    Show-ScriptHelp
    exit 0
}

if ([string]::IsNullOrWhiteSpace($Identity)) {
    Write-Error 'Identity is required. Example: .\Get-M365AdUserStatus.ps1 -Identity alex.lee   Use -Help for prerequisites.'
    exit 1
}

$script:ReportLines = New-Object System.Collections.Generic.List[string]
$startedAt = Get-Date
$timeStamp = $startedAt.ToString('yyyyMMdd-HHmmss')
$safeIdentity = ($Identity -replace '[\\/:*?"<>|]', '_')

try {
    if (-not (Test-Path -LiteralPath $OutputDirectory)) {
        New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    }
}
catch {
    Write-Error "Unable to create output directory '$OutputDirectory': $($_.Exception.Message)"
    exit 1
}

$reportPath = Join-Path -Path $OutputDirectory -ChildPath "UserStatus-$safeIdentity-$timeStamp.txt"

Write-ReportLine 'IT Troubleshooting Toolkit - User Account Status (read-only)'
Write-ReportLine "Identity     : $Identity"
Write-ReportLine "Requested    : $Source"
Write-ReportLine "Started      : $($startedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine 'Mode         : read-only (no unlock, reset, or group changes)'

$result = $null
$lookupErrors = New-Object System.Collections.Generic.List[string]

if ($Source -eq 'ActiveDirectory' -or $Source -eq 'Auto') {
    try {
        Write-ReportSection 'Active Directory lookup'
        $result = Get-ActiveDirectoryUserStatus -UserIdentity $Identity -DomainController $Server
    }
    catch {
        $lookupErrors.Add("Active Directory: $($_.Exception.Message)") | Out-Null
        Write-ReportLine "Active Directory lookup failed: $($_.Exception.Message)"
        if ($Source -eq 'ActiveDirectory') {
            $result = $null
        }
    }
}

if ($null -eq $result -and ($Source -eq 'MicrosoftGraph' -or $Source -eq 'Auto')) {
    try {
        Write-ReportSection 'Microsoft Graph lookup'
        $result = Get-MicrosoftGraphUserStatus -UserIdentity $Identity
    }
    catch {
        $lookupErrors.Add("Microsoft Graph: $($_.Exception.Message)") | Out-Null
        Write-ReportLine "Microsoft Graph lookup failed: $($_.Exception.Message)"
    }
}

if ($null -eq $result) {
    Write-ReportSection 'Lookup failed'
    Write-ReportLine 'No directory source returned a user.'
    Write-ReportLine 'Prerequisites:'
    Write-ReportLine ' - Active Directory: RSAT ActiveDirectory module, domain connectivity, read access'
    Write-ReportLine ' - Microsoft Graph: Microsoft.Graph.Users/Groups, Connect-MgGraph with User.Read.All and GroupMember.Read.All'
    foreach ($item in $lookupErrors) {
        Write-ReportLine " - $item"
    }
    try {
        $script:ReportLines | Set-Content -LiteralPath $reportPath -Encoding UTF8
        Write-Output "Wrote report: $reportPath"
    }
    catch {
        Write-Error "Failed to write report '$reportPath': $($_.Exception.Message)"
    }
    exit 1
}

Write-ReportSection 'Account status'
Write-ReportLine "Source                 : $($result.Source)"
Write-ReportLine "Display name           : $($result.DisplayName)"
Write-ReportLine "User principal name    : $($result.UserPrincipalName)"
Write-ReportLine "sAMAccountName         : $($result.SamAccountName)"
Write-ReportLine "Mail                   : $($result.Mail)"
Write-ReportLine "Enabled                : $($result.Enabled)"
Write-ReportLine "Locked out             : $($result.LockedOut)"
Write-ReportLine "Password expired       : $($result.PasswordExpired)"
Write-ReportLine "Password last set      : $($result.PasswordLastSet)"
Write-ReportLine "Last logon             : $($result.LastLogonDate)"
Write-ReportLine "Account expiration     : $($result.AccountExpirationDate)"
Write-ReportLine "Distinguished name/ID  : $($result.DistinguishedName)"
if ($result.PSObject.Properties.Name -contains 'OnPremisesSyncEnabled') {
    Write-ReportLine "On-premises sync       : $($result.OnPremisesSyncEnabled)"
}

Write-ReportSection 'Group membership'
if ($null -eq $result.Groups -or @($result.Groups).Count -eq 0) {
    Write-ReportLine 'No groups were returned.'
}
else {
    foreach ($group in @($result.Groups | Sort-Object)) {
        Write-ReportLine " - $group"
    }
}

Write-ReportSection 'Service desk notes'
Write-ReportLine 'This lookup is read-only. Follow the password reset and lockout runbook for approved remediation.'
Write-ReportLine 'Confirm identity with the documented verification steps before discussing account details.'

$finishedAt = Get-Date
Write-ReportSection 'Summary'
Write-ReportLine "Finished     : $($finishedAt.ToString('yyyy-MM-dd HH:mm:ss K'))"
Write-ReportLine "Report       : $reportPath"

try {
    $script:ReportLines | Set-Content -LiteralPath $reportPath -Encoding UTF8
}
catch {
    Write-Error "Failed to write report '$reportPath': $($_.Exception.Message)"
    exit 1
}

Write-Output ''
Write-Output "Wrote report: $reportPath"
exit 0
