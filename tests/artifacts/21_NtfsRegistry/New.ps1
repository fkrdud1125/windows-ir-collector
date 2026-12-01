#Requires -Version 5.1
# VM 전용: 시험용 VM에서만 실행한다. 대상 PC·개인 PC에서 실행하지 않는다.
<#
    21_NtfsRegistry 시험용 흔적 생성 (관리자 PowerShell 64비트)
    정리는 같은 폴더의 Remove.ps1.
    확인할 때 쓰는 문자열 검색은 결과 파일을 UTF-16(유니코드)으로 읽어 찾는다. NTFS·레지스트리는 이름을 UTF-16으로 저장한다.
      예: [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes('<파일>')).Contains('ir21_marker_renamed.txt')
#>

#region volumes - $LogFile, $UsnJrnl:$J, $UsnJrnl:$Max, $MFT, $Secure:$SDS
# C:\IRTest21 폴더에 파일을 만들고 이름을 바꾼다. NTFS가 이 변경을 $LogFile·$UsnJrnl:$J·$MFT에 남긴다.
# 확인(결과 루트 기준):
#   1) volumes\C\LogFile.bin     앞 4바이트 'RSTR'
#   2) volumes\C\UsnJrnl_J.bin   안에 'ir21_marker.txt'와 'ir21_marker_renamed.txt'(이름 변경 전후 기록)
#   3) volumes\C\UsnJrnl_Max.bin 있음(저널 설정 정보, 수십 바이트 정도)
#   4) volumes\C\MFT.bin         앞 4바이트 'FILE', 안에 'ir21_marker_renamed.txt'
#   5) volumes\C\Secure_SDS.bin  있음(크기 0보다 큼)
#   6) collection_log: '$LogFile (C:)', '$UsnJrnl:$J (C:)', '$UsnJrnl:$Max (C:)', '$MFT (C:)', '$Secure:$SDS (C:)'
#      모두 SUCCESS, RecordCount 1
#   7) acquisition: OriginalName '$LogFile', '$Extend\$UsnJrnl:$J', '$Extend\$UsnJrnl:$Max', '$MFT', '$Secure:$SDS', Method RawCopy
$dir = 'C:\IRTest21'
[void][IO.Directory]::CreateDirectory($dir)
$marker = Join-Path $dir 'ir21_marker.txt'
$renamed = Join-Path $dir 'ir21_marker_renamed.txt'
if (Test-Path -LiteralPath $renamed) { Remove-Item -LiteralPath $renamed -Force }
[IO.File]::WriteAllText($marker, 'IR-TEST-21-NTFS')
Rename-Item -LiteralPath $marker -NewName 'ir21_marker_renamed.txt'
#endregion

#region hives - SYSTEM, SOFTWARE, SAM, SECURITY, DEFAULT
# 별도 흔적 없음.
# 확인: hives\SYSTEM, SOFTWARE, SAM, SECURITY, DEFAULT 앞 4바이트 'regf'. 원본에 있는 .LOG1/.LOG2도 같은 이름으로 있음.
#       collection_log: 'SYSTEM', 'SOFTWARE', 'SAM', 'SECURITY', 'DEFAULT' SUCCESS, RecordCount = 복사한 파일 수(보통 3)
#endregion

#region users - NTUSER.DAT, UsrClass.dat
# 현재 사용자(HKCU) 아래 시험용 키와 값을 만든다. 하이브 파일에는 늦게 반영될 수 있어
# 본체(NTUSER.DAT)와 .LOG1/.LOG2를 합쳐서 찾는다.
# 확인: users\<사용자명>_<RID>\NTUSER.DAT 앞 4바이트 'regf'
#       NTUSER.DAT·ntuser.dat.LOG1·ntuser.dat.LOG2 중 하나에 'IRTest21'(키 이름)
#       collection_log: 'NTUSER.DAT (<사용자명>_<RID>)', 'UsrClass.dat (<사용자명>_<RID>)' SUCCESS
$key = 'HKCU:\Software\IRTest21'
if (-not (Test-Path -LiteralPath $key)) { [void](New-Item -Path $key -Force) }
Set-ItemProperty -LiteralPath $key -Name 'Marker' -Value 'IR-TEST-21-NTUSER'
#endregion
