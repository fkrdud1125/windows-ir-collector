#Requires -Version 5.1
# VM 전용: 시험용 VM에서만 실행한다. 대상 PC·개인 PC에서 실행하지 않는다.
<#
    21_NtfsRegistry 시험용 흔적 생성 (관리자 PowerShell 64비트)
    정리는 같은 폴더의 Remove.ps1.
#>

#region volumes - $LogFile
# C:\IRTest21 폴더에 파일을 만들고 이름을 바꾼다. NTFS가 이 변경을 $LogFile에 기록한다.
# 확인(결과 루트 기준):
#   1) 21_ntfs_registry\volumes\C\LogFile.bin 앞 4바이트가 'RSTR'(재시작 영역 서명)
#   2) 80_report\collection_log.csv: ItemName '$LogFile (C:)', Status SUCCESS, RecordCount 1
#   3) 80_report\acquisition.csv: SourcePath 'C:\$LogFile', OriginalName '$LogFile', Method RawCopy, Status SUCCESS
$dir = 'C:\IRTest21'
[void][IO.Directory]::CreateDirectory($dir)
$marker = Join-Path $dir 'ir21_marker.txt'
$renamed = Join-Path $dir 'ir21_marker_renamed.txt'
if (Test-Path -LiteralPath $renamed) { Remove-Item -LiteralPath $renamed -Force }
[IO.File]::WriteAllText($marker, 'IR-TEST-21-LOGFILE')
Rename-Item -LiteralPath $marker -NewName 'ir21_marker_renamed.txt'
#endregion
