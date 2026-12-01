#Requires -Version 5.1
# VM 전용: 시험용 VM에서만 실행한다. 대상 PC·개인 PC에서 실행하지 않는다.
<#
    20_EventAutorun 시험용 흔적 정리 (관리자 PowerShell 64비트)
    New.ps1이 만든 흔적만 되돌린다. 이벤트 로그 자체는 지우지 않는다(로그 삭제 금지 원칙).
#>

#region evtx
# eventcreate가 등록한 이벤트 원본 IRTest 제거(이미 기록된 이벤트는 남는다)
if ([Diagnostics.EventLog]::SourceExists('IRTest')) { Remove-EventLog -Source 'IRTest' }
# WMI-Activity 5858 이벤트는 되돌릴 대상이 없다.
#endregion

#region services
# 시험용 서비스 삭제(Remove-Service는 PowerShell 6 이상이라 sc.exe 사용). 시작한 적 없는 서비스라 중지 단계는 없다.
if (Get-Service -Name 'IRTestSvc' -ErrorAction SilentlyContinue) {
    & "$env:SystemRoot\System32\sc.exe" delete IRTestSvc | Out-Null
}
#endregion

#region scheduled_tasks
# 시험용 작업과 \IRTest 폴더 삭제
if (Get-ScheduledTask -TaskPath '\IRTest\' -TaskName 'IRTestTask' -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskPath '\IRTest\' -TaskName 'IRTestTask' -Confirm:$false
}
$scheduler = New-Object -ComObject 'Schedule.Service'
$scheduler.Connect()
try { $scheduler.GetFolder('\').DeleteFolder('IRTest', 0) } catch { Write-Verbose '\IRTest 폴더 없음 또는 비어 있지 않음' }
#endregion

#region run_keys
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'IRTestRun', 'IRTestMulti' -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' -Name 'IRTestRun32' -ErrorAction SilentlyContinue
Remove-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnceEx\IRTest0001' -Recurse -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'IRTestUserRun' -ErrorAction SilentlyContinue
#endregion

#region startup_folders
$irDir = 'C:\ProgramData\IRTest'
# Startup 리디렉션 원래 값으로 되돌리기(저장해 둔 값이 없으면 Windows 기본값)
$usfPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
$orig = if (Test-Path "$irDir\orig_startup.txt") { (Get-Content -LiteralPath "$irDir\orig_startup.txt" -Encoding UTF8 | Select-Object -First 1) } else { '' }
if (-not $orig) { $orig = '%USERPROFILE%\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup' }
Set-ItemProperty -Path $usfPath -Name 'Startup' -Value $orig -Type ExpandString
Remove-Item -LiteralPath "$irDir\orig_startup.txt" -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp\IRTestAll.lnk') -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\irtest_hidden.bat') -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath "$irDir\UserStartup" -Recurse -Force -ErrorAction SilentlyContinue
#endregion

#region winlogon
$wlKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Remove-ItemProperty -Path $wlKey -Name 'IRTestValue' -ErrorAction SilentlyContinue
# DefaultPassword는 New.ps1이 만든 경우에만 지운다(원래 있던 값은 건드리지 않음)
if (Test-Path 'C:\ProgramData\IRTest\created_defaultpassword.txt') {
    Remove-ItemProperty -Path $wlKey -Name 'DefaultPassword' -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath 'C:\ProgramData\IRTest\created_defaultpassword.txt' -ErrorAction SilentlyContinue
}
Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name 'IRTestUserValue' -ErrorAction SilentlyContinue
#endregion

#region wmi_subscriptions
# Binding → Consumer → Filter 순서로 삭제
$ns = 'root\subscription'
Get-CimInstance -Namespace $ns -ClassName __FilterToConsumerBinding | Where-Object { $_.Filter.Name -eq 'IRTestFilter' } | Remove-CimInstance
Get-CimInstance -Namespace $ns -ClassName CommandLineEventConsumer -Filter "Name='IRTestConsumer'" | Remove-CimInstance
Get-CimInstance -Namespace $ns -ClassName __EventFilter -Filter "Name='IRTestFilter'" | Remove-CimInstance
#endregion

#region ifeo
$ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
Remove-Item -Path "$ifeo\irtest_dbg.exe", "$ifeo\irtest_filter.exe" -Recurse -ErrorAction SilentlyContinue
Remove-Item -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\irtest32.exe' -Recurse -ErrorAction SilentlyContinue
$spe = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SilentProcessExit'
Remove-Item -Path "$spe\irtest_dbg.exe" -Recurse -ErrorAction SilentlyContinue
# New.ps1이 SilentProcessExit 키를 새로 만들었고 비어 있으면 키도 정리
if ((Test-Path $spe) -and -not (Get-ChildItem $spe) -and -not (Get-Item $spe).GetValueNames()) { Remove-Item -Path $spe -ErrorAction SilentlyContinue }
#endregion

#region defender_exclusions
Remove-MpPreference -ExclusionPath 'C:\ProgramData\IRTest\excl' -ExclusionExtension '.irtest' -ExclusionProcess 'irtest_proc.exe' -ErrorAction SilentlyContinue
#endregion

#region proxy
# New.ps1이 저장한 원래 값으로 되돌린다(값이 원래 없었으면 삭제)
$origFile = 'C:\ProgramData\IRTest\proxy_orig.json'
if (Test-Path $origFile) {
    $orig = Get-Content -LiteralPath $origFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $connPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\Connections'
    if ($orig.WinHttpSettings) {
        Set-ItemProperty -Path $connPath -Name 'WinHttpSettings' -Value ([Convert]::FromBase64String($orig.WinHttpSettings)) -Type Binary
    }
    else { & "$env:SystemRoot\System32\netsh.exe" winhttp reset proxy | Out-Null }
    $inetPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    foreach ($n in 'ProxyEnable', 'ProxyServer', 'ProxyOverride') {
        if ($null -eq $orig.$n) { Remove-ItemProperty -Path $inetPath -Name $n -ErrorAction SilentlyContinue }
        elseif ($n -eq 'ProxyEnable') { Set-ItemProperty -Path $inetPath -Name $n -Value ([int]$orig.$n) -Type DWord }
        else { Set-ItemProperty -Path $inetPath -Name $n -Value ([string]$orig.$n) -Type String }
    }
    Remove-Item -LiteralPath $origFile -ErrorAction SilentlyContinue
}
#endregion

#region hosts
# '# IR-TEST' 표시가 있는 줄만 지운다(나머지 줄은 그대로)
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$lines = Get-Content -LiteralPath $hostsPath
if ($lines -match '# IR-TEST') {
    Set-Content -LiteralPath $hostsPath -Value ($lines | Where-Object { $_ -notmatch '# IR-TEST' }) -Encoding ASCII
}
#endregion

#region powershell_history
$psrl = Join-Path $env:APPDATA 'Microsoft\Windows\PowerShell\PSReadLine'
Remove-Item -LiteralPath (Join-Path $psrl 'IRTest Host_history.txt') -ErrorAction SilentlyContinue
$hist = Join-Path $psrl 'ConsoleHost_history.txt'
if ((Test-Path -LiteralPath $hist) -and (Select-String -LiteralPath $hist -Pattern 'IR-TEST-HISTORY' -SimpleMatch -Quiet)) {
    Set-Content -LiteralPath $hist -Value (Get-Content -LiteralPath $hist -Encoding UTF8 | Where-Object { $_ -notmatch 'IR-TEST-HISTORY' }) -Encoding UTF8
}
#endregion
