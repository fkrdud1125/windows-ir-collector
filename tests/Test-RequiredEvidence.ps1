#Requires -Version 5.1
# Harmless acquired-file fixtures only; no Windows collection, malware or external tools.
[CmdletBinding()]
param()
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$work=Join-Path $PSScriptRoot ('.work\'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$script:assertions=0
function Assert-True {param([bool]$Condition,[string]$Message) if (-not $Condition) {throw $Message};$script:assertions++}
function Assert-Throws {param([scriptblock]$Action,[string]$Message) $threw=$false;try {& $Action | Out-Null} catch {$threw=$true};Assert-True $threw $Message}
function New-TestFile {param([string]$Path,[string]$Text='fixture') $full=Join-Path $work $Path;[void][IO.Directory]::CreateDirectory((Split-Path $full -Parent));[IO.File]::WriteAllText($full,$Text)}
function New-TestLog {param($ItemId,$Name,$Source,$Output,$Status='SUCCESS') [pscustomobject]@{ItemId=$ItemId;ItemName=$Name;Source=$Source;OutputFile=$Output;Status=$Status;RecordCount=1}}
function New-TestAcquisition {param($Source,$Output,$ItemId='FR-07',$Status='SUCCESS') [pscustomobject]@{ItemId=$ItemId;SourcePath=$Source;OutputFile=$Output;Status=$Status}}
function New-TestScenario {param($Name,$Source,$Output,$Target='downloads') [pscustomobject]@{Target=$Target;FileName=$Name;SourcePath=$Source;OutputFile=$Output;Status='SUCCESS';ZoneIdentifierFile='';ZoneIdentifierStatus='ABSENT'}}
try {
    foreach ($m in 'Log','Tools','Common') {Import-Module (Join-Path $repo "lib\$m.psm1") -Force -DisableNameChecking}
    . (Join-Path $repo 'modules\80_Report.ps1')
    $pc=Get-IRConfig -Name Collect -RepoRoot $repo -Profile PC
    $dc=Get-IRConfig -Name Collect -RepoRoot $repo -Profile DC
    Assert-True ($pc.EvidenceConditions.Count -eq 12 -and $dc.EvidenceConditions.Count -eq 9) 'Additive evidence conditions lost profile/base settings.'
    Assert-True ($dc.RequiredEvidence -contains 'netstat_txt' -and $dc.RequiredEvidence -contains 'get_process_txt' -and $pc.RequiredEvidence -contains 'tasklist_txt') 'Mandatory volatile text outputs lost.'
    Assert-True (-not ($dc.EvidenceConditions | Where-Object Name -eq prefetch_optional).Required -and ($pc.EvidenceConditions | Where-Object Name -eq prefetch_winrar).Required) 'PC/DC Prefetch policy not distinguished.'
    $ctx=[pscustomobject]@{OutputRoot=$work;Config=[pscustomobject]@{RequiredEvidence=@();EventChannels=@();EvidenceConditions=@()};ScenarioSources=@(
        [pscustomobject]@{Target='downloads';Subject='alice';SourcePath='C:\Users\alice\Downloads'},
        [pscustomobject]@{Target='downloads';Subject='bob';SourcePath='D:\Profiles\bob\Downloads'}
    );RequiredEvidence=@();DisabledModules=@()}
    $condition=[pscustomobject]@{Name='exact_zip';Kind='Scenario';Required=$true;Target='downloads';FileNames=@('phishing.zip')}
    $out='23_scenario_artifacts\downloads\alice\phishing.zip';$source='C:\Users\alice\Downloads\phishing.zip'
    $other='23_scenario_artifacts\downloads\alice\unrelated.zip'
    New-TestFile $other
    $rows=@(New-TestScenario 'unrelated.zip' 'C:\Users\alice\Downloads\unrelated.zip' $other)
    $acq=@(New-TestAcquisition $rows[0].SourcePath $other)
    $log=@(New-TestLog FR-07 scenario:downloads downloads:alice '23_scenario_artifacts\downloads\alice';New-TestLog FR-07 scenario:downloads downloads:bob '23_scenario_artifacts\downloads\bob')
    $result=@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log)
    Assert-True ($result.Count -eq 2 -and @($result | Where-Object Status -eq MISSING).Count -eq 2) 'Unrelated ZIP satisfied exact attachment or another user.'
    New-TestFile $out
    $row=New-TestScenario phishing.zip $source $out
    $rows=@($row);$acq=@(New-TestAcquisition $source $out)
    $result=@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log)
    Assert-True ($result[0].Status -eq 'COLLECTED' -and $result[1].Status -eq 'MISSING' -and $result[0].SourcePath -eq 'C:\Users\alice\Downloads') 'Source/user binding failed.'
    $row.SourcePath='D:\Profiles\bob\Downloads\phishing.zip';$acq=@(New-TestAcquisition $row.SourcePath $out)
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Another source with alice output prefix satisfied alice.'
    $row.SourcePath=$source;$acq=@()
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Manifest without acquisition binding satisfied condition.'
    $acq=@(New-TestAcquisition $source $out)
    Remove-Item -LiteralPath (Join-Path $work $out)
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Success row without actual copy satisfied condition.'
    New-TestFile $out ''
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Zero-byte attachment satisfied default minimum.'
    New-TestFile $out
    $condition | Add-Member RequireMOTW $true
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Attachment without MOTW satisfied MOTW condition.'
    $row.ZoneIdentifierFile='23_scenario_artifacts\downloads\alice\_motw\phishing.zip.Zone.Identifier.txt';$row.ZoneIdentifierStatus='SUCCESS'
    New-TestFile $row.ZoneIdentifierFile '[ZoneTransfer]'
    $acq+=@(New-TestAcquisition ($source+':Zone.Identifier') $row.ZoneIdentifierFile)
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'COLLECTED') 'Bound nonempty MOTW sidecar not recognized.'
    $acq[1].SourcePath='D:\wrong:Zone.Identifier'
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'Unrelated MOTW stream satisfied condition.'
    $acq[1].SourcePath=$source+':Zone.Identifier';$row.Status='PARTIAL'
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'REVIEW') 'Partial copy was reported fully collected.'
    $row.Status='SUCCESS';$condition | Add-Member MinimumCount 2
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log))[0].Status -eq 'MISSING') 'MinimumCount ignored.'
    $condition.MinimumCount=1;$condition | Add-Member Subjects @('alice','missing-user')
    $result=@(Get-IRScenarioConditionResult $ctx $condition $rows $acq $log)
    Assert-True ($result.Count -eq 2 -and $result[1].Target -eq 'downloads:missing-user' -and $result[1].Status -eq 'MISSING') 'Configured absent subject silently omitted.'
    # Mail configuration/index alone must not satisfy an acquired mail-content container condition.
    $mailCondition=$pc.EvidenceConditions | Where-Object Name -eq received_mail_store
    $ctx.ScenarioSources=@([pscustomobject]@{Target='thunderbird';Subject='alice';SourcePath='C:\Users\alice\AppData\Roaming\Thunderbird'})
    $mailRoot=$ctx.ScenarioSources[0].SourcePath
    $mailOut='23_scenario_artifacts\thunderbird\alice\profiles.ini';New-TestFile $mailOut
    $mailRow=New-TestScenario profiles.ini ($mailRoot+'\profiles.ini') $mailOut thunderbird
    $mailLog=@(New-TestLog FR-07 scenario:thunderbird thunderbird:alice '23_scenario_artifacts\thunderbird\alice')
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $mailCondition @($mailRow) @(New-TestAcquisition $mailRow.SourcePath $mailOut) $mailLog))[0].Status -eq 'MISSING') 'profiles.ini was treated as acquired email.'
    $mailOut='23_scenario_artifacts\thunderbird\alice\Profiles\profile\Mail\server\Inbox';New-TestFile $mailOut
    $mailRow=New-TestScenario Inbox ($mailRoot+'\Profiles\profile\Mail\server\Inbox') $mailOut thunderbird
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $mailCondition @($mailRow) @(New-TestAcquisition $mailRow.SourcePath $mailOut) $mailLog))[0].Status -eq 'COLLECTED') 'Mail container condition not satisfied by actual nonempty Inbox.'
    $mailRow.FileName='Inbox.msf';$mailRow.SourcePath+='.msf';$mailRow.OutputFile+='.msf';New-TestFile $mailRow.OutputFile
    Assert-True ((@(Get-IRScenarioConditionResult $ctx $mailCondition @($mailRow) @(New-TestAcquisition $mailRow.SourcePath $mailRow.OutputFile) $mailLog))[0].Status -eq 'MISSING') 'Mail index was treated as message content.'
    # Raw NTFS legacy requirement must show failed D: alongside successful C:.
    $ctx.Config.RequiredEvidence=@('MFT.bin')
    New-TestFile '21_ntfs_registry\C\MFT.bin'
    $raw=@(New-TestLog FR-05 MFT 'C:\$MFT' '21_ntfs_registry\C\MFT.bin';New-TestLog FR-05 MFT 'D:\$MFT' '' FAILED)
    $result=@(Get-IRRequiredEvidenceResult $ctx $raw)
    Assert-True ($result.Count -eq 2 -and $result[0].Status -eq 'COLLECTED' -and $result[1].Status -eq 'MISSING' -and $result[1].SourcePath -eq 'D:\$MFT') 'Successful volume hid missing volume.'
    # Only each user's main hive is acceptable, not its LOG1 sibling or a different user's hive.
    $hive=$pc.EvidenceConditions | Where-Object Name -eq ntuser_main_per_user
    $hiveOut='21_ntfs_registry\users\alice\NTUSER.DAT';$hiveSource='C:\Users\alice\NTUSER.DAT'
    $hiveLog=@(New-TestLog FR-05 'NTUSER.DAT (alice)' $hiveSource '21_ntfs_registry\users\alice';New-TestLog FR-05 'NTUSER.DAT (bob)' 'D:\Profiles\bob\NTUSER.DAT' '21_ntfs_registry\users\bob' ABSENT)
    New-TestFile ($hiveOut+'.LOG1')
    $hiveAcq=@(New-TestAcquisition ($hiveSource+'.LOG1') ($hiveOut+'.LOG1') FR-05)
    Assert-True ((@(Get-IRFileConditionResult $ctx $hive $hiveLog $hiveAcq))[0].Status -eq 'MISSING') 'LOG1 alone satisfied main hive.'
    New-TestFile $hiveOut;$hiveLog[0].OutputFile=$hiveOut;$hiveLog[0].Status='PARTIAL'
    $hiveAcq=@(New-TestAcquisition 'HKEY_USERS\S-1-5-21-test' $hiveOut FR-05 PARTIAL)
    $result=@(Get-IRFileConditionResult $ctx $hive $hiveLog $hiveAcq)
    Assert-True ($result[0].Status -eq 'REVIEW' -and $result[1].Status -eq 'MISSING') 'RegSave/source fallback or per-user distinction failed.'
    $hiveLog[0].Status='SUCCESS';$hiveAcq[0].Status='SUCCESS';$hiveAcq[0].SourcePath=$hiveSource
    Assert-True ((@(Get-IRFileConditionResult $ctx $hive $hiveLog $hiveAcq))[0].Status -eq 'COLLECTED') 'Actual main hive not recognized.'
    $amcache=$pc.EvidenceConditions | Where-Object Name -eq amcache_main
    $amLog=@(New-TestLog FR-06 amcache 'C:\Windows\AppCompat\Programs\Amcache.hve' '22_activity\system\amcache')
    $amOut='22_activity\system\amcache\Amcache.hve.LOG1';New-TestFile $amOut
    Assert-True ((@(Get-IRFileConditionResult $ctx $amcache $amLog @(New-TestAcquisition ($amLog[0].Source+'.LOG1') $amOut FR-06)))[0].Status -eq 'MISSING') 'Amcache LOG1 satisfied main hive.'
    # Overall status excludes planned external memory/optional absence but includes real failure.
    New-TestFile '10_volatile\fixture.csv'
    $clean=@(New-TestLog FR-02 fixture query '10_volatile\fixture.csv')
    $ctx.RequiredEvidence=@([pscustomobject]@{Required=$true;Status='COLLECTED'})
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'COMPLETE') 'Clean run not complete.'
    $optional=@(New-TestLog FR-03 physical_memory external '' UNSUPPORTED;New-TestLog FR-06 prefetch optional '' ABSENT)
    Assert-True ((Get-IRCollectionState $ctx ($clean+$optional)) -eq 'COMPLETE') 'External memory or optional absence counted as failure.'
    $ctx.RequiredEvidence+=@([pscustomobject]@{Required=$false;Status='MISSING'})
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'COMPLETE') 'Optional evidence absence counted as failure.'
    $ctx.RequiredEvidence[0].Status='MISSING'
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'PARTIAL') 'Mandatory missing evidence hidden.'
    $ctx.RequiredEvidence[0].Status='REVIEW'
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'PARTIAL') 'Mandatory review hidden.'
    $ctx.RequiredEvidence=@()
    Assert-True ((Get-IRCollectionState $ctx ($clean+@(New-TestLog TR-03 module_failure mock '' FAILED))) -eq 'PARTIAL') 'Module exception hidden.'
    Assert-True ((Get-IRCollectionState $ctx ($clean+@(New-TestLog FR-06 incomplete mock '' PARTIAL))) -eq 'PARTIAL') 'Partial artifact failure hidden.'
    $ctx.DisabledModules=@('22_Activity')
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'PARTIAL') 'Disabled collection module hidden.'
    $ctx.Config | Add-Member ScenarioArtifacts ([pscustomobject]@{Targets=@()})
    $ctx.DisabledModules=@('23_ScenarioArtifacts')
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'COMPLETE') 'Intentionally empty Default scenario module counted as failure.'
    $ctx.Config.ScenarioArtifacts.Targets=@([pscustomobject]@{Name='configured'})
    Assert-True ((Get-IRCollectionState $ctx $clean) -eq 'PARTIAL') 'Disabled configured scenario module hidden.'
    $ctx.DisabledModules=@()
    Assert-True ((Get-IRCollectionState $ctx $optional) -eq 'FAILED') 'Reports without substantive evidence were complete.'
    Assert-True (-not (Test-IREvidenceFile $ctx '..\escape') -and -not (Test-IREvidenceFile $ctx $work)) 'Output path containment failed.'
    # Configuration errors cannot silently downgrade a mandatory condition to optional.
    $ctx.Config.RequiredEvidence=@()
    [void][IO.Directory]::CreateDirectory((Join-Path $work '80_report'))
    [IO.File]::WriteAllText((Join-Path $work '80_report\acquisition.csv'),'"ItemId","SourcePath","OutputFile","Status"')
    $ctx.Config.EvidenceConditions=@([pscustomobject]@{Name='bad';Kind='Unknown';Required=$true})
    Assert-Throws {Get-IREvidenceConditionResult $ctx @()} 'Unknown condition kind accepted.'
    $ctx.Config.EvidenceConditions=@([pscustomobject]@{Name='bad';Kind='File';Required=$true})
    Assert-Throws {Get-IREvidenceConditionResult $ctx @()} 'Missing condition fields accepted.'
    $ctx.Config.EvidenceConditions=@([pscustomobject]@{Name='bad';Kind='Scenario';Required='false';Target='downloads'})
    Assert-Throws {Get-IREvidenceConditionResult $ctx @()} 'String Required accepted as boolean.'
    $ctx.Config.EvidenceConditions=@($hive,$hive)
    Assert-Throws {Get-IREvidenceConditionResult $ctx @()} 'Duplicate condition name accepted.'
    "PASS: $script:assertions required-evidence/status regression assertions; runtime=$($PSVersionTable.PSVersion). Windows VM validation not performed."
} finally {Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction Stop}
