#Requires -Version 5.1
<#
    21_NtfsRegistry.ps1  (FR-05 NTFS·레지스트리)
    결과: 21_ntfs_registry\volumes\<드라이브>\, hives\, users\<사용자명>_<RID>\
    진입 함수: Invoke-IRModule -Context. 내부 함수 접두사: NR.
    lib(Log → Tools → Common → Precheck)는 메인이 불러온 상태를 전제로 한다.
    잠긴 파일은 Copy-IRFile -Mode RawCopyFirst(RawCopy → 일반 복사)로 확보한다.
#>

#region 볼륨

<#
.SYNOPSIS
    수집 대상 볼륨 목록을 만든다(발주처 Q6).
.DESCRIPTION
    대상: 드라이브 문자가 있는 로컬 고정 디스크(DriveType Fixed). 네트워크·이동식 드라이브는 대상이 아니다.
    결과를 저장하는 외부 매체 드라이브는 제외한다. 단, 결과를 시스템 드라이브에 저장한 경우(사전 점검 경고 후 진행)
    시스템 볼륨은 필수 대상이므로 제외하지 않는다.
    준비되지 않은 볼륨(BitLocker 잠김 등)과 NTFS가 아닌 볼륨도 목록에 넣고, 항목 단계에서 상태를 기록한다.
.PARAMETER Context
    New-IRContext 결과.
.OUTPUTS
    배열 {Letter('C'), Root('C:\'), IsReady, Format('NTFS' 등, 읽지 못하면 빈 값), Message}. 예외 없음.
#>
function Get-NRTargetVolume {
    param([pscustomobject]$Context)
    $outputRoot = [IO.Path]::GetPathRoot([string]$Context.OutputRoot)
    $systemRoot = $env:SystemDrive.TrimEnd('\') + '\'

    $drives = @()
    try { $drives = @([IO.DriveInfo]::GetDrives()) }
    catch { Write-Warning ('드라이브 목록 조회 실패: ' + $_.Exception.Message) }

    $result = New-Object System.Collections.Generic.List[object]
    foreach ($d in $drives) {
        if ($d.DriveType -ne [IO.DriveType]::Fixed) { continue }
        $root = [string]$d.Name   # 'C:\'
        if ($outputRoot -and $root -ieq $outputRoot -and $root -ine $systemRoot) {
            Write-Verbose ('결과 저장 드라이브라 제외: {0}' -f $root)
            continue
        }

        $isReady = $false; $format = ''; $message = ''
        try {
            $isReady = [bool]$d.IsReady
            if ($isReady) { $format = [string]$d.DriveFormat }
            else { $message = 'volume not ready (BitLocker locked, etc.)' }
        }
        catch {
            $isReady = $false
            $message = $_.Exception.Message
        }
        $result.Add([pscustomobject]@{
                Letter  = $root.Substring(0, 1).ToUpperInvariant()
                Root    = $root
                IsReady = $isReady
                Format  = $format
                Message = $message
            })
    }
    return $result.ToArray()
}

<#
.SYNOPSIS
    볼륨의 NTFS 메타파일 하나를 결과 폴더로 복사한다($LogFile, $UsnJrnl:$J, $MFT 공용).
.PARAMETER Volume
    Get-NRTargetVolume 항목.
.PARAMETER MetaPath
    볼륨 루트 기준 원본 경로(예: '$LogFile'). acquisition의 OriginalName에 그대로 남는다.
.PARAMETER OutputName
    결과 파일명(예: 'LogFile.bin'). 원래 이름에 파일명으로 쓸 수 없는 글자가 있어 문서에 정한 이름을 쓴다.
.OUTPUTS
    Invoke-IRCollectionItem 결과 형식 @{Status; RecordCount; Reason; OutputFile}.
      볼륨 준비 안 됨   FAILED       QueryFailed
      NTFS 아님         UNSUPPORTED  NotSupported
      확보              SUCCESS      RecordCount 1 (RawCopy·일반 복사 모두 원본 바이트 그대로)
      확보 실패         FAILED       Copy-IRFile의 ErrorCode
#>
function Copy-NRVolumeFile {
    param([pscustomobject]$Volume, [string]$MetaPath, [string]$OutputName)
    if (-not $Volume.IsReady) {
        return @{ Status = 'FAILED'; RecordCount = 0; OutputFile = ''
            Reason = ('QueryFailed: {0} {1}' -f $Volume.Root, $Volume.Message) }
    }
    if ($Volume.Format -ne 'NTFS') {
        return @{ Status = 'UNSUPPORTED'; RecordCount = 0; OutputFile = ''
            Reason = ('NotSupported: {0} file system is {1}' -f $Volume.Root, $Volume.Format) }
    }

    $source = $Volume.Root + $MetaPath
    $rel = '21_ntfs_registry\volumes\{0}\{1}' -f $Volume.Letter, $OutputName
    $r = Copy-IRFile -SourcePath $source -RelativeDestination $rel -ItemId 'FR-05' -OriginalName $MetaPath -Mode RawCopyFirst
    if ($r.Success) {
        # 첫 방식이 실패한 뒤 다른 방식으로 확보했으면 Message에 첫 방식의 실패 내용이 남는다.
        return @{ Status = 'SUCCESS'; RecordCount = 1; OutputFile = $rel; Reason = [string]$r.Message }
    }
    return @{ Status = 'FAILED'; RecordCount = 0; OutputFile = ''
        Reason = ('{0}: {1}' -f $r.ErrorCode, $r.Message) }
}

# 목적: 볼륨 하나의 $LogFile을 수집하고 collection_log에 한 행 남긴다.
# 입력: Get-NRTargetVolume 항목. 출력: 없음.
function Invoke-NRLogFileCollection {
    param([pscustomobject]$Volume)
    Invoke-IRCollectionItem -ItemId 'FR-05' -ItemName ('$LogFile ({0}:)' -f $Volume.Letter) -Source ($Volume.Root + '$LogFile') -ScriptBlock {
        Copy-NRVolumeFile -Volume $Volume -MetaPath '$LogFile' -OutputName 'LogFile.bin'
    }
}

#endregion

<#
.SYNOPSIS
    FR-05 수집 진입 함수.
.PARAMETER Context
    New-IRContext 결과.
.OUTPUTS
    없음(collection_log, acquisition 기록).
#>
function Invoke-IRModule {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][pscustomobject]$Context)
    Set-StrictMode -Version 2.0

    # 1. 볼륨별 NTFS 메타파일: 빨리 덮어써지는 것부터($LogFile → $UsnJrnl:$J → $MFT).
    $volumes = @(Get-NRTargetVolume -Context $Context)
    foreach ($v in $volumes) {
        Invoke-NRLogFileCollection -Volume $v
    }
}
