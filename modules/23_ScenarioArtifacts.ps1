#Requires -Version 5.1
# Bounded evidence copying only. Collected files, mail preferences and attachments are never executed.
Set-StrictMode -Version 2.0

# Reject reparse points in any component, volume roots and overlap with collector/output.
function Test-SCSourceRoot {
    param([string]$Path,[pscustomobject]$Context)
    if (-not [IO.Path]::IsPathRooted($Path) -or $Path -notmatch '^[A-Za-z]:\\.+' -or $Path.TrimEnd('\') -eq [IO.Path]::GetPathRoot($Path).TrimEnd('\')) { throw 'Scenario root must be a bounded local absolute folder, not a volume root or remote share.' }
    $full=[IO.Path]::GetFullPath($Path).TrimEnd('\')
    foreach ($excluded in @($Context.OutputRoot,$Context.RepoRoot)) {
        $excluded=[IO.Path]::GetFullPath($excluded).TrimEnd('\')
        if ($full -ieq $excluded -or $full.StartsWith($excluded+'\',[StringComparison]::OrdinalIgnoreCase) -or $excluded.StartsWith($full+'\',[StringComparison]::OrdinalIgnoreCase)) {throw 'Scenario source overlaps collector or output.'}
    }
    $probe=$full
    while ($probe) {
        $attributes=[IO.File]::GetAttributes((ConvertTo-IRLongPath -Path $probe))
        if (($attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {throw ('Reparse point source excluded: '+$probe)}
        $parent=[IO.Directory]::GetParent($probe)
        if (-not $parent) {break};$probe=$parent.FullName
    }
    return $full
}

# Limits bound traversal as well as matching files. No junctions/symlinks are followed.
function Get-SCFileSet {
    param([string]$Root,$Target,$Limits)
    $files=New-Object System.Collections.Generic.List[object];$problems=New-Object System.Collections.Generic.List[string]
    $stack=New-Object System.Collections.Generic.Stack[object];$stack.Push(@{Path=$Root;Depth=0})
    $scanned=0;$truncated=$false
    while ($stack.Count -and -not $truncated) {
        $next=$stack.Pop()
        try {
            $directory=New-Object IO.DirectoryInfo ((ConvertTo-IRLongPath -Path $next.Path))
            foreach ($entry in $directory.EnumerateFileSystemInfos()) {
                $scanned++
                if ($scanned -gt [int]$Limits.MaxScannedEntries) {$truncated=$true;break}
                if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {$problems.Add('NotSupported: reparse point skipped: '+$entry.FullName);continue}
                if ($entry -is [IO.DirectoryInfo]) {
                    if ($Target.Recurse) {
                        if ($next.Depth -ge [int]$Limits.MaxDepth) {$problems.Add('NotSupported: depth limit: '+$entry.FullName)}
                        else {$stack.Push(@{Path=$entry.FullName;Depth=($next.Depth+1)})}
                    }
                    continue
                }
                $matched=$false
                foreach ($pattern in @($Target.Patterns)) {if ($entry.Name -like $pattern) {$matched=$true;break}}
                if (-not $matched) {continue}
                $relative=(ConvertFrom-IRLongPath $entry.FullName).Substring($Root.Length+1)
                if ($Target.PSObject.Properties['RelativePathPatterns']) {
                    $relativeMatched=$false
                    foreach ($pattern in @($Target.RelativePathPatterns)) {if ($relative -like $pattern) {$relativeMatched=$true;break}}
                    if (-not $relativeMatched) {continue}
                }
                if ($files.Count -ge [int]$Limits.MaxFiles) {$truncated=$true;break}
                $files.Add($entry)
            }
        } catch {$problems.Add(('{0}: {1}: {2}' -f (Get-IRErrorCode $_),$next.Path,$_.Exception.Message))}
    }
    if ($truncated) {$problems.Add('NotSupported: configured file/traversal limit reached; collection is incomplete.')}
    @{Files=$files.ToArray();Problems=$problems.ToArray()}
}

# Copy Zone.Identifier as independent bytes, so HGFS ADS support is not required.
function Copy-SCZoneIdentifier {
    param([string]$Source,[string]$RelativeDestination)
    $copy=Copy-IRFile -SourcePath ($Source+':Zone.Identifier') -RelativeDestination $RelativeDestination -ItemId FR-07 -OriginalName 'Zone.Identifier' -MaxBytes 1MB
    if ($copy.Success) { return @{Status='SUCCESS';OutputFile=$RelativeDestination;Reason='';ErrorCode=''} }
    if ($copy.ErrorCode -eq 'NotFound') { return @{Status='ABSENT';OutputFile='';Reason='TargetAbsent: no Zone.Identifier stream';ErrorCode='TargetAbsent'} }
    return @{Status='FAILED';OutputFile='';Reason=($copy.ErrorCode+': '+$copy.Message);ErrorCode=$copy.ErrorCode}
}

# profiles.ini is preserved as evidence; do not silently claim external Thunderbird stores were copied.
function Get-SCThunderbirdWarning {
    param([string]$Root)
    $ini=Join-Path $Root 'profiles.ini'
    if (-not [IO.File]::Exists($ini)) {return 'Thunderbird profiles.ini absent; confirm actual profile and offline mail synchronization.'}
    $text=[IO.File]::ReadAllText($ini)
    $warnings=New-Object System.Collections.Generic.List[string]
    foreach ($section in [regex]::Split($text,'(?m)^\[')) {
        if ($section -notmatch '^Profile[^\]]*\]') {continue}
        $pathMatch=[regex]::Match($section,'(?m)^Path=(.+)\r?$')
        if (-not $pathMatch.Success) {continue}
        $profilePath=$pathMatch.Groups[1].Value.Trim()
        $isRelative=$section -match '(?m)^IsRelative=1\s*$'
        $resolved=if ($isRelative) {[IO.Path]::GetFullPath((Join-Path $Root $profilePath))} else {$profilePath}
        if (-not $resolved.StartsWith($Root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {$warnings.Add('External Thunderbird profile requires explicit additional target: '+$resolved)}
    }
    # prefs.js may redirect Mail/ImapMail outside the profile. Preserve it without evaluating JavaScript.
    $warnings.Add('Confirm prefs.js mail-store redirection and IMAP offline body completeness during analysis; copied profile does not certify all remote mail.')
    return ($warnings.ToArray() -join ' / ')
}

# One target/user unit, reusing shared copy/log/CSV functions.
function Invoke-SCTarget {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter','Limits',Justification='Consumed by synchronous collection closure.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter','Manifest',Justification='Consumed by synchronous collection closure.')]
    [CmdletBinding()]
    param($Target,$User,$Context,$Limits,[Collections.Generic.List[object]]$Manifest)
    $targetName=[string]$Target.Name
    $source='';$label='machine'
    if ($User) {$label=$User.FolderName}
    $unit=[pscustomobject]@{Target=$targetName;Subject=$label;SourcePath=''}
    $Context.ScenarioSources.Add($unit)
    Invoke-IRCollectionItem -ItemId 'FR-07' -ItemName ('scenario:'+$targetName) -Source ($targetName+':'+$label) -ScriptBlock {
        if ($targetName -notmatch '^[A-Za-z0-9_-]+$') {throw 'Scenario target Name must contain only letters, numbers, underscore or hyphen.'}
        switch ([string]$Target.Scope) {
            'User' {
                if ([IO.Path]::IsPathRooted([string]$Target.Path) -or @([string]$Target.Path -split '[\\/]') -contains '..') {throw 'User target Path must be relative to the actual profile.'}
                $source=Join-Path $User.ProfilePath ([string]$Target.Path)
            }
            'Share' {
                $shares=@(Get-SmbShare -Name ([string]$Target.ShareName) -ErrorAction Stop)
                if ($shares.Count -ne 1) {throw 'Expected exactly one local share.'};$source=[string]$shares[0].Path
            }
            'Machine' {$source=[Environment]::ExpandEnvironmentVariables([string]$Target.Path)}
            default {throw 'Scenario Scope must be User, Machine or Share.'}
        }
        $unit.SourcePath=$source
        if ([string]::IsNullOrWhiteSpace($source)) {return @{Status='UNSUPPORTED';RecordCount=0;Reason=('NotSupported: configure verified path. '+[string]$Target.PathBasis)}}
        try {$source=Test-SCSourceRoot -Path $source -Context $Context}
        catch {
            $code=Get-IRErrorCode $_
            if ($code -eq 'NotFound') {return @{Status='ABSENT';RecordCount=0;Reason=('TargetAbsent: '+$source)}}
            throw
        }
        $unit.SourcePath=$source
        $set=Get-SCFileSet -Root $source -Target $Target -Limits $Limits
        $issues=New-Object System.Collections.Generic.List[string]
        foreach ($problem in $set.Problems) {$issues.Add($problem)}
        $copied=0;[long]$bytes=0
        foreach ($file in $set.Files) {
            $sourceFile=ConvertFrom-IRLongPath $file.FullName
            $relative=$sourceFile.Substring($source.Length+1)
            $destination=Join-Path ('23_scenario_artifacts\{0}\{1}' -f $targetName,$label) $relative
            $row=[ordered]@{Target=$targetName;UserName=$(if ($User) {$User.UserName} else {''});SourcePath=$sourceFile;OutputFile=$destination
                FileName=$file.Name;SizeBytes=$file.Length;CreationTime_UTC=(ConvertTo-IRUtcString $file.CreationTimeUtc);LastWriteTime_UTC=(ConvertTo-IRUtcString $file.LastWriteTimeUtc)
                AcquiredTime_UTC='';SHA256='';Status='FAILED';ZoneIdentifierFile='';ZoneIdentifierStatus='';ObservedTime_UTC=(Get-IRUtcNow);ErrorReason=''}
            if ($file.Length -gt [long]$Limits.MaxFileBytes -or $bytes+$file.Length -gt [long]$Limits.MaxTotalBytes) {
                $row.ErrorReason='NotSupported';$issues.Add('Size bound excluded: '+$file.FullName);$Manifest.Add([pscustomobject]$row);continue
            }
            # Count attempted bytes as well: repeated failed copies cannot bypass the bound.
            $bytes+=$file.Length
            $maxCopy=[Math]::Min([long]$Limits.MaxFileBytes,[long]$Limits.MaxTotalBytes-($bytes-$file.Length))
            $result=Copy-IRFile -SourcePath $sourceFile -RelativeDestination $destination -ItemId 'FR-07' -MaxBytes $maxCopy
            $row.AcquiredTime_UTC=Get-IRUtcNow
            if ($result.Success) {
                $actualSize=(New-Object IO.FileInfo (ConvertTo-IRLongPath (Resolve-IROutputPath $destination))).Length
                $bytes+=[Math]::Max([long]0,([long]$actualSize-[long]$file.Length))
                $copied++;$row.Status='SUCCESS'
                try {$row.SHA256=(Get-IRFileDigest -Path (Resolve-IROutputPath $destination)).SHA256}
                catch {$row.Status='PARTIAL';$row.ErrorReason='QueryFailed: SHA256';$issues.Add('Copy hash failed: '+$file.FullName)}
            } else {$row.ErrorReason=$result.ErrorCode;$issues.Add($file.FullName+': '+$result.Message)}
            # Separate namespace prevents sidecar collisions with an acquired .Zone.Identifier filename.
            $zoneRelative=Join-Path ('23_scenario_artifacts\_motw\{0}\{1}' -f $targetName,$label) ($relative+'.Zone.Identifier')
            $zoneParent=Split-Path -Path $zoneRelative -Parent
            if (-not (New-IROutputDirectory -RelativePath $zoneParent)) {throw 'Cannot create MOTW output directory.'}
            $zone=Copy-SCZoneIdentifier -Source $sourceFile -RelativeDestination $zoneRelative
            $row.ZoneIdentifierFile=$zone.OutputFile;$row.ZoneIdentifierStatus=$zone.Status
            if ($zone.Status -eq 'FAILED') {$issues.Add($file.FullName+': MOTW '+$zone.Reason);$row.ErrorReason=(@($row.ErrorReason,$zone.ErrorCode) | Where-Object {$_}) -join '; ';if ($row.Status -eq 'SUCCESS') {$row.Status='PARTIAL'}}
            $Manifest.Add([pscustomobject]$row)
        }
        $note='Source='+$source+'; '+[string]$Target.PathBasis
        if ($targetName -eq 'thunderbird') {
            $mailWarning=Get-SCThunderbirdWarning -Root $source
            $note+='; '+$mailWarning
            if ($mailWarning -match 'External Thunderbird|profiles.ini absent') {$issues.Add($mailWarning)}
        }
        $status=if ($issues.Count -and $copied) {'PARTIAL'} elseif ($issues.Count) {'FAILED'} elseif ($copied) {'SUCCESS'} else {'EMPTY'}
        @{Status=$status;RecordCount=$copied;Reason=($note+' / '+(($issues | Select-Object -First 10) -join ' / '));OutputFile=$(if ($copied) {'23_scenario_artifacts\'+$targetName+'\'+$label} else {''})}
    }
}
function Invoke-IRModule {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][pscustomobject]$Context)
    $settings=$Context.Config.ScenarioArtifacts
    foreach ($key in 'MaxFiles','MaxScannedEntries','MaxDepth','MaxFileBytes','MaxTotalBytes') {if ([long]$settings.$key -le 0) {throw ('Scenario bound must be positive: '+$key)}}
    $manifest=New-Object System.Collections.Generic.List[object]
    $users=@()
    if (@($settings.Targets | Where-Object {$_.Scope -eq 'User'}).Count) {$users=@(Get-IRTargetUser -ErrorAction Stop)}
    foreach ($target in @($settings.Targets)) {
        if ($target.Scope -eq 'User') {
            if (-not $users.Count) {
                $now=Get-IRUtcNow
                Write-IRCollectionLog -ItemId 'FR-07' -ItemName ('scenario:'+$target.Name) -Source ProfileList -StartTime_UTC $now -EndTime_UTC $now -Status ABSENT -RecordCount 0 -Reason 'TargetAbsent: no eligible user profiles.'
            }
            foreach ($user in $users) {Invoke-SCTarget -Target $target -User $user -Context $Context -Limits $settings -Manifest $manifest}
        } else {Invoke-SCTarget -Target $target -User $null -Context $Context -Limits $settings -Manifest $manifest}
    }
    Invoke-IRCollectionItem -ItemId 'FR-07' -ItemName 'scenario_manifest' -Source 'Configured scenario files' -ScriptBlock {
        $status=if ($manifest.Count) {'SUCCESS'} else {'EMPTY'}
        $csv=Export-IRCsv -RelativePath '23_scenario_artifacts\scenario_files.csv' -Columns @('Target','UserName','SourcePath','OutputFile','FileName','SizeBytes','CreationTime_UTC','LastWriteTime_UTC','AcquiredTime_UTC','SHA256','Status','ZoneIdentifierFile','ZoneIdentifierStatus') -Rows $manifest.ToArray() -Status $status
        @{Status=$status;RecordCount=$csv.RecordCount;OutputFile='23_scenario_artifacts\scenario_files.csv'}
    }
}
