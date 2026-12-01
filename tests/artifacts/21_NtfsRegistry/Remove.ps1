#Requires -Version 5.1
# VM 전용: 시험용 VM에서만 실행한다. 대상 PC·개인 PC에서 실행하지 않는다.
<#
    21_NtfsRegistry 시험용 흔적 정리 (관리자 PowerShell 64비트)
    New.ps1이 만든 흔적만 되돌린다. $LogFile·$UsnJrnl에 남은 기록은 되돌릴 수 없다.
#>

#region volumes - $LogFile
$dir = 'C:\IRTest21'
if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
#endregion
