#Requires -Version 5.1
<#
    tests\artifacts\22_Activity\New.ps1  (VM 전용, 관리자 64비트 PowerShell)
    22번(FR-06) 시험용 흔적을 만든다. 정리는 같은 폴더의 Remove.ps1.
    시험 흔적 이름은 모두 'IRTEST'로 시작한다. 현재 로그인한 사용자 기준으로 만든다.

    자동으로 만드는 흔적: prefetch, lnk, recycle_bin($I/$R, 삭제한 폴더 포함), zone_identifier
    손으로 만들어야 하는 흔적(스크립트 끝에 안내 출력): browser, jumplist, pca, setupapi(USB)
#>
[CmdletBinding()]
param()

$testDir = 'C:\IRTest\22_Activity'
[void](New-Item -ItemType Directory -Path $testDir -Force)

# 1. prefetch: 이름이 고유한 실행 파일을 한 번 실행하면 약 10초 뒤 C:\Windows\Prefetch\IRTEST_PF.EXE-<해시>.pf가 생긴다.
$exe = Join-Path $testDir 'IRTEST_PF.EXE'
Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\cmd.exe') -Destination $exe -Force
Start-Process -FilePath $exe -ArgumentList '/c', 'exit' -WindowStyle Hidden -Wait
Write-Output 'prefetch: IRTEST_PF.EXE 실행함 (10초쯤 뒤 C:\Windows\Prefetch\IRTEST_PF.EXE-*.pf 생성)'

# 2. lnk: Recent 폴더에 바로가기를 만든다.
$recent = [Environment]::GetFolderPath('Recent')
$target = Join-Path $testDir 'IRTEST_lnk_target.txt'
Set-Content -LiteralPath $target -Value 'IRTEST lnk target' -Encoding UTF8
$shell = New-Object -ComObject WScript.Shell
$lnk = $shell.CreateShortcut((Join-Path $recent 'IRTEST_lnk.lnk'))
$lnk.TargetPath = $target
$lnk.Save()
Write-Output ('lnk: {0}\IRTEST_lnk.lnk 생성' -f $recent)

# 3. recycle_bin: 파일 하나와 폴더 하나(파일 2개 포함)를 휴지통으로 보낸다.
Add-Type -AssemblyName Microsoft.VisualBasic
$rbFile = Join-Path $testDir 'IRTEST_recycle.txt'
Set-Content -LiteralPath $rbFile -Value 'IRTEST recycle file' -Encoding UTF8
[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($rbFile, 'OnlyErrorDialogs', 'SendToRecycleBin')
$rbDir = Join-Path $testDir 'IRTEST_recycle_dir'
[void](New-Item -ItemType Directory -Path (Join-Path $rbDir 'sub') -Force)
Set-Content -LiteralPath (Join-Path $rbDir 'a.txt') -Value 'IRTEST a' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $rbDir 'sub\b.txt') -Value 'IRTEST b' -Encoding UTF8
[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($rbDir, 'OnlyErrorDialogs', 'SendToRecycleBin')
Write-Output 'recycle_bin: IRTEST_recycle.txt, IRTEST_recycle_dir\ 휴지통으로 보냄 ($R 확인은 collect.json RecycleBin.CollectRFiles=true로)'

# 4. zone_identifier: Downloads에 인터넷에서 받은 것처럼 표시한 파일(ZoneId=3)
$downloads = Join-Path $env:USERPROFILE 'Downloads'
$zoneFile = Join-Path $downloads 'IRTEST_zone.txt'
Set-Content -LiteralPath $zoneFile -Value 'IRTEST zone' -Encoding UTF8
Set-Content -LiteralPath $zoneFile -Stream 'Zone.Identifier' -Value "[ZoneTransfer]`r`nZoneId=3`r`nReferrerUrl=https://irtest.example/`r`nHostUrl=https://irtest.example/IRTEST_zone.txt"
Write-Output ('zone_identifier: {0} 생성 (ZoneId=3)' -f $zoneFile)

Write-Output ''
Write-Output '손으로 만들 흔적:'
Write-Output '  browser : Edge(또는 Chrome)에서 https://example.com 방문 후, 브라우저를 켜 둔 채로 수집(잠긴 DB → RawCopy 확인)'
Write-Output '  jumplist: 탐색기에서 C:\IRTest\22_Activity\IRTEST_lnk_target.txt를 메모장으로 열기'
Write-Output '  pca     : 탐색기에서 C:\IRTest\22_Activity\IRTEST_PF.EXE를 더블클릭'
Write-Output '  setupapi: VM에 USB 장치 연결(호스트 USB 연결 기능)'
