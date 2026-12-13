# Active Directory Lockout Diagnostic Toolkit

> **Related current workflow:** For the root-cause-focused evidence and remediation project, see [Account Lockout Root Cause Analyzer](https://github.com/IAmLegionVaal/Account-Lockout-Root-Cause-Analyzer). This repository remains available as the broader guarded account-recovery variant.

A PowerShell toolkit for Active Directory lockout diagnosis and selected guarded account recovery actions.

## Diagnostic script

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\Active_Directory_Lockout_Diagnostic_Toolkit.ps1 -SamAccountName jsmith
```

## Repair script

Preview an unlock:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\Active_Directory_Lockout_Repair_Toolkit.ps1 -SamAccountName jsmith -UnlockAccount -DryRun
```

Examples:

```powershell
.\Active_Directory_Lockout_Repair_Toolkit.ps1 -SamAccountName jsmith -UnlockAccount
.\Active_Directory_Lockout_Repair_Toolkit.ps1 -SamAccountName jsmith -EnableAccount
.\Active_Directory_Lockout_Repair_Toolkit.ps1 -SamAccountName jsmith -RequirePasswordChange
.\Active_Directory_Lockout_Repair_Toolkit.ps1 -SamAccountName jsmith -UnlockAccount -PurgeKerberosTickets -Yes
```

## Repair behavior

- Requires an elevated Windows PowerShell session and the RSAT Active Directory module.
- Exports the user's current state to JSON before any directory change.
- Supports explicit account unlock, enablement, password-change-at-next-logon and current-session Kerberos-ticket purge actions.
- Refuses automated changes to accounts marked as protected administrative accounts.
- Provides `-DryRun`, confirmation or `-Yes`, timestamped logs, post-change verification and distinct exit codes.

Exit codes are `0` success, `2` invalid input, `3` missing privileges or prerequisites, `4` cancelled, `5` action failure and `6` verification failure.

## Safety

Use the diagnostic report to identify the lockout source first. The repair script does not reset passwords, delete cached credentials, change lockout policy or modify protected administrative accounts.

## Maintainer

IAmLegionVaal

## Per-DC lockout correlation

```powershell
.\Invoke-ADLockoutCorrelation.ps1 -Server dc01.contoso.example -SamAccountName jsmith -OutputPath C:\SecureReports -IncludeEvents
```

Per-DC bad-password counters, lockout state and optional bounded Security event 4740 search with caller computer and explicit coverage. Requires event-log read permissions and remote event connectivity; event retention and limits affect completeness. Caller computer is a lead, not attribution; counters are not replicated.

Requires Windows PowerShell 5.1, RSAT ActiveDirectory and appropriate read permissions; optional checks may require additional Microsoft modules. Reports contain sensitive directory metadata; use an access-controlled local output folder and do not commit reports. The script returns exit code 2 if a collected check errors; terminating prerequisites fail separately. `Collected` means evidence was retrieved, not that a check passed. Omitted optional checks are not assessed. Existing audit and repair entry points are unchanged.

Design inspiration: [ADEssentials](https://github.com/EvotecIT/ADEssentials). This implementation uses native Microsoft cmdlets; no upstream source or automatic third-party installation is included.

Validation: run in an authorised Windows AD lab with a reachable DC and repeat with denied access/unreachable DC. Review partial error reporting and confirm no directory changes. Live AD validation is required before production use.
