#Requires -Version 5.1
<#
.SYNOPSIS
    Performs read-only checks of domain membership, DNS, AD DS, objects, and GPO results.

.DESCRIPTION
    This script queries the local computer and Active Directory. It does not create,
    modify, reset, delete, or export directory objects, policies, or files. Importing
    a Windows PowerShell module only loads it into the current process.

    Run on a domain-joined lab VM. A WARN result is not a successful validation.
    The script exits 1 if any check fails, 2 for missing domain context, and 0
    when all checks pass or only warnings are present.

.PARAMETER Domain
    DNS name of the domain to verify. Defaults to USERDNSDOMAIN.

.PARAMETER DomainController
    Optional domain controller FQDN or address used for directory queries.

.PARAMETER ExpectedDnsServer
    Optional DNS server address that at least one active IPv4 adapter must use.

.EXAMPLE
    .\Verify-Domain.ps1 -Domain 'lab.local' -ExpectedDnsServer '10.0.10.10'

.EXAMPLE
    .\Verify-Domain.ps1 -Domain 'lab.local' -DomainController 'DC01.lab.local'
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateNotNullOrEmpty()]
    [string]$Domain = $env:USERDNSDOMAIN,

    [string]$DomainController,

    [string]$ExpectedDnsServer
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:Results = New-Object 'System.Collections.Generic.List[object]'

function Invoke-LabCheck {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [scriptblock]$Check
    )

    try {
        $checkResult = & $Check
        if ($null -eq $checkResult) {
            throw 'The check returned no result.'
        }

        $status = [string]$checkResult.Status
        if ($status -notin @('PASS', 'WARN', 'FAIL')) {
            throw "Unexpected check status: $status"
        }

        $detail = [string]$checkResult.Detail
    }
    catch {
        $status = 'FAIL'
        $detail = $_.Exception.Message
    }

    [void]$script:Results.Add([pscustomobject]@{
        Check  = $Name
        Status = $status
        Detail = $detail
    })
}

Write-Host 'Windows Server AD Lab read-only verification'
Write-Host "Expected domain: $Domain"
Write-Host "Current identity: $([Security.Principal.WindowsIdentity]::GetCurrent().Name)"
Write-Host 'No directory, policy, computer, or file changes are performed.'
Write-Host ''

if ([string]::IsNullOrWhiteSpace($Domain)) {
    Write-Error 'No domain was supplied and USERDNSDOMAIN is empty. Pass -Domain explicitly.'
    exit 2
}

$adServerParameters = @{}
if (-not [string]::IsNullOrWhiteSpace($DomainController)) {
    $adServerParameters['Server'] = $DomainController
}

Invoke-LabCheck -Name 'Domain membership' -Check {
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    if (-not [bool]$computer.PartOfDomain) {
        throw 'This computer is not joined to a domain.'
    }

    if (-not [string]::Equals([string]$computer.Domain, $Domain, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Joined domain '$($computer.Domain)' does not match expected domain '$Domain'."
    }

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "Computer '$($computer.Name)' is joined to '$($computer.Domain)'."
    }
}

Invoke-LabCheck -Name 'Client DNS configuration' -Check {
    $adapters = @(
        Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object { @($_.ServerAddresses).Count -gt 0 }
    )

    if ($adapters.Count -eq 0) {
        throw 'No IPv4 DNS server is configured on any adapter.'
    }

    if (-not [string]::IsNullOrWhiteSpace($ExpectedDnsServer)) {
        $matchingAdapters = @(
            $adapters | Where-Object { $_.ServerAddresses -contains $ExpectedDnsServer }
        )
        if ($matchingAdapters.Count -eq 0) {
            throw "Expected DNS server '$ExpectedDnsServer' is not configured on an IPv4 adapter."
        }
    }

    $configured = @(
        $adapters | ForEach-Object {
            '{0}: {1}' -f $_.InterfaceAlias, (($_.ServerAddresses) -join ', ')
        }
    ) -join '; '

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "Configured DNS: $configured"
    }
}

Invoke-LabCheck -Name 'DNS discovery records' -Check {
    $domainRecords = @(
        Resolve-DnsName -Name $Domain -Type A -DnsOnly -ErrorAction Stop |
            Where-Object { $_.Type -eq 'A' }
    )
    if ($domainRecords.Count -eq 0) {
        throw "No A record was returned for '$Domain'."
    }

    $ldapRecords = @(
        Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$Domain" -Type SRV -DnsOnly -ErrorAction Stop |
            Where-Object { $_.Type -eq 'SRV' }
    )
    if ($ldapRecords.Count -eq 0) {
        throw "No LDAP SRV record was returned for '$Domain'."
    }

    $addresses = ($domainRecords | ForEach-Object { $_.IPAddress }) -join ', '
    $ldapTargets = ($ldapRecords | ForEach-Object { $_.NameTarget }) -join ', '

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "A records: $addresses. LDAP SRV targets: $ldapTargets."
    }
}

Invoke-LabCheck -Name 'ActiveDirectory module' -Check {
    $availableModule = Get-Module -ListAvailable -Name ActiveDirectory -ErrorAction Stop |
        Select-Object -First 1
    if ($null -eq $availableModule) {
        throw 'The ActiveDirectory PowerShell module is not installed. Install AD DS management tools/RSAT on the lab VM.'
    }

    if (-not (Get-Module -Name ActiveDirectory)) {
        Import-Module -Name ActiveDirectory -ErrorAction Stop
    }

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "ActiveDirectory module version $($availableModule.Version) is available."
    }
}

Invoke-LabCheck -Name 'Domain and domain controllers' -Check {
    $directoryDomain = Get-ADDomain @adServerParameters -ErrorAction Stop
    $controllers = @(
        Get-ADDomainController -Filter '*' @adServerParameters -ErrorAction Stop |
            Sort-Object -Property Name
    )
    if ($controllers.Count -eq 0) {
        throw 'No domain controllers were returned by Active Directory.'
    }

    $controllerList = @(
        $controllers | ForEach-Object {
            '{0} | GC={1} | Site={2} | IPv4={3}' -f $_.Name, $_.IsGlobalCatalog, $_.Site, $_.IPv4Address
        }
    ) -join '; '

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "Forest=$($directoryDomain.Forest); Domain=$($directoryDomain.DNSRoot); NetBIOS=$($directoryDomain.NetBIOSName); Controllers=$controllerList"
    }
}

Invoke-LabCheck -Name 'Users and computers' -Check {
    $users = @(
        Get-ADUser -Filter '*' -Properties Enabled @adServerParameters -ErrorAction Stop |
            Sort-Object -Property SamAccountName
    )
    $computers = @(
        Get-ADComputer -Filter '*' -Properties Enabled @adServerParameters -ErrorAction Stop |
            Sort-Object -Property Name
    )

    if ($users.Count -eq 0) {
        throw 'No AD user objects were returned.'
    }
    if ($computers.Count -eq 0) {
        throw 'No AD computer objects were returned.'
    }

    $userList = @(
        $users | ForEach-Object { '{0} (Enabled={1})' -f $_.SamAccountName, $_.Enabled }
    ) -join '; '
    $computerList = @(
        $computers | ForEach-Object { '{0} (Enabled={1})' -f $_.Name, $_.Enabled }
    ) -join '; '

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "Users ($($users.Count)): $userList`nComputers ($($computers.Count)): $computerList"
    }
}

Invoke-LabCheck -Name 'Group Policy objects' -Check {
    $gpos = @(Get-GPO -All -Domain $Domain -ErrorAction Stop | Sort-Object -Property DisplayName)
    if ($gpos.Count -eq 0) {
        return [pscustomobject]@{
            Status = 'WARN'
            Detail = 'No GPOs were returned. Create and validate the planned lab policies before claiming policy deployment.'
        }
    }

    $gpoList = ($gpos | ForEach-Object { $_.DisplayName }) -join '; '
    [pscustomobject]@{
        Status = 'PASS'
        Detail = "$($gpos.Count) GPO(s): $gpoList"
    }
}

Invoke-LabCheck -Name 'Resultant Set of Policy for current user and computer' -Check {
    $groupPolicyModule = Get-Module -ListAvailable -Name GroupPolicy -ErrorAction Stop |
        Select-Object -First 1
    if ($null -eq $groupPolicyModule) {
        throw 'The GroupPolicy PowerShell module is not available. Install the GPMC management tools.'
    }

    if (-not (Get-Module -Name GroupPolicy)) {
        Import-Module -Name GroupPolicy -ErrorAction Stop
    }

    $policyXml = Get-GPResultantSetOfPolicy `
        -ReportType Xml `
        -User $env:USERNAME `
        -Computer $env:COMPUTERNAME `
        -ErrorAction Stop

    [xml]$policyDocument = ($policyXml -join [Environment]::NewLine)
    $appliedGpoNames = @(
        $policyDocument.SelectNodes('//*[local-name()="GPO"]/*[local-name()="Name"]') |
            ForEach-Object { $_.InnerText } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Select-Object -Unique
    )

    if ($appliedGpoNames.Count -eq 0) {
        return [pscustomobject]@{
            Status = 'WARN'
            Detail = 'RSoP completed but no applied GPO names were found. Review GPO links, filtering, and report parsing.'
        }
    }

    [pscustomobject]@{
        Status = 'PASS'
        Detail = "Applied GPOs: $($appliedGpoNames -join '; ')"
    }
}

foreach ($result in $script:Results) {
    Write-Host ('[{0}] {1}' -f $result.Status, $result.Check)
    if (-not [string]::IsNullOrWhiteSpace($result.Detail)) {
        $indentedDetail = $result.Detail -replace "`r?`n", "`n  "
        Write-Host "  $indentedDetail"
    }
}

$failed = @($script:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
$warned = @($script:Results | Where-Object { $_.Status -eq 'WARN' }).Count
$passed = @($script:Results | Where-Object { $_.Status -eq 'PASS' }).Count

Write-Host ''
Write-Host "Summary: PASS=$passed WARN=$warned FAIL=$failed"
if ($failed -gt 0) {
    Write-Host 'One or more checks failed. Review the details above.'
    exit 1
}

if ($warned -gt 0) {
    Write-Host 'Checks completed with warnings; warnings require review.'
}
else {
    Write-Host 'All read-only checks passed.'
}
exit 0
