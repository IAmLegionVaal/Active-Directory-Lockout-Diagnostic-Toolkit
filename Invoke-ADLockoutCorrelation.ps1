#requires -Version 5.1
<#
.SYNOPSIS
    Correlate per-DC account state and optional lockout events.
.DESCRIPTION
    Original read-only diagnostic. Reports contain sensitive directory metadata. Store securely.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Server,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$SamAccountName,
    [ValidateRange(1,168)][int]$Hours = 24,
    [ValidateRange(1,10000)][int]$MaxEventsPerDC = 1000,
    [switch]$IncludeEvents,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$OutputPath
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory -ErrorAction Stop
$run = Join-Path $OutputPath ('AD-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $run -Force | Out-Null
$results = [ordered]@{}
function Invoke-Check {
    param([string]$Name,[scriptblock]$Check)
    try {
        $data = @(& $Check)
        $results[$Name] = [ordered]@{ Status = 'Collected'; Count = $data.Count; Data = $data; Error = $null }
    } catch {
        $results[$Name] = [ordered]@{ Status = 'Error'; Count = 0; Data = @(); Error = $_.Exception.Message }
        Write-Warning ('{0}: {1}' -f $Name,$_.Exception.Message)
    }
}
function Complete-Report {
    $report = [ordered]@{ GeneratedUtc = [datetime]::UtcNow.ToString('o'); Server = $Server; Checks = $results }
    $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $run 'report.json') -Encoding UTF8
    $rows = foreach ($name in $results.Keys) {
        $item = $results[$name]
        if ($item.Count -gt 0) {
            $item.Data | Export-Csv -LiteralPath (Join-Path $run ($name + '.csv')) -NoTypeInformation -Encoding UTF8
        }
        [pscustomobject]@{ Check = $name; Status = $item.Status; Count = $item.Count; Error = $item.Error }
    }
    $rows | ConvertTo-Html -Title 'AD diagnostic evidence' -PreContent '<h1>AD diagnostic evidence</h1><p>Collected is not a health verdict. Review the JSON and CSV evidence.</p>' | Set-Content -LiteralPath (Join-Path $run 'summary.html') -Encoding UTF8
    Write-Host ('Reports saved to: ' + $run)
    if (@($results.Values | Where-Object { $_.Status -eq 'Error' }).Count -gt 0) { exit 2 }
}

$user = Get-ADUser -Identity $SamAccountName -Server $Server
$domain = Get-ADDomain -Server $Server
$dcs = @(Get-ADDomainController -Filter * -Server $Server)
$start = (Get-Date).AddHours(-$Hours)
foreach ($dc in $dcs) {
    $name = $dc.HostName
    $suffix = $name -replace '[^a-zA-Z0-9.-]','_'
    Invoke-Check ('account_' + $suffix) {
        Get-ADUser -Identity $user.DistinguishedName -Server $name -Properties badPwdCount,LastBadPasswordAttempt,LockedOut,lockoutTime | Select-Object @{n='DC';e={$name}},@{n='IsPDC';e={$name -eq $domain.PDCEmulator}},SamAccountName,Enabled,LockedOut,badPwdCount,LastBadPasswordAttempt,lockoutTime
    }
    if ($IncludeEvents) {
        Invoke-Check ('events_' + $suffix) {
            try {
                $events = @(Get-WinEvent -ComputerName $name -FilterHashtable @{LogName='Security';Id=4740;StartTime=$start} -MaxEvents $MaxEventsPerDC -ErrorAction Stop)
            } catch {
                if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { $events = @() } else { throw }
            }
            if ($events.Count -eq $MaxEventsPerDC) { Write-Warning ('Event limit reached on ' + $name + '; results may be incomplete.') }
            [pscustomobject]@{ DC=$name; RecordType='ScanCoverage'; TimeCreated=$null; Account=$null; CallerComputer=$null; RecordId=$null; EventsScanned=$events.Count; LimitReached=($events.Count -eq $MaxEventsPerDC) }
            foreach ($event in $events) {
                [xml]$xml = $event.ToXml()
                $fields = @{}
                foreach ($field in $xml.Event.EventData.Data) { $fields[[string]$field.Name] = [string]$field.'#text' }
                if ($fields['TargetSid'] -eq $user.SID.Value -or ($fields['TargetUserName'] -eq $user.SamAccountName -and -not $fields['TargetSid'])) {
                    [pscustomobject]@{ DC=$name; RecordType='Lockout'; TimeCreated=$event.TimeCreated; Account=$fields['TargetUserName']; CallerComputer=$fields['CallerComputerName']; RecordId=$event.RecordId; EventsScanned=$null; LimitReached=$null }
                }
            }
        }
    }
}
Complete-Report
