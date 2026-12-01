#Requires -Version 5.1
<#
    20_EventAutorun.ps1  (FR-04 이벤트 및 자동 실행)
    결과: 20_event_autorun\evtx\, autorun\, users\<사용자명>_<RID>\
    진입 함수: Invoke-IRModule -Context. 내부 함수 접두사: EA.
    lib(Log → Tools → Common → Precheck)는 메인이 불러온 상태를 전제로 한다.
#>

#region evtx

# 목적: wevtutil.exe를 실행하고 종료 코드와 출력(표준 오류 포함)을 돌려준다.
# 입력: 인자 배열. 출력: {ExitCode, Output(문자열)}.
function Invoke-EAWevtutil {
    param([string[]]$ArgumentList)
    $exe = Join-Path $env:SystemRoot 'System32\wevtutil.exe'
    $lines = & $exe @ArgumentList 2>&1 | ForEach-Object { [string]$_ }
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = (@($lines) -join "`n").Trim() }
}

# 목적: wevtutil 종료 코드를 항목 상태와 사유 코드로 바꾼다.
# 입력: 종료 코드. 출력: {Status, Code}.
function ConvertFrom-EAWevtutilExit {
    param([int]$ExitCode)
    switch ($ExitCode) {
        15007 { return [pscustomobject]@{ Status = 'ABSENT'; Code = 'TargetAbsent' } }   # ERROR_EVT_CHANNEL_NOT_FOUND
        5 { return [pscustomobject]@{ Status = 'FAILED'; Code = 'AccessDenied' } }
        default { return [pscustomobject]@{ Status = 'FAILED'; Code = 'QueryFailed' } }
    }
}

# 목적: wevtutil 출력에서 '키: 값' 한 줄을 찾는다(키는 영어로 고정 출력됨).
# 입력: 출력 문자열, 키 이름. 출력: 값 또는 $null.
function Get-EAWevtutilField {
    param([string]$Text, [string]$Key)
    $m = [regex]::Match($Text, ('(?m)^\s*{0}:\s*(.*?)\s*$' -f [regex]::Escape($Key)))
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

<#
.SYNOPSIS
    이벤트 채널 하나를 EVTX로 내보낸다(기간 필터 없이 전체).
.DESCRIPTION
    파일명: wevtutil gl의 logFileName에서 파일 이름 부분(winevt\Logs 원본 파일명).
            읽지 못하면 채널 이름의 '/'를 '%4'로 바꾼 이름.
    RecordCount: 내보내기 직전 wevtutil gli의 numberOfLogRecords.
    상태: 건수 >0 SUCCESS, 0 EMPTY(파일·acquisition 남김), 채널 없음 ABSENT, 권한·오류 FAILED.
          비활성 채널은 Reason에 'channel disabled'.
.PARAMETER Channel
    채널 이름(예: 'Microsoft-Windows-WMI-Activity/Operational').
.PARAMETER Config
    같은 채널의 wevtutil gl 결과(Invoke-EAWevtutil 반환값).
.PARAMETER FileName
    Get-EAEvtxFileName으로 정한 결과 파일명.
.OUTPUTS
    Invoke-IRCollectionItem 결과 형식 @{Status; RecordCount; Reason; OutputFile}.
#>
function Export-EAEventLog {
    param([string]$Channel, [pscustomobject]$Config, [string]$FileName)

    if ($Config.ExitCode -ne 0) {
        $e = ConvertFrom-EAWevtutilExit -ExitCode $Config.ExitCode
        return @{ Status = $e.Status; RecordCount = 0; OutputFile = ''
            Reason = ('{0}: wevtutil gl exit={1} {2}' -f $e.Code, $Config.ExitCode, $Config.Output) }
    }

    $fileName = $FileName
    $enabled = Get-EAWevtutilField -Text $Config.Output -Key 'enabled'
    $disabledNote = if ($enabled -eq 'false') { 'channel disabled' } else { '' }
    $relPath = '20_event_autorun\evtx\' + $fileName

    $gli = Invoke-EAWevtutil -ArgumentList @('gli', $Channel)
    if ($gli.ExitCode -ne 0) {
        $e = ConvertFrom-EAWevtutilExit -ExitCode $gli.ExitCode
        if ($gli.ExitCode -eq 2) { $e = [pscustomobject]@{ Status = 'ABSENT'; Code = 'TargetAbsent' } }   # 채널은 있으나 로그 파일이 아직 없음
        return @{ Status = $e.Status; RecordCount = 0; OutputFile = ''
            Reason = (@(('{0}: wevtutil gli exit={1} {2}' -f $e.Code, $gli.ExitCode, $gli.Output), $disabledNote) | Where-Object { $_ }) -join ' / ' }
    }
    $countText = Get-EAWevtutilField -Text $gli.Output -Key 'numberOfLogRecords'
    $count = 0L
    if (-not [long]::TryParse([string]$countText, [ref]$count)) { $count = 0L }

    $dest = Resolve-IROutputPath -RelativePath $relPath
    $epl = Invoke-EAWevtutil -ArgumentList @('epl', $Channel, $dest)
    if ($epl.ExitCode -ne 0) {
        $e = ConvertFrom-EAWevtutilExit -ExitCode $epl.ExitCode
        if ($e.Status -eq 'ABSENT') { $e = [pscustomobject]@{ Status = 'FAILED'; Code = 'QueryFailed' } }
        return @{ Status = 'FAILED'; RecordCount = 0; OutputFile = ''
            Reason = (@(('{0}: wevtutil epl exit={1} {2}' -f $e.Code, $epl.ExitCode, $epl.Output), $disabledNote) | Where-Object { $_ }) -join ' / ' }
    }

    $status = if ($count -gt 0) { 'SUCCESS' } else { 'EMPTY' }
    # acquisition Status는 파일 확보 결과다. 0건 로그도 원본 그대로 내보냈으면 SUCCESS(collection_log만 EMPTY).
    Write-IRAcquisitionLog -ItemId 'FR-04' -SourcePath $Channel -OriginalName $fileName -OutputFile $relPath `
        -Method 'WevtutilExport' -Status 'SUCCESS' -AcquiredTime_UTC (Get-IRUtcNow)
    return @{ Status = $status; RecordCount = $count; Reason = $disabledNote; OutputFile = $relPath }
}

# 목적: 결과 파일명을 정한다. wevtutil gl의 logFileName에서 파일 이름 부분(원본 파일명),
#       읽지 못하면 채널 이름의 '/'를 '%4'로 바꾼 이름.
# 입력: 채널 이름, gl 결과. 출력: 파일명.
function Get-EAEvtxFileName {
    param([string]$Channel, [pscustomobject]$Config)
    if ($Config.ExitCode -eq 0) {
        $logFileName = Get-EAWevtutilField -Text $Config.Output -Key 'logFileName'
        if ($logFileName) {
            $leaf = Split-Path -Path $logFileName -Leaf
            if ($leaf -and $leaf.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0) { return $leaf }
        }
    }
    return $Channel.Replace('/', '%4') + '.evtx'
}

# 목적: collect.json의 EventChannels 전체를 채널마다 한 행씩 수집한다.
# 입력: 컨텍스트. 출력: 없음(collection_log 기록).
function Invoke-EAEvtxCollection {
    param([pscustomobject]$Context)
    $channels = @($Context.Config.EventChannels)
    $dir = New-IROutputDirectory -RelativePath '20_event_autorun\evtx'

    foreach ($ch in $channels) {
        # ItemName은 실제 파일명이므로 gl을 먼저 한 번 실행해 이름을 정하고, 같은 결과를 내보내기에도 쓴다.
        $gl = Invoke-EAWevtutil -ArgumentList @('gl', $ch)
        $fileName = Get-EAEvtxFileName -Channel $ch -Config $gl

        Invoke-IRCollectionItem -ItemId 'FR-04' -ItemName $fileName -Source $ch -ScriptBlock {
            if (-not $dir) { throw '결과 폴더 20_event_autorun\evtx를 만들 수 없습니다.' }
            Export-EAEventLog -Channel $ch -Config $gl -FileName $fileName
        }
    }
}

#endregion

#region autorun - services

<#
.SYNOPSIS
    서비스 목록을 services.csv로 저장한다(Win32_Service만, 커널 드라이버 제외).
.DESCRIPTION
    필수: Name, State, PathName. PathName이 원본에 없으면 빈 칸, ErrorReason도 비운다.
    Account는 Win32_Service.StartName(LocalSystem 등 이름 그대로).
    조회 자체가 실패하면 래퍼가 FAILED와 상태 표시 행을 남긴다.
.OUTPUTS
    없음(collection_log 기록).
#>
function Invoke-EAServiceCollection {
    $cols = @('Name', 'DisplayName', 'Description', 'State', 'StartMode', 'PathName', 'Account')
    $rel = '20_event_autorun\autorun\services.csv'
    Invoke-IRCollectionItem -ItemId 'FR-04' -ItemName 'services' -Source 'Win32_Service' `
        -FailureCsv @{ RelativePath = $rel; Columns = $cols } -ScriptBlock {
        $services = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)
        $observed = Get-IRUtcNow
        $rows = foreach ($s in $services) {
            [pscustomobject]@{
                Name             = [string]$s.Name
                DisplayName      = [string]$s.DisplayName
                Description      = [string]$s.Description
                State            = [string]$s.State
                StartMode        = [string]$s.StartMode
                PathName         = [string]$s.PathName
                Account          = [string]$s.StartName
                ObservedTime_UTC = $observed
                ErrorReason      = ''
            }
        }
        $status = Resolve-IRItemStatus -Rows $rows -RequiredColumns @('Name', 'State', 'PathName')
        $csv = Export-IRCsv -RelativePath $rel -Columns $cols -Rows $rows -Status $status
        @{ Status = $status; RecordCount = $csv.RecordCount; Reason = ''; OutputFile = $rel }
    }
}

#endregion

#region autorun - scheduled_tasks

# 목적: 작업 스케줄러 COM 서비스에 연결한다(읽기 전용으로만 사용).
# 입력: 없음. 출력: Schedule.Service COM 객체. 실패하면 예외.
function Connect-EATaskService {
    $service = New-Object -ComObject 'Schedule.Service'
    $service.Connect()
    return $service
}

# 목적: 트리거 하나를 문서 형식 문자열로 바꾼다.
#       '<유형>' 또는 '<유형> <StartBoundary 원문>', Event는 'Event <Subscription 원문>'.
# 입력: ITrigger COM 객체. 출력: 문자열.
function ConvertTo-EATriggerText {
    param($Trigger)
    # TASK_TRIGGER_TYPE2 (10은 미사용 번호)
    $types = @{
        0 = 'Event'; 1 = 'Once'; 2 = 'Daily'; 3 = 'Weekly'; 4 = 'Monthly'; 5 = 'MonthlyDOW'
        6 = 'Idle'; 7 = 'Registration'; 8 = 'Boot'; 9 = 'Logon'; 11 = 'SessionStateChange'; 12 = 'Custom'
    }
    $typeId = [int]$Trigger.Type
    $type = if ($types.ContainsKey($typeId)) { $types[$typeId] } else { 'Custom' }
    switch ($type) {
        'Event' { return ('Event ' + [string]$Trigger.Subscription).TrimEnd() }
        { $_ -in 'Once', 'Daily', 'Weekly', 'Monthly', 'MonthlyDOW' } { return ($type + ' ' + [string]$Trigger.StartBoundary).TrimEnd() }
        default { return $type }
    }
}

# 목적: 동작 하나를 문자열로 바꾼다. Exec: '실행 파일 인자', ComHandler: 'ComHandler <ClassId> <Data>'.
# 입력: IAction COM 객체. 출력: 문자열.
function ConvertTo-EAActionText {
    param($Action)
    switch ([int]$Action.Type) {
        0 { return ([string]$Action.Path + ' ' + [string]$Action.Arguments).TrimEnd() }
        5 { return ('ComHandler ' + [string]$Action.ClassId + ' ' + [string]$Action.Data).TrimEnd() }
        6 { return 'SendEmail' }
        7 { return 'ShowMessage' }
        default { return ('ActionType' + [int]$Action.Type) }
    }
}

# 목적: COM 날짜 값을 UTC 문자열로. 실행 이력 없음(1999-11-30 등 2000년 이전)·값 없음은 빈 칸.
# 입력: DateTime(현지). 출력: 문자열.
function ConvertTo-EATaskTime {
    param($Value)
    if ($null -eq $Value -or -not ($Value -is [datetime])) { return '' }
    if ($Value.Year -lt 2000) { return '' }
    return ConvertTo-IRUtcString -DateTime $Value -AssumeKind Local
}

# 목적: 작업 하나를 scheduled_tasks.csv 행으로 만든다. 칸별로 읽기 실패를 ErrorReason에 남긴다.
# 입력: IRegisteredTask, 폴더 경로. 출력: 행 객체.
function ConvertTo-EATaskRow {
    param($Task, [string]$FolderPath)
    $errors = New-Object System.Collections.Generic.List[string]
    $taskPath = if ($FolderPath -eq '\') { '\' } else { $FolderPath + '\' }
    $row = [ordered]@{
        TaskPath = $taskPath; TaskName = [string]$Task.Name; State = ''; Author = ''
        Triggers = ''; Actions = ''; Account = ''; LastRunTime_UTC = ''; NextRunTime_UTC = ''
        ObservedTime_UTC = (Get-IRUtcNow); ErrorReason = ''
    }

    try {
        $states = @{ 0 = 'Unknown'; 1 = 'Disabled'; 2 = 'Queued'; 3 = 'Ready'; 4 = 'Running' }   # TASK_STATE
        $stateId = [int]$Task.State
        $row.State = if ($states.ContainsKey($stateId)) { $states[$stateId] } else { [string]$stateId }
    }
    catch { $errors.Add(('{0}: State' -f (Get-IRErrorCode -ErrorRecord $_))) }

    $definition = $null
    try { $definition = $Task.Definition }
    catch {
        $code = Get-IRErrorCode -ErrorRecord $_
        foreach ($c in 'Author', 'Triggers', 'Actions', 'Account') { $errors.Add(('{0}: {1}' -f $code, $c)) }
    }
    if ($definition) {
        try { $row.Author = [string]$definition.RegistrationInfo.Author } catch { $errors.Add(('{0}: Author' -f (Get-IRErrorCode -ErrorRecord $_))) }
        try {
            $row.Triggers = ConvertTo-IRJsonArray -Values @(foreach ($tr in $definition.Triggers) { ConvertTo-EATriggerText -Trigger $tr })
        }
        catch { $errors.Add(('{0}: Triggers' -f (Get-IRErrorCode -ErrorRecord $_))) }
        try {
            $row.Actions = ConvertTo-IRJsonArray -Values @(foreach ($ac in $definition.Actions) { ConvertTo-EAActionText -Action $ac })
        }
        catch { $errors.Add(('{0}: Actions' -f (Get-IRErrorCode -ErrorRecord $_))) }
        try {
            $account = [string]$definition.Principal.UserId
            if (-not $account) { $account = [string]$definition.Principal.GroupId }
            $row.Account = $account
        }
        catch { $errors.Add(('{0}: Account' -f (Get-IRErrorCode -ErrorRecord $_))) }
    }

    try { $row.LastRunTime_UTC = ConvertTo-EATaskTime -Value $Task.LastRunTime } catch { $errors.Add(('{0}: LastRunTime_UTC' -f (Get-IRErrorCode -ErrorRecord $_))) }
    try { $row.NextRunTime_UTC = ConvertTo-EATaskTime -Value $Task.NextRunTime } catch { $errors.Add(('{0}: NextRunTime_UTC' -f (Get-IRErrorCode -ErrorRecord $_))) }

    $row.ErrorReason = Join-IRErrorReason -Entries $errors.ToArray()
    return [pscustomobject]$row
}

<#
.SYNOPSIS
    예약 작업을 scheduled_tasks.csv로 저장한다(작업 스케줄러 COM, 숨김 작업 포함, 읽기 전용).
.DESCRIPTION
    CIM(Get-ScheduledTask)은 Monthly·MonthlyDOW·Custom 트리거를 구분하지 못해 COM의 트리거 유형 번호를 쓴다.
    필수: TaskPath, TaskName, Actions. Triggers, Actions는 JSON 배열 문자열.
    SD를 지운 숨김 작업(API로 보이지 않는 작업)은 범위에서 제외한다.
    하위 폴더를 열지 못하면 그 폴더만 빼고 PARTIAL, Reason에 폴더 목록.
.OUTPUTS
    없음(collection_log 기록).
#>
function Invoke-EAScheduledTaskCollection {
    $cols = @('TaskPath', 'TaskName', 'State', 'Author', 'Triggers', 'Actions', 'Account', 'LastRunTime_UTC', 'NextRunTime_UTC')
    $rel = '20_event_autorun\autorun\scheduled_tasks.csv'
    Invoke-IRCollectionItem -ItemId 'FR-04' -ItemName 'scheduled_tasks' -Source 'Schedule.Service (COM)' `
        -FailureCsv @{ RelativePath = $rel; Columns = $cols } -ScriptBlock {
        $service = Connect-EATaskService
        $rows = New-Object System.Collections.Generic.List[object]
        $failedFolders = New-Object System.Collections.Generic.List[string]
        $pending = New-Object System.Collections.Generic.Stack[object]
        $pending.Push($service.GetFolder('\'))
        while ($pending.Count -gt 0) {
            $folder = $pending.Pop()
            $folderPath = [string]$folder.Path
            try {
                foreach ($task in $folder.GetTasks(1)) { $rows.Add((ConvertTo-EATaskRow -Task $task -FolderPath $folderPath)) }   # 1 = 숨김 작업 포함
                foreach ($sub in $folder.GetFolders(0)) { $pending.Push($sub) }
            }
            catch {
                $failedFolders.Add(('{0} ({1}: {2})' -f $folderPath, (Get-IRErrorCode -ErrorRecord $_), $_.Exception.Message))
            }
        }
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($service)

        $partial = $failedFolders.Count -gt 0
        $status = Resolve-IRItemStatus -Rows $rows.ToArray() -RequiredColumns @('TaskPath', 'TaskName', 'Actions') -PartialItem:$partial
        $csv = Export-IRCsv -RelativePath $rel -Columns $cols -Rows $rows.ToArray() -Status $status
        $reason = if ($partial) { 'Folder not readable: ' + ($failedFolders -join '; ') } else { '' }
        @{ Status = $status; RecordCount = $csv.RecordCount; Reason = $reason; OutputFile = $rel }
    }
}

#endregion

<#
.SYNOPSIS
    20번 모듈 진입 함수. FR-04 이벤트 및 자동 실행 항목을 순서대로 수집한다.
.PARAMETER Context
    New-IRContext 결과(OutputRoot, Config 등).
.OUTPUTS
    없음. 결과는 collection_log·acquisition과 결과 파일로 남는다.
#>
function Invoke-IRModule {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][pscustomobject]$Context)
    Set-StrictMode -Version 2.0

    # 1. 이벤트 로그: 수집 과정(WMI·PowerShell)이 남기는 흔적보다 먼저 내보낸다.
    Invoke-EAEvtxCollection -Context $Context

    # 2. 자동 실행 설정
    Invoke-EAServiceCollection
    Invoke-EAScheduledTaskCollection
}
