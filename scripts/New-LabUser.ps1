#Requires -Version 5.1
#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Previews, or explicitly confirms creation of, one lab-only Active Directory user.

.DESCRIPTION
    The safe default is preview only. The script validates the identity, confirms that
    the OU exists, checks for a duplicate account, and displays the New-ADUser command.
    It makes no change unless -ConfirmCreate is supplied and ShouldProcess allows it.

    No password is hard-coded or generated. For actual creation, supply a temporary
    lab-only password interactively as a SecureString through -InitialPassword. The
    script never prints it. New users are enabled and required to change the password
    at first logon. Use only in an isolated training domain.

.PARAMETER SamAccountName
    Lab logon name, up to 20 characters using letters, numbers, underscore, period,
    or hyphen. A trailing period is not allowed.

.PARAMETER DisplayName
    Display name for the lab user.

.PARAMETER OUPath
    Distinguished name of the destination OU, for example
    OU=LabUsers,OU=Lab-Domain,DC=lab,DC=local.

.PARAMETER GivenName
    Optional given name.

.PARAMETER Surname
    Optional surname.

.PARAMETER UserPrincipalName
    Optional UPN. If omitted, it is built from SamAccountName and the connected
    domain DNS suffix. No external UPN suffix/trust is assumed.

.PARAMETER Server
    Optional domain controller FQDN or address.

.PARAMETER InitialPassword
    Optional SecureString. Required for actual creation; not required for preview
    or -WhatIf. Do not pass plaintext on a command line.

.PARAMETER ConfirmCreate
    Explicitly allows the New-ADUser operation. -WhatIf still prevents execution.

.EXAMPLE
    .\New-LabUser.ps1 -SamAccountName 'lab.user01' -DisplayName 'Lab User 01' `
      -OUPath 'OU=LabUsers,OU=Lab-Domain,DC=lab,DC=local'

.EXAMPLE
    .\New-LabUser.ps1 -SamAccountName 'lab.user01' -DisplayName 'Lab User 01' `
      -OUPath 'OU=LabUsers,OU=Lab-Domain,DC=lab,DC=local' -ConfirmCreate -WhatIf

.EXAMPLE
    $initialPassword = Read-Host 'Temporary lab-only password' -AsSecureString
    try {
        .\New-LabUser.ps1 -SamAccountName 'lab.user01' -DisplayName 'Lab User 01' `
          -OUPath 'OU=LabUsers,OU=Lab-Domain,DC=lab,DC=local' `
          -InitialPassword $initialPassword -ConfirmCreate
    }
    finally {
        $initialPassword = $null
    }
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('^[A-Za-z0-9_.-]{1,20}$')]
    [ValidateScript({
        if ($_ -eq '.' -or $_ -eq '..' -or $_.EndsWith('.')) {
            throw 'SamAccountName cannot be a dot, a double dot, or end with a period.'
        }
        return $true
    })]
    [string]$SamAccountName,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$DisplayName,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('(?i)^OU=.+,DC=.+')]
    [string]$OUPath,

    [string]$GivenName,

    [string]$Surname,

    [string]$UserPrincipalName,

    [string]$Server,

    [SecureString]$InitialPassword,

    [switch]$ConfirmCreate
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    if ($null -ne $InitialPassword -and $InitialPassword.Length -eq 0) {
        throw 'InitialPassword is empty. Supply a SecureString created with Read-Host -AsSecureString.'
    }

    $adServerParameters = @{}
    if (-not [string]::IsNullOrWhiteSpace($Server)) {
        $adServerParameters['Server'] = $Server
    }

    $directoryDomain = Get-ADDomain @adServerParameters -ErrorAction Stop

    $existingUsers = @(
        Get-ADUser -Filter { SamAccountName -eq $SamAccountName } @adServerParameters -ErrorAction Stop
    )
    if ($existingUsers.Count -gt 0) {
        throw "An AD user with SamAccountName '$SamAccountName' already exists. No account was created."
    }

    $destinationOu = Get-ADOrganizationalUnit -Identity $OUPath @adServerParameters -ErrorAction Stop
    if ($null -eq $destinationOu) {
        throw "The destination OU '$OUPath' was not found."
    }

    $upn = $UserPrincipalName
    if ([string]::IsNullOrWhiteSpace($upn)) {
        $upn = "$SamAccountName@$($directoryDomain.DNSRoot)"
    }
    elseif (-not $upn.EndsWith("@$($directoryDomain.DNSRoot)", [StringComparison]::OrdinalIgnoreCase)) {
        throw "UserPrincipalName must use the connected domain suffix '@$($directoryDomain.DNSRoot)'."
    }

    $LabUserParameters = [ordered]@{
        Name                   = $DisplayName
        SamAccountName         = $SamAccountName
        UserPrincipalName      = $upn
        Path                   = $OUPath
        Enabled                = $true
        ChangePasswordAtLogon  = $true
    }

    if (-not [string]::IsNullOrWhiteSpace($GivenName)) {
        $LabUserParameters['GivenName'] = $GivenName
    }
    if (-not [string]::IsNullOrWhiteSpace($Surname)) {
        $LabUserParameters['Surname'] = $Surname
    }
    if ($ConfirmCreate -and -not $WhatIfPreference -and $null -ne $InitialPassword) {
        $LabUserParameters['AccountPassword'] = $InitialPassword
    }

    $parameterNames = @($LabUserParameters.Keys | Sort-Object)
    $previewLines = New-Object 'System.Collections.Generic.List[string]'
    [void]$previewLines.Add('New-ADUser \')

    for ($index = 0; $index -lt $parameterNames.Count; $index++) {
        $key = $parameterNames[$index]
        $value = $LabUserParameters[$key]

        if ($key -eq 'AccountPassword') {
            $valueText = '$InitialPassword'
        }
        elseif ($value -is [bool]) {
            $valueText = if ($value) { '$true' } else { '$false' }
        }
        else {
            $text = [string]$value
            $valueText = "'" + $text.Replace("'", "''") + "'"
        }

        $line = "  -$key $valueText"
        if ($index -lt ($parameterNames.Count - 1)) {
            $line += ' \'
        }
        [void]$previewLines.Add($line)
    }

    Write-Host 'Validated lab-user command preview:'
    Write-Host ($previewLines -join [Environment]::NewLine)
    Write-Host ''

    if ($ConfirmCreate -and -not $WhatIfPreference -and $null -eq $InitialPassword) {
        throw 'Actual creation requires -InitialPassword as a SecureString. Use Read-Host -AsSecureString. No account was created.'
    }

    if (-not $ConfirmCreate) {
        Write-Host 'Preview only: no account was created.'
        Write-Host 'Use -ConfirmCreate -WhatIf for a WhatIf check. For actual creation, supply -InitialPassword as a SecureString and -ConfirmCreate.'
        if ($null -ne $InitialPassword) {
            Write-Host 'A password parameter was supplied, but -ConfirmCreate was not set; it was not used or displayed.'
        }
        return
    }

    if ($PSCmdlet.ShouldProcess($SamAccountName, "Create enabled AD lab user in '$OUPath'")) {
        try {
            New-ADUser @LabUserParameters -ErrorAction Stop
            Write-Host "Created lab user '$SamAccountName' in '$OUPath'."
            Write-Host 'The temporary password was not printed. The user must reset it at first logon.'
            Write-Host 'Add the account only to the intended lab groups and record sanitized verification output.'
        }
        catch {
            throw "New-ADUser failed: $($_.Exception.Message)"
        }
    }
}
catch {
    Write-Error "Lab user operation stopped: $($_.Exception.Message)"
    exit 1
}
finally {
    $InitialPassword = $null
    $LabUserParameters = $null
}
