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

#region scheduled_tasks
# 숨김 작업 \IRTest\IRTestTask: 트리거 3개(Logon, Daily, Monthly), 동작 1개, SYSTEM 계정.
# Monthly는 New-ScheduledTaskTrigger로 만들 수 없어 XML로 등록한다.
# 확인: scheduled_tasks.csv에서 TaskPath=\IRTest\, TaskName=IRTestTask, Author=IR-TEST-TASK,
#       Triggers=["Logon","Daily 2026-12-01T09:00:00","Monthly 2026-12-05T10:00:00"],
#       Actions=["C:\\ProgramData\\IRTest\\run.exe -s"], LastRunTime_UTC 빈 칸(실행 이력 없음)
$taskXml = @'
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Author>IR-TEST-TASK</Author></RegistrationInfo>
  <Triggers>
    <LogonTrigger><Enabled>true</Enabled></LogonTrigger>
    <CalendarTrigger><StartBoundary>2026-12-01T09:00:00</StartBoundary><ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay></CalendarTrigger>
    <CalendarTrigger><StartBoundary>2026-12-05T10:00:00</StartBoundary><ScheduleByMonth><DaysOfMonth><Day>5</Day></DaysOfMonth><Months><January/><February/><March/><April/><May/><June/><July/><August/><September/><October/><November/><December/></Months></ScheduleByMonth></CalendarTrigger>
  </Triggers>
  <Principals><Principal id="Author"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings><Hidden>true</Hidden><Enabled>true</Enabled></Settings>
  <Actions Context="Author"><Exec><Command>C:\ProgramData\IRTest\run.exe</Command><Arguments>-s</Arguments></Exec></Actions>
</Task>
'@
if (-not (Get-ScheduledTask -TaskPath '\IRTest\' -TaskName 'IRTestTask' -ErrorAction SilentlyContinue)) {
    Register-ScheduledTask -TaskPath '\IRTest\' -TaskName 'IRTestTask' -Xml $taskXml | Out-Null
}
#endregion

#region run_keys
# HKLM Run(REG_SZ, REG_MULTI_SZ), HKLM WOW6432Node Run, HKLM RunOnceEx\IRTest0001, 현재 사용자(HKU) Run(REG_EXPAND_SZ)
# 확인(run_keys.csv):
#   HKLM / SOFTWARE\Microsoft\Windows\CurrentVersion\Run / IRTestRun   / "C:\ProgramData\IRTest\run.exe" -k
#   HKLM / SOFTWARE\Microsoft\Windows\CurrentVersion\Run / IRTestMulti / ["C:\\ProgramData\\IRTest\\a.exe","-x"]
#   HKLM / SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run / IRTestRun32 / C:\ProgramData\IRTest\run32.exe
#   HKLM / SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnceEx\IRTest0001 / IRTestEx / C:\ProgramData\IRTest\ex.exe
#   HKU  / <이 계정> / Software\Microsoft\Windows\CurrentVersion\Run / IRTestUserRun / %APPDATA%\IRTest\u.exe (펼치지 않은 원문)
$cvRun = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
New-ItemProperty -Path $cvRun -Name 'IRTestRun' -PropertyType String -Value '"C:\ProgramData\IRTest\run.exe" -k' -Force | Out-Null
New-ItemProperty -Path $cvRun -Name 'IRTestMulti' -PropertyType MultiString -Value @('C:\ProgramData\IRTest\a.exe', '-x') -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' -Name 'IRTestRun32' -PropertyType String -Value 'C:\ProgramData\IRTest\run32.exe' -Force | Out-Null
$runOnceEx = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnceEx\IRTest0001'
if (-not (Test-Path $runOnceEx)) { New-Item -Path $runOnceEx -Force | Out-Null }
New-ItemProperty -Path $runOnceEx -Name 'IRTestEx' -PropertyType String -Value 'C:\ProgramData\IRTest\ex.exe' -Force | Out-Null
New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'IRTestUserRun' -PropertyType ExpandString -Value '%APPDATA%\IRTest\u.exe' -Force | Out-Null
#endregion

#region startup_folders
# AllUsers 시작 폴더: 바로가기 IRTestAll.lnk → C:\ProgramData\IRTest\all.exe
# 현재 사용자 시작 폴더: 숨김 파일 irtest_hidden.bat
# 현재 사용자 Startup 리디렉션: User Shell Folders\Startup → C:\ProgramData\IRTest\UserStartup (안에 irtest_redirect.bat)
#   원래 값은 C:\ProgramData\IRTest\orig_startup.txt에 저장하고 Remove.ps1이 되돌린다.
# 확인(startup_folders.csv):
#   AllUsers / ...\ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp / IRTestAll.lnk / TargetPath=C:\ProgramData\IRTest\all.exe
#   User / <이 계정> / <프로필>\AppData\Roaming\...\Startup / irtest_hidden.bat (숨김 파일도 수집)
#   User / <이 계정> / C:\ProgramData\IRTest\UserStartup / irtest_redirect.bat (리디렉션 경로도 수집)
$irDir = 'C:\ProgramData\IRTest'
New-Item -ItemType Directory -Path "$irDir\UserStartup" -Force | Out-Null
$wsh = New-Object -ComObject 'WScript.Shell'
$lnk = $wsh.CreateShortcut((Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp\IRTestAll.lnk'))
$lnk.TargetPath = "$irDir\all.exe"
$lnk.Save()
$hidden = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\irtest_hidden.bat'
Set-Content -LiteralPath $hidden -Value '@echo IR-TEST' -Encoding ASCII
(Get-Item -LiteralPath $hidden -Force).Attributes = 'Hidden'
Set-Content -LiteralPath "$irDir\UserStartup\irtest_redirect.bat" -Value '@echo IR-TEST-REDIRECT' -Encoding ASCII
$usfKey = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
if (-not (Test-Path "$irDir\orig_startup.txt")) {
    Set-Content -LiteralPath "$irDir\orig_startup.txt" -Value ($usfKey.GetValue('Startup', '', 'DoNotExpandEnvironmentNames')) -Encoding UTF8
}
Set-ItemProperty -Path $usfKey.PSPath -Name 'Startup' -Value "$irDir\UserStartup" -Type ExpandString
#endregion

#region winlogon
# Windows가 쓰지 않는 시험용 값 + DefaultPassword(가림 확인용). 로그온 동작에 영향을 주는 Userinit·Shell은 건드리지 않는다.
# DefaultPassword는 원래 없을 때만 만들고, 만들었다는 표시를 남겨 Remove.ps1이 그때만 지운다.
# 확인(winlogon.csv):
#   HKLM / SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon / IRTestValue / C:\ProgramData\IRTest\wl.exe
#   HKLM / 같음 / DefaultPassword / <REDACTED>   (실제 값 IR-TEST-PASSWORD가 CSV에 없어야 함)
#   HKU  / <이 계정> / Software\Microsoft\Windows NT\CurrentVersion\Winlogon / IRTestUserValue / IR-TEST-USER
$wlKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
New-ItemProperty -Path $wlKey -Name 'IRTestValue' -PropertyType String -Value 'C:\ProgramData\IRTest\wl.exe' -Force | Out-Null
if ($null -eq (Get-Item $wlKey).GetValue('DefaultPassword', $null)) {
    New-ItemProperty -Path $wlKey -Name 'DefaultPassword' -PropertyType String -Value 'IR-TEST-PASSWORD' | Out-Null
    New-Item -ItemType Directory -Path 'C:\ProgramData\IRTest' -Force | Out-Null
    Set-Content -LiteralPath 'C:\ProgramData\IRTest\created_defaultpassword.txt' -Value 'created by New.ps1' -Encoding ASCII
}
$wlUser = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
if (-not (Test-Path $wlUser)) { New-Item -Path $wlUser -Force | Out-Null }
New-ItemProperty -Path $wlUser -Name 'IRTestUserValue' -PropertyType String -Value 'IR-TEST-USER' -Force | Out-Null
#endregion

#region wmi_subscriptions
# Filter + CommandLineEventConsumer + Binding (실행 파일은 없는 경로라 실제로 실행되지 않는다)
# 확인(wmi_subscriptions.csv):
#   Filter   / IRTestFilter   / Query=SELECT * FROM __InstanceModificationEvent WITHIN 3600 WHERE TargetInstance ISA 'Win32_LocalTime' AND TargetInstance.Hour = 3
#   Consumer / IRTestConsumer / ConsumerType=CommandLineEventConsumer / Command=C:\ProgramData\IRTest\wmi.exe -x
#   Binding  / Filter=IRTestFilter / Consumer=IRTestConsumer
$ns = 'root\subscription'
$wmiFilter = Get-CimInstance -Namespace $ns -ClassName __EventFilter -Filter "Name='IRTestFilter'"
if (-not $wmiFilter) {
    $wmiFilter = New-CimInstance -Namespace $ns -ClassName __EventFilter -Property @{
        Name = 'IRTestFilter'; EventNamespace = 'root\cimv2'; QueryLanguage = 'WQL'
        Query = "SELECT * FROM __InstanceModificationEvent WITHIN 3600 WHERE TargetInstance ISA 'Win32_LocalTime' AND TargetInstance.Hour = 3"
    }
}
$wmiConsumer = Get-CimInstance -Namespace $ns -ClassName CommandLineEventConsumer -Filter "Name='IRTestConsumer'"
if (-not $wmiConsumer) {
    $wmiConsumer = New-CimInstance -Namespace $ns -ClassName CommandLineEventConsumer -Property @{
        Name = 'IRTestConsumer'; CommandLineTemplate = 'C:\ProgramData\IRTest\wmi.exe -x'
    }
}
$hasBinding = Get-CimInstance -Namespace $ns -ClassName __FilterToConsumerBinding | Where-Object { $_.Filter.Name -eq 'IRTestFilter' }
if (-not $hasBinding) {
    New-CimInstance -Namespace $ns -ClassName __FilterToConsumerBinding -Property @{ Filter = [ref]$wmiFilter; Consumer = [ref]$wmiConsumer } | Out-Null
}
#endregion

#region ifeo
# 실제로 실행되지 않는 가짜 이미지 이름만 쓴다(irtest_*.exe).
# 확인(ifeo.csv):
#   HKLM\SOFTWARE\...\Image File Execution Options\irtest_dbg.exe / irtest_dbg.exe / Debugger / C:\ProgramData\IRTest\dbg.exe
#     (같은 키의 MitigationOptions_IRTest 값은 행이 없어야 함: 대상 3개 값만 남김)
#   HKLM\SOFTWARE\Microsoft\...\Image File Execution Options\irtest32.exe / irtest32.exe / GlobalFlag / 512
#     (WOW6432Node 경로로 만들지만 IFEO는 공유 키라 64비트 경로 한 번만 나와야 함. WOW6432Node KeyPath 행은 없어야 함)
#   HKLM\SOFTWARE\...\Image File Execution Options\irtest_filter.exe\IRTestFilter1 / irtest_filter.exe / FilterFullPath, Debugger
#   HKLM\SOFTWARE\...\SilentProcessExit\irtest_dbg.exe / irtest_dbg.exe / ReportingMode=1, MonitorProcess=C:\ProgramData\IRTest\mon.exe
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
New-Item -Path "$ifeo\irtest_dbg.exe" -Force | Out-Null
New-ItemProperty -Path "$ifeo\irtest_dbg.exe" -Name 'Debugger' -PropertyType String -Value 'C:\ProgramData\IRTest\dbg.exe' -Force | Out-Null
New-ItemProperty -Path "$ifeo\irtest_dbg.exe" -Name 'MitigationOptions_IRTest' -PropertyType DWord -Value 1 -Force | Out-Null
$ifeo32 = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
New-Item -Path "$ifeo32\irtest32.exe" -Force | Out-Null
New-ItemProperty -Path "$ifeo32\irtest32.exe" -Name 'GlobalFlag' -PropertyType DWord -Value 512 -Force | Out-Null
New-Item -Path "$ifeo\irtest_filter.exe\IRTestFilter1" -Force | Out-Null
New-ItemProperty -Path "$ifeo\irtest_filter.exe" -Name 'UseFilter' -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -Path "$ifeo\irtest_filter.exe\IRTestFilter1" -Name 'FilterFullPath' -PropertyType String -Value 'C:\ProgramData\IRTest\irtest_filter.exe' -Force | Out-Null
New-ItemProperty -Path "$ifeo\irtest_filter.exe\IRTestFilter1" -Name 'Debugger' -PropertyType String -Value 'C:\ProgramData\IRTest\fdbg.exe' -Force | Out-Null
$spe = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SilentProcessExit'
New-Item -Path "$spe\irtest_dbg.exe" -Force | Out-Null
New-ItemProperty -Path "$spe\irtest_dbg.exe" -Name 'ReportingMode' -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -Path "$spe\irtest_dbg.exe" -Name 'MonitorProcess' -PropertyType String -Value 'C:\ProgramData\IRTest\mon.exe' -Force | Out-Null
#endregion

#region defender_exclusions
# Defender 제외 항목 3종 추가(VM 전용: 보안 설정 변경이므로 실제 PC에서 실행 금지). Remove.ps1이 같은 값만 제거한다.
# Tamper Protection·정책 관리 환경에서는 추가가 거부될 수 있다.
# 확인(defender_exclusions.csv): Path / C:\ProgramData\IRTest\excl, Extension / .irtest, Process / irtest_proc.exe
Add-MpPreference -ExclusionPath 'C:\ProgramData\IRTest\excl' -ExclusionExtension '.irtest' -ExclusionProcess 'irtest_proc.exe'
#endregion

#region proxy
# WinHTTP 프록시와 현재 사용자 프록시를 바꾼다. 원래 값은 C:\ProgramData\IRTest\proxy_orig.json에 저장하고 Remove.ps1이 되돌린다.
# 확인(proxy.csv):
#   WinHTTP / ProxyEnable=True / ProxyServer=127.0.0.1:8888 / ProxyOverride=<local>
#   User / <이 계정> / ProxyEnable=True / ProxyServer=127.0.0.1:8080 / ProxyOverride=<local>;*.irtest
New-Item -ItemType Directory -Path 'C:\ProgramData\IRTest' -Force | Out-Null
$origFile = 'C:\ProgramData\IRTest\proxy_orig.json'
if (-not (Test-Path $origFile)) {
    $conn = Get-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\Connections'
    $winhttp = $conn.GetValue('WinHttpSettings', $null)
    $inetKey = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    $orig = [ordered]@{
        WinHttpSettings = $(if ($null -ne $winhttp) { [Convert]::ToBase64String([byte[]]$winhttp) } else { $null })
        ProxyEnable     = $inetKey.GetValue('ProxyEnable', $null)
        ProxyServer     = $inetKey.GetValue('ProxyServer', $null)
        ProxyOverride   = $inetKey.GetValue('ProxyOverride', $null)
    }
    $orig | ConvertTo-Json | Set-Content -LiteralPath $origFile -Encoding UTF8
}
& "$env:SystemRoot\System32\netsh.exe" winhttp set proxy proxy-server="127.0.0.1:8888" bypass-list="<local>" | Out-Null
$inetPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
Set-ItemProperty -Path $inetPath -Name 'ProxyEnable' -Value 1 -Type DWord
Set-ItemProperty -Path $inetPath -Name 'ProxyServer' -Value '127.0.0.1:8080' -Type String
Set-ItemProperty -Path $inetPath -Name 'ProxyOverride' -Value '<local>;*.irtest' -Type String
#endregion

#region hosts
# hosts 끝에 시험용 줄 1개 추가(표시 문자열 # IR-TEST). Remove.ps1이 이 표시가 있는 줄만 지운다.
# 확인: <결과루트>\20_event_autorun\autorun\hosts 에 "203.0.113.10 irtest.example # IR-TEST" 줄이 있어야 하고,
#       collection_log hosts 행 Source=C:\Windows\System32\drivers\etc\hosts, acquisition Method=FileCopy
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
if (-not (Select-String -LiteralPath $hostsPath -Pattern '# IR-TEST' -SimpleMatch -Quiet)) {
    Add-Content -LiteralPath $hostsPath -Value '203.0.113.10 irtest.example # IR-TEST' -Encoding ASCII
}
#endregion

#region powershell_history
# 현재 사용자 PSReadLine 폴더: ConsoleHost_history.txt에 표시 줄 추가 + 다른 호스트 기록 파일 1개 생성
# 확인: <결과루트>\20_event_autorun\users\<사용자명>_<RID>\ 에
#       ConsoleHost_history.txt(마지막 부분에 "Write-Output IR-TEST-HISTORY")와 IRTest Host_history.txt가 원래 이름 그대로 있어야 함.
#       collection_log powershell_history_<사용자명>_<RID> 행 SUCCESS, RecordCount=2(원래 다른 기록 파일이 있으면 그만큼 더)
$psrl = Join-Path $env:APPDATA 'Microsoft\Windows\PowerShell\PSReadLine'
New-Item -ItemType Directory -Path $psrl -Force | Out-Null
Add-Content -LiteralPath (Join-Path $psrl 'ConsoleHost_history.txt') -Value 'Write-Output IR-TEST-HISTORY' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $psrl 'IRTest Host_history.txt') -Value 'Get-Process # IR-TEST-OTHER-HOST' -Encoding UTF8
#endregion
