### 3.1.27 - 2026.12.29

- Add `RunPackagePath` to all four cleanup commands. TestimoX Service can import the data behind the report, including each object with its decision and reason, pending objects with their due dates, action results, errors and the stored history. CleanupMonster includes the package writer from PSSharedGoods 0.0.315.
- Fix service account cleanup when a domain can't be read. The accounts of the previous domain were processed a second time, which could double the disable and delete limits. The domain is now skipped and the error is logged.
- Fix report-only computer cleanup, which showed an error for every selected computer and left its selection reason empty.

### 3.1.26 - 2026.11.03

- Classify every scoped cloud device before action limits, with reasons for candidates, exclusions, protection rules and pending stages in the Devices report.

### 3.1.25 - 2026.10.29

- Keep every scoped cloud device searchable in one standalone HTML report, with focused activity, registration, ownership, matching, protection and target-identity fields.
- Show selected actions and their rule reasons before action limits, separately from recorded attempts. Match records by target identifiers rather than device names.
- Include saved action-time decision evidence in Current Run, History and Pending Actions. Preserve full normalized action snapshots in the XML datastore and label fields missing from older snapshots.
- Expand cloud inventory summaries by default and wrap expandable details at wide and compact report widths.

### 3.1.22 - 2026.09.27

- Use compact PSWriteHTML email summary and result tables for AD computers, cloud devices, service accounts, and SID history, with outcomes, selection reasons, notes, and configured limits.
- Separate completed actions from WhatIf previews, report-only candidates, confirmation skips, failures, and partial results. Report actual staging and AD move limit stops and keep service-account limits separate per domain.
- Report each SID removal attempt independently and flag failed verification, including a SID still present after a successful removal call. Preserve unknown remaining counts when the verification read fails.
- Document sending the prepared email body through Mailozaurr and Microsoft Graph.

### 3.1.21 - 2026.09.26

- Record registered owner and UPN, Intune user UPN, compliance, and source-specific management details for attempted cloud-device actions in the log, Current Run, and History.
- Include the same audit snapshot for WhatIf attempts in History without changing action eligibility, limits, or pending actions.

### 3.1.20 - 2026.09.25

- Reorganize the cloud device report: Overview shows inventory, cleanup scope, and enabled rules; Current Run shows this run's selections and attempts; History retains completed, failed, and WhatIf attempts; Pending Actions contains completed actions only.
- Replace duplicate large report tables with a compact cloud overview and one expandable action table in the AD Current Run report, alongside outcome cards and a selected-action chart.
- Classify already-satisfied AD steps, metadata update failures, and composite WhatIf errors consistently in the report and per-computer action log.

### 3.1.19 - 2026.09.24

- Group Entra IPhone and IPad operating-system labels under iOS and iPadOS in cloud inventory logs and report statistics.
- Clarify that cloud cleanup prepares an optional email body for callers but does not send mail.

### 3.1.18 - 2026.09.24

- Calculate cloud-device registration and Autopilot contact ages from Microsoft Graph date values without repeated conversion errors.
- Present cloud inventory statistics in shorter log sections for enabled state and activity age, with a breakdown of the most common operating-system labels grouped as Other.

### 3.1.17 - 2026.09.24

- Summarize every operating system seen in cloud inventory and show which devices entered cleanup scope and matched disable or delete rules, in logs and the HTML report.
- Log Entra, Intune, and Windows Autopilot inventory page progress and retries; stop cloud cleanup before actions if a required page remains incomplete.
- Require GraphEssentials 0.0.65 for cloud cleanup so incomplete inventory cannot proceed through an older paging implementation.

### 3.1.16 - 2026.09.23

- Log each attempted cloud-device cleanup action, including WhatIf previews, with the device ID, outcome, and the activity age or state that matched the configured rule.
- Log attempted Active Directory computer actions with selection reasons and the result of each disable or move step. Protected skips and candidates beyond action limits remain out of per-device action logs.

### 3.1.15

- Stop Entra deletion when Intune record removal fails during cloud-device cleanup.
- Apply Autopilot identity deletion only to Windows or unknown-OS records.
- Allow optional Intune recency protection for staged Entra disable and deletion while retaining Entra-only candidates.
- Keep ambiguous Windows Autopilot associations out of final deletion when GraphEssentials reports multiple matches.
- Add a staged Entra and Intune cleanup example for Windows, Android, iOS, iPadOS, and macOS.
- Require GraphEssentials 0.0.63 for cloud cleanup so Autopilot match ambiguity is available.
- Skip destructive cloud actions when multiple Intune records link to one Entra device, and limit standalone Autopilot removal to Windows.

### 3.1.13 - 2026.09.17

- Added guarded MSA and gMSA cleanup with reporting, action limits, selection criteria, and `WhatIf` support.
- Added staged cloud-device cleanup for Entra ID, Intune, and Autopilot records, including pending-state tracking, orphan and broken-link handling, and duplicate-device protection.
- Made multi-domain Active Directory inventory fail closed, bounded stalled domain-controller queries, and reduced memory use for large inventories and reports.
- Hardened disable-and-move processing so follow-up updates use the computer's current distinguished name and failed updates remain visible in action results.
- Updated the release path for PSEventViewer 4.0.0 and ADEssentials 1.0.5, the current signing certificate, deterministic PowerShell 5.1/7 tests, and gated PSGallery/GitHub publishing.

### 3.1.12 - 2026.05.22

- Added opt-in Autopilot identity removal during cloud-device delete cleanup through `-DeleteAutopilotIdentity`.
- Added `-StageDisabledForDelete` so already-disabled stale devices can enter the pending-action queue before deletion.
- Added `-IncludeUnknownActivity` so blank Entra/Intune activity can explicitly match stale activity filters.
- Bumped the required `GraphEssentials` version for cloud-device cleanup to `0.0.58` so Autopilot identity deletion is available.

### 3.1.11 - 2026.05.18

- Added advanced cloud-device cleanup filters for join type, OS version, Autopilot state/group tag, owner presence, management/MDM state, compliance state, enabled state, enrollment type, device registration state, and registration age.
- Bumped the required `GraphEssentials` version for cloud-device cleanup to `0.0.57` so Autopilot-aware filtering can rely on enriched inventory.

### 3.1.4 - 2025.06.25
#### What's new
- Downgrade requirement for PowerJamf

### 3.1.0 - 2025.06.25
#### What's new
- Improve IncludeOU/ExcludeOU allowing wildcards

**Full Changelog**: https://github.com/EvotecIT/CleanupMonster/compare/v3.1.2...v3.1.3

### 3.1.2 - 2025.06.25
#### What's Changed
* Fix missing Today parameter in ConvertTo-PreparedComputer by @PrzemyslawKlys in https://github.com/EvotecIT/CleanupMonster/pull/28
* Fixes lack of IncludeOU/ExcludeOU for `Invoke-ADSIDHistoryCleanup`

**Full Changelog**: https://github.com/EvotecIT/CleanupMonster/compare/v3.1.1...v3.1.2

### 3.1.1 - 2025.04.01
#### What's Changed
* Improve SIDHistory Cleanup by removing not working code by @PrzemyslawKlys in https://github.com/EvotecIT/CleanupMonster/pull/27

**Full Changelog**: https://github.com/EvotecIT/CleanupMonster/compare/v3.1.0...v3.1.1

### 3.1.0 - 2025.04.01

#### What's Changed
* Add protected from accidental deletion removal by @PrzemyslawKlys in https://github.com/EvotecIT/CleanupMonster/pull/25
* feat(Build): ✨ update `ModuleVersion` to `3.1.0` by @PrzemyslawKlys in https://github.com/EvotecIT/CleanupMonster/pull/26

**Full Changelog**: https://github.com/EvotecIT/CleanupMonster/compare/v3.0.5...v3.1.0

### 3.0.5 - 2025.03.28
- Remove `ADEssentials` dependency (in PSGallery only, development still requires it), as it was included by mistake

### 3.0.4 - 2025.03.25
- Bump dependencies to `GraphEssentials`

### 3.0.3 - 2025.03.24
- Bump dependencies to `GraphEssentials`

### 3.0.2 - 2025.03.16
- Improvement to `Invoke-ADSIDHistoryCleanup`

### 3.0.1 - 2025.03.16
- Improvement to `Invoke-ADSIDHistoryCleanup`

### 3.0.0 - 2025.03.16
- Added `Invoke-ADSIDHistoryCleanup` to cleanup SIDHistory. Please [read blog post about it](https://evotec.xyz/mastering-active-directory-hygiene-automating-sidhistory-cleanup-with-cleanupmonster/) before trying to use it.

THIS IS DANGEROUS COMMAND. USE WITH CAUTION. IT WILL REMOVE SIDHISTORY FROM ALL USERS IN THE DOMAIN IF CONFIGURED TO DO SO.

### 2.8.8 - 2025.03.09
- Fix deletion of log files/reports to specific extensions only [#24](https://github.com/EvotecIT/PasswordSolution/issues/24)
- Added `TimeOnPendingList` to HTML report and passthru object
- Added `TimeToLeavePendingList` to HTML report and passthru object
- Improve detection of 'PowerJamf' and 'GraphEssentials' requiring minimum specific versions
- Bump versions of other modules that are integral part of this module

### 2.8.7 - 2024.10.21
- Do verification for missing modules PowerJamf, GraphEssentials when using AzureAD, Intune, Jamf Pro
- Add TargetServers to be able to manually choose servers to target

### 2.8.6 - 2024.09.02
- Filter now takes string or hashtable so it can be configured per domain
- SearchBase was added. It can take string or hashtable so it can be configured per domain. If you use a string remember that it will only target a single domain and rest of the domains have to be excluded - closes [#13](https://github.com/EvotecIT/CleanupMonster/issues/13)

```powershell
SearchBase                          = @{
    'ad.evotec.xyz' = 'DC=ad,DC=evotec,DC=xyz'
    'ad.evotec.pl'  = 'DC=ad,DC=evotec,DC=pl'
}
```

### 2.8.5 - 2024.09.02
-Fixes for error in logging when using module interactively in console instead as a script

### 2.8.4 - 2024.08.30
- Update HTML report with additional colors

### 2.8.3 - 2024.08.30
- Fix wrong usage of string in `DisableMoveTargetOrganizationalUnit`

### 2.8.2 - 2024.08.21
- Added to display `ExcludedByFilter`, `ExcludedBySetting` to HTML report. Keep in mind that standard filtering such as LastPassword/LastLogon/WhenCreated are ignored and are treated as "Not required".

### 2.8.1 - 2024.08.20
- Add `ProtectedFromAccidentalDeletion` to the report

### 2.8.0 - 2024.08.19
Added 3 new parameters:
- `DisableRequireWhenCreatedMoreThan` - disable computers only if they were created more than X days ago
- `MoveRequireWhenCreatedMoreThan` - move computers only if they were created more than X days ago
- `DeleteRequireWhenCreatedMoreThan` - delete computers only if they were created more than X days ago
This is to prevent completly new computers being disabled, moved or deleted. By default Disable/Delete are set to old than 90 days old, and Move is not set at all.

### 2.7.2 - 2024.08.12
- Fixes for processing computer over and over again when moving computers

### 2.7.1 - 2024.08.07
- Fixes bad export of aliases in module

### 2.7.0 - 2024.07.31
- Added `DisableAndMoveOrder` to allow for moving computers before disabling them when DisableAndMove is enabled. Options are: `DisableAndMove`, `MoveAndDisable`. Default is `DisableAndMove` (current setting)
- Improve handling of processed list when moving computers
- Improve output in HTML report

### 2.6.2
- Fix typo in HTML report

### 2.6.1
- Improve Logging Capabilities to not delete log if it's the same folder
- Add additional loggin options

### 2.6.0
- Fix display issue with HTML report

### 2.5.0
- Fix for Jamf Pro where it would only process 100 computers
- Fix for processed list during deletion would use DN instead of FullName as expected, preventing deletion

### 2.4.1 - 2023.06.06
- Fixes typo in a report

### 2.4.0 - 2023.05.30
- Fixes removing computers from processed list after list conversion

### 2.2.0 - 2023.05.30
- Fixes conversion logic

### 2.1.0 - 2023.05.30
- Fixes bug around AzureAD, Intune, Jamf processing wrong computers
- Fixed wrong function placement on import
- Small improvements

### 2.0.0
Issues resolved:
- Implement move and move on disable [#2](https://github.com/EvotecIT/CleanupMonster/issues/2)
- Allow exclude or include for Disable/Delete or Move and Service Principal Name [#7](https://github.com/EvotecIT/CleanupMonster/issues/7)

Improvements:
- Add ability to move objects (disable, move or/and delete) as separate action
  - disable, move and delete all have their separate rules to act upon
- Add ability to move objects as part of the disable process (disable and move right after) - `DisableAndMove` switch
- Fix handling processing list (using custom search rather then DN which would not work if object was moved)
- Add `DontWriteToEventLog` switch to disable writing to event log
- Processed lists now only remove items if delete or move is successful
- Computers is removed from processed list if it's moved, and there's no delete action, otherwise it's removed only on delete. Make sure to not use `Delete` switch if you don't plan to delete objects
- Add ability to exclude or include computers based on specific SPN (Service Principal Name) - `DisableExcludeServicePrincipalName` and `DisableIncludeServicePrincipalName`
- Add ability to exclude or include computers based on specific SPN (Service Principal Name) - `MoveExcludeServicePrincipalName` and `MoveIncludeServicePrincipalName`
- Add ability to exclude or include computers based on specific SPN (Service Principal Name) - `DeleteExcludeServicePrincipalName` and `DeleteIncludeServicePrincipalName`
- Added `DoNotAddToPendingList` switch to disable adding computers to pending list when disabling or moving, and when deletion is enabled

### 1.6.0 - 2023.05.12
Issues resolved:
- Fixes [#4](https://github.com/EvotecIT/CleanupMonster/issues/4)

Following features are added:
- Add support for Forest
- Add support for IncludeDomains
- Add support for ExcludeDomain

### 1.5.0 - 2023.05.12
- Fixes an error when using processed list when deleting computers
- Fixes an +1 in the count of objects displayed in HTML

### 1.4.0 - 2023.05.08
- Add an alias to Invoke-ADComputersCleanup
- Show AllProperties for History & Pending values in HTML report
- Fix small issues with HTML
- Fixes critical logic flaw for AzureAD, Intune, Jamf

### 1.3.0 - 2023.05.08
- Remove verbose from Jamf queries

### 1.2.0
- Renamed PowerShell module to CleanupMonster
- Invoke-ADComputersCleanup
  - Support for more AD controlled parameters
    - Added `DisablePasswordLastSetOlderThan`
    - Added `DisableLastLogonDateOlderThan`
    - Added `DeletePasswordLastSetOlderThan`
    - Added `DeleteLastLogonDateOlderThan`
  - Support for Azure AD and Intune (via Graph API, requires GraphEssentials module, not installed by default)
    - Added `DisableLastSeenAzureMoreThan`
    - Added `DisableLastSyncAzureMoreThan`
    - Added `DisableLastSeenIntuneMoreThan`
    - Added `DeleteLastSeenAzureMoreThan`
    - Added `DeleteLastSyncAzureMoreThan`
    - Added `DeleteLastSeenIntuneMoreThan`
  - Support for Jamf Pro (via Jamf Pro API, requires PowerJamf module, not installed by default)
    - Added `DisableLastContactJamfMoreThan`
    - Added `DeleteLastContactJamfMoreThan`
  - Support for Safety Limits (cleanup will cancel if conditions are not matched, by default disabled)
    - Added `SafetyADLimit` - minimum X number of computers to be returned from the AD
    - Added `SafetyAzureADLimit` - minimum X number of computers to be returned from the Azure AD
    - Added `SafetyIntuneLimit` - minimum X number of computers to be returned from the Intune
    - Added `SafetyJamfLimit` - minimum X number of computers to be returned from the Jamf Pro
  - Reworked HTML reports to be more readable and some logic changes

Showing new options

```powershell
$DateTime = Get-Date -Year 2021 -Month 8 -Day 19 -Hour 0 -Minute 0 -Second 0
$Output = Invoke-ADComputersCleanup -WhatIf -ReportOnly -Disable -ShowHTML -DisablePasswordLastSetOlderThan $DateTime -DisableLastLogonDateOlderThan $DateTime -DeletePasswordLastSetOlderThan $DateTime -DeleteLastLogonDateOlderThan $DateTime
$Output
```

With support for Jamf and Azure AD

```powershell
Connect-MgGraph -Scopes Device.Read.All, DeviceManagementManagedDevices.Read.All, Directory.ReadWrite.All, DeviceManagementConfiguration.Read.All
Connect-Jamf -Organization 'aaa' -UserName 'aaaa' -Suppress -Force -Password '01000000d08c9ddf0115d1118c7a0'

# this is a fresh run and it will provide report only according to it's defaults
$Output = Invoke-ADComputersCleanup -ReportOnly -SafetyJamfLimit 99 -WhatIf -Disable -ShowHTML -DisableLastSeenAzureMoreThan 80 -DisableLastSyncAzureMoreThan 80 -DisableLastSeenIntuneMoreThan 80 -DisableLastContactJamfMoreThan 80 #-Delete -DeleteListProcessedMoreThan 80
$Output
```

### 1.1.4 - 2023.04.03
- Clarify HTML information when it comes to PasswordLastSet and LastLogonDays

### 1.1.3 - 2023.04.01
- Improved reporting when using `ReportOnly` switch
- Improved logging and error handling
- Added some statistics to the report
- Added ability to delete older reports

### 1.1.2 - 2023.03.31
- Improved reporting when using `ReportOnly` switch
- Added some more logging and error handling

### 1.1.1 - 2023.03.21
- Improved reporting
- Fixes [#1](https://github.com/EvotecIT/CleanupMonster/issues/1) where it would not add computers to IsProcessedList

### 1.0.0
- Initial release
