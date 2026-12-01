#Requires -Version 5.1
# VM 전용: 시험용 VM에서만 실행한다. 대상 PC·개인 PC에서 실행하지 않는다.
<#
    20_EventAutorun 시험용 흔적 생성 (관리자 PowerShell 64비트)
    정리는 같은 폴더의 Remove.ps1.
#>

#region evtx
# Application 로그: 원본 IRTest, ID 999 이벤트 1건
# 확인: Get-WinEvent -Path "<결과루트>\20_event_autorun\evtx\Application.evtx" -FilterXPath "*[System[Provider[@Name='IRTest'] and EventID=999]]"
& "$env:SystemRoot\System32\eventcreate.exe" /L APPLICATION /SO IRTest /ID 999 /T INFORMATION /D "IR-TEST-EVTX-APP" | Out-Null

# WMI-Activity: 없는 클래스를 조회해 이벤트 5858(오류) 1건
# 확인: Get-WinEvent -Path "<결과루트>\20_event_autorun\evtx\Microsoft-Windows-WMI-Activity%4Operational.evtx" -FilterXPath "*[System[EventID=5858]]" | Where-Object Message -match 'IRTest_NoSuchClass'
try { Get-CimInstance -Namespace root\cimv2 -ClassName IRTest_NoSuchClass -ErrorAction Stop | Out-Null } catch { Write-Verbose 'expected: invalid class' }
#endregion

#region services
# 시작하지 않는 수동 서비스 1개. 실행 파일은 일부러 없는 경로(공격자 서비스처럼 ProgramData 아래)로 둔다.
# 확인: services.csv에 Name=IRTestSvc, State=Stopped, StartMode=Manual,
#       PathName="C:\ProgramData\IRTest\irsvc.exe" -k irtest, Account=LocalSystem, Description=IR-TEST-SVC
if (-not (Get-Service -Name 'IRTestSvc' -ErrorAction SilentlyContinue)) {
    New-Service -Name 'IRTestSvc' -BinaryPathName '"C:\ProgramData\IRTest\irsvc.exe" -k irtest' `
        -DisplayName 'IR Test Service' -Description 'IR-TEST-SVC' -StartupType Manual | Out-Null
}
#endregion
