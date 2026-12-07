#Requires -Version 5.1
# Final report owns the last writes. evidence_hashes.csv is created after every hashed file is frozen.
function Get-IRRequiredEvidenceResult {
    param([pscustomobject]$Context,[object[]]$Log)
    foreach ($name in @($Context.Config.RequiredEvidence)) {
        if ($name -like 'scenario:*') { $found=@($Log | Where-Object {$_.ItemId -eq 'FR-07' -and $_.ItemName -eq $name}) }
        elseif (@($Context.Config.EventChannels) -ccontains $name) { $found=@($Log | Where-Object {$_.ItemId -eq 'FR-04' -and $_.Source -ceq $name}) }
        else { $found=@($Log | Where-Object {$_.ItemName -ceq $name -or ($_.OutputFile -and (Split-Path -Path $_.OutputFile -Leaf) -ceq $name)}) }
        $usable=@($found | Where-Object {($_.Status -in 'SUCCESS','PARTIAL' -and [long]$_.RecordCount -gt 0) -or ($_.Status -eq 'EMPTY' -and $_.OutputFile)})
        $status=if (-not $usable.Count) {'MISSING'} elseif (@($found | Where-Object {$_.Status -notin 'SUCCESS','EMPTY'}).Count) {'REVIEW'} else {'COLLECTED'}
        [pscustomobject]@{Requirement=$name;Status=$status;MatchingItems=$found.Count;AcquiredItems=$usable.Count}
    }
}
# Enumerate only the output tree; unexpected junctions are fatal rather than silently un-hashed.
function Get-IRFinalFile {
    param([string]$Root)
    $stack=New-Object System.Collections.Generic.Stack[string];$stack.Push($Root)
    while ($stack.Count) {
        $directory=New-Object IO.DirectoryInfo ((ConvertTo-IRLongPath -Path $stack.Pop()))
        foreach ($entry in $directory.GetFileSystemInfos()) {
            if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {throw ('Reparse point in evidence output: '+$entry.FullName)}
            if ($entry -is [IO.DirectoryInfo]) {$stack.Push($entry.FullName)} else {$entry}
        }
    }
}
# Hash acquired copies and generated files, never imply source/copy equality for live exports.
function Export-IREvidenceHash {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Context)
    $root=$Context.OutputRoot.TrimEnd('\','/')
    $manifest=Resolve-IROutputPath -RelativePath '80_report\evidence_hashes.csv'
    if ([IO.File]::Exists($manifest)) {throw 'Hash manifest already exists; finalized evidence cannot be overwritten.'}
    $acquisition=@(Import-Csv -LiteralPath (Resolve-IROutputPath '80_report\acquisition.csv'))
    $sources=@{};foreach ($row in $acquisition) {$sources[$row.OutputFile]=[string]$row.SourcePath}
    $rows=New-Object System.Collections.Generic.List[object];$sequence=0;$failed=0
    foreach ($file in @(Get-IRFinalFile -Root $root | Sort-Object FullName)) {
        if ($file.FullName -eq $manifest) {continue}
        $relative=(ConvertFrom-IRLongPath $file.FullName).Substring($root.Length+1).Replace('/','\')
        $source=if ($sources.ContainsKey($relative)) {$sources[$relative]} else {'Generated:'+ $relative}
        $sequence++;$status='SUCCESS';$hash='';$size=0
        try {
            $digest=Get-IRFileDigest -Path $file.FullName
            $size=$digest.SizeBytes;$hash=$digest.SHA256
        } catch {$status='FAILED';$failed++;$size=$file.Length;Write-Warning ('Hash failed: '+$relative+' / '+$_.Exception.Message)}
        $rows.Add([pscustomobject][ordered]@{
            EvidenceId=('EV-{0}-{1}-{2}-{3:D6}' -f $Context.StartTime.ToString('yyyyMMdd'),$Context.HostName,($Context.RunId -split '_')[-1],$sequence)
            CaseId=$Context.CaseId;HostName=$Context.HostName;Operator=$Context.Operator;SourcePath=$source
            OutputFile=$relative;SizeBytes=$size;SHA256=$hash;HashTime_UTC=(Get-IRUtcNow);Status=$status
        })
    }
    [void](Export-IRReportCsv -RelativePath '80_report\evidence_hashes.csv' -Columns @('EvidenceId','CaseId','HostName','Operator','SourcePath','OutputFile','SizeBytes','SHA256','HashTime_UTC','Status') -Rows $rows.ToArray())
    if ($failed) {throw "$failed evidence files could not be hashed. See FAILED rows in evidence_hashes.csv; do not treat the run as integrity-complete."}
}
function Invoke-IRModule {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Context)
    $start=Get-IRUtcNow
    $logPath=Resolve-IROutputPath '80_report\collection_log.csv'
    $log=@(Import-Csv -LiteralPath $logPath)
    $memory=@($log | Where-Object {$_.ItemName -eq 'physical_memory'})
    if (-not $Context.MemoryReason -and $memory.Count) {$Context.MemoryReason=($memory | ForEach-Object {"$($_.Status): $($_.Reason)"}) -join ' / '}
    $Context.RequiredEvidence=@(Get-IRRequiredEvidenceResult -Context $Context -Log $log)
    $Context.EndTime_UTC=Get-IRUtcNow
    & {param($path,$ctx) . $path;Export-IRCaseInfo -Context $ctx} (Join-Path $Context.RepoRoot 'modules\00_Case.ps1') $Context
    Write-IRCollectionLog -ItemId 'TR-03' -ItemName 'report_finalization' -Source '80_Report' -StartTime_UTC $start -EndTime_UTC (Get-IRUtcNow) -Status 'SUCCESS' -RecordCount 1 -Reason 'Report files finalized before hashing; final hash status is in evidence_hashes.csv.' -OutputFile '80_report\summary.txt'
    $log=@(Import-Csv -LiteralPath $logPath)
    $lines=New-Object System.Collections.Generic.List[string]
    $lines.Add(('Case={0}; Run={1}; Host={2}; Role={3}; Profile={4}; Operator={5}; Version={6}' -f $Context.CaseId,$Context.RunId,$Context.HostName,$Context.HostRole,$Context.Profile,$Context.Operator,$Context.ScriptVersion))
    $lines.Add(('Start UTC={0}; End UTC={1}' -f $Context.StartTime_UTC,$Context.EndTime_UTC))
    $lines.Add('Memory: '+$Context.MemoryReason)
    $lines.Add('External VMware memory/disk acquisition is NOT verified by this collector. Preserve VM files separately.')
    if ($Context.DisabledModules.Count) {$lines.Add('Modules disabled by config: '+($Context.DisabledModules -join ', '))}
    foreach ($row in @($log | Where-Object {$_.Reason -match '^(WARNING:|SKIP MEMORY:|STOP:)'})) {$lines.Add($row.ItemName+': '+$row.Reason)}
    foreach ($status in 'SUCCESS','EMPTY','ABSENT','UNSUPPORTED','PARTIAL','FAILED') {$lines.Add(('{0}: {1}' -f $status,@($log | Where-Object {$_.Status -eq $status}).Count))}
    $lines.Add('Required evidence (MISSING/REVIEW requires follow-up; no compromise verdict):')
    foreach ($item in $Context.RequiredEvidence) {$lines.Add(('{0}: {1} ({2} acquired items)' -f $item.Requirement,$item.Status,$item.AcquiredItems))}
    $lines.Add('Non-success collection items:')
    foreach ($row in @($log | Where-Object {$_.Status -in 'FAILED','PARTIAL','ABSENT','UNSUPPORTED'})) {$lines.Add(('{0}: {1}; {2}' -f $row.ItemName,$row.Status,$row.Reason))}
    $lines.Add('Hashes: acquired COPY bytes only; Generated: sources identify query/report files. No source-hash equivalence asserted.')
    $lines.Add('evidence_hashes.csv is written last, excludes itself, and records hash failures. No hashed file is changed afterward.')
    [void](Export-IRText -RelativePath '80_report\summary.txt' -Text (($lines.ToArray() -join "`r`n")+"`r`n"))
    Complete-IRLog
    Export-IREvidenceHash -Context $Context
}
