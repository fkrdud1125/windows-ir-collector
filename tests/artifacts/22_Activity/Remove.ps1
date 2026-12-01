#Requires -Version 5.1
<#
    tests\artifacts\22_Activity\Remove.ps1  (VM 전용, 관리자 64비트 PowerShell)
    New.ps1이 만든 22번 시험용 흔적을 지운다(IRTEST로 시작하는 것만).
#>
[CmdletBinding()]
param()

$testDir = 'C:\IRTest\22_Activity'

# 1. prefetch
Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'Prefetch') -Filter 'IRTEST_PF.EXE-*.pf' -File -ErrorAction SilentlyContinue |
    Remove-Item -Force -ErrorAction SilentlyContinue

# 2. lnk
Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Recent')) 'IRTEST_lnk.lnk') -Force -ErrorAction SilentlyContinue

# 3. recycle_bin: $I 파일에 적힌 원래 경로가 C:\IRTest\22_Activity\IRTEST로 시작하는 항목만 $I·$R 쌍으로 지운다.
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$rb = Join-Path 'C:\$Recycle.Bin' $sid
Get-ChildItem -LiteralPath $rb -Filter '$I*' -Force -ErrorAction SilentlyContinue | ForEach-Object {
    $text = [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($_.FullName))
    if ($text -like ('*' + $testDir + '\IRTEST*')) {
        $rName = '$R' + $_.Name.Substring(2)
        Remove-Item -LiteralPath (Join-Path $rb $rName) -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
    }
}

# 4. zone_identifier
Remove-Item -LiteralPath (Join-Path $env:USERPROFILE 'Downloads\IRTEST_zone.txt') -Force -ErrorAction SilentlyContinue

if (Test-Path -LiteralPath $testDir) { Remove-Item -LiteralPath $testDir -Recurse -Force }
Write-Output '22_Activity 시험 흔적 정리 완료 (브라우저 방문 기록 등 손으로 만든 흔적은 VM 스냅샷으로 되돌리기)'
