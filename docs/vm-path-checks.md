# VM에서 확인할 증거 경로

프로젝트 문서 재확인 및 이후 사용자가 제공한 VM 조회 결과를 구분해 기록한다. 아래 명령은 **운영자가 Windows VM에서 수행할 읽기 전용 확인 절차이며 에이전트가 VM에서 실행한 결과가 아니다.** 확인 결과와 수정한 설정의 해시는 사건 인수 기록에 남긴다. 최종화된 수집 결과 안의 설정/보고서를 수정하지 않는다.

## 프로젝트 문서에서 확정한 범위

근거는 프로젝트 `skylogis-docs`의 다음 문서이다. 해당 문서는 수정하지 않았다.

| 근거 | 확인된 내용 | 확정되지 않은 내용 |
| --- | --- | --- |
| `01-infra/onprem-servers-dc-db-api.md` §1.4 | hMail 로그 `C:\Program Files (x86)\hMailServer\Logs` | 서비스가 실제 사용하는 DataFolder 및 INI 위치 |
| `00-ssot/decision-log.md` D-38, D-40 / `02-attack/stage5-exfil-skylock.md` A5-04 | Finance 공유와 `모기업_결산_202612.xlsx`, DC에서 `dump.zip` 전송 예시 | `dump.zip`은 상대 경로이며 실제 작업 디렉터리·스테이징 절대 경로는 없음 |
| `02-attack/stage2-phishing-winrar.md` / `01-infra/onprem-workstation-sky-pc01.md` | Thunderbird, `2025년 12월 결산 제출 패키지.zip`, WinRAR Temp/marker, Documents\결산 후보 | VM의 실제 사용자 프로필·리디렉션·메일 저장소 경로 |

문서만으로 확정하지 못했던 hMail 저장소는 아래 사용자 VM 조회 결과로 확인하여 설정에 반영했다. `exfil_staging.Path`는 시나리오 미실행으로 **빈 값 유지**다. 빈 경로는 UNSUPPORTED이고 대응하는 필수 조건은 MISSING이다. 이는 아직 실행하지 않은 단계의 증거가 확보되었다는 뜻이 아니다.

## 사용자가 제공한 VM 조회 결과

에이전트의 직접 실행이나 수집기 인수 시험 결과가 아닌, 사용자가 채팅에 제공한 조회 출력이다.

| 항목 | 확인된 값/범위 | 반영 |
| --- | --- | --- |
| DC hMail 서비스 | Running, `C:\Program Files (x86)\hMailServer\Bin\hMailServer.exe` RunAsService | 설치·실행 경로 관측 기록 |
| DC hMail INI | INI 파일 열거 결과와 DataFolder/LogFolder 값 제공. INI의 전체 경로 문자열은 첨부 출력에 없음 | INI 절대 경로는 별도 확정하지 않음 |
| DC DataFolder | `C:\Program Files (x86)\hMailServer\Data`, 폴더 조회 및 `skylogis.co\kang.hw` 하위 479바이트 .eml 조회 성공 | hmail_mailstore.Path 반영. 특정 피싱 메일/본문 분석 결과로 간주하지 않음 |
| DC LogFolder | `C:\Program Files (x86)\hMailServer\Logs`, 폴더 조회 성공 | 기존 Path 유지, 근거 갱신 |
| DC Finance | Get-SmbShare 결과 `C:\Finance`, 폴더 조회 성공 | ShareName=Finance 및 실행 시 로컬 Path 조회 유지. 빈 Target.Path는 Share 대상의 정상 설정 |
| DC 사용자 프로필 | `C:\Users\Administrator`, `C:\Users\svc_backup`, Loaded=True | 프로필 조회 관측값만 기록. 필수 사용자 범위 자동 축소 없음 |
| PC 사용자 프로필 | `C:\Users\Administrator`, `C:\Users\EMP-014` Loaded=True; `C:\Users\localadmin` Loaded=False | 동일. localadmin HKU 조회 출력 없음은 미로드 상태와 구분 |
| 사용자 폴더/Thunderbird | Shell Folders/TEMP 출력은 대부분 `...`로 잘림. 실제 폴더 조회와 Thunderbird 8/9 단계 미수행 | 리디렉션 없음으로 단정하지 않고 PC Target 경로 유지 |
| 덤프 ZIP | 관련 단계 아직 미실행, Sysmon 경로 기록 없음 | staging 절대 경로 추정 없음 |

서비스 프로필(NetworkService/LocalService/systemprofile)의 값은 피해 사용자 폴더의 근거로 사용하지 않는다. 이후 사용자 폴더 조회는 일반 사용자 프로필을 대상으로 전체 문자열을 출력하고, 미로드 하이브는 새로 로드하지 않는다.

## DC: hMailServer DataFolder

1. 관리자 Windows PowerShell 5.1에서 서비스의 실제 실행 경로를 조회한다. 서비스가 없으면 해당 사실을 기록하며 설치 경로를 추측하지 않는다.

```powershell
Get-CimInstance Win32_Service -Filter "Name='hMailServer'" |
    Select-Object Name,State,PathName
```

2. 확인한 실행 파일 폴더/설치 자료에서 **실제로 사용하는** `hMailServer.INI`를 확인한다. Bin 아래 파일은 확인 후보이며 운영 경로로 단정하지 않는다. 여러 INI가 있으면 서비스 버전·배포 기록과 대조한다. INI가 없거나 모호하면 설정은 비워 둔다.
3. 아래 `$ini`를 확인된 파일로 지정한다. 전체 INI에는 DB 자격증명이 있을 수 있으므로 `[Directories]`의 필요한 키만 표시한다. INI를 실행하지 않는다.

```powershell
$ini = '<확인한 hMailServer.INI의 전체 경로>'
$section = ''
Get-Content -LiteralPath $ini | ForEach-Object {
    $line = $_.Trim()
    if ($line -match '^\[([^\]]+)\]$') { $section = $Matches[1] }
    elseif ($section -eq 'Directories' -and $line -match '^(DataFolder|LogFolder)\s*=\s*(.*)$') {
        [pscustomobject]@{Key=$Matches[1];Value=$Matches[2]}
    }
}
```

4. DataFolder의 실제 존재/로컬 절대 경로/접근 권한을 `Get-Item -LiteralPath '<확인값>'`로 확인한다. 한정된 도메인·메일박스 하위 폴더에서 `.eml`이 있는지도 확인하고 `hmail_mailstore.Path`에 그 검증된 로컬 폴더를 입력한다. 서비스 설정·계정·로그 수준은 변경하지 않는다. 전 볼륨 재귀 검색이나 메일 앱 실행은 필요하지 않다.

hMailServer 소스의 [INI 설정 구현](https://github.com/hmailserver/hmailserver/blob/master/hmailserver/source/Server/Common/Application/IniFileSettings.cpp)은 `[Directories]`의 `DataFolder`를 읽는다. 이 근거는 **VM의 실제 설치 경로를 보증하지 않는다.** 확인한 VM 버전/INI와 대조해야 한다.

## DC: exfil_staging 및 Finance

- 프로젝트 실행 기록의 A5 덤프/압축 명령과 작업 디렉터리를 먼저 확인한다. 이미 확보한 Sysmon 이벤트의 CommandLine/CurrentDirectory, PowerShell 기록, 실습자의 실행 기록을 **분석 사본에서** 대조할 수 있다. 수집기에 이를 해석하는 기능을 추가하지 않았다.
- 문서의 상대 이름 `dump.zip`만으로 `C:\Temp`, Downloads 또는 서비스 폴더를 설정하지 않는다. 재현을 위해 덤프·압축·전송 명령을 다시 실행하지 않는다.
- 실습 기록으로 후보가 좁혀졌을 때 그 폴더만 읽는다. `<확인한 한정 폴더>`를 실제 값으로 바꾼다.

```powershell
Get-ChildItem -LiteralPath '<확인한 한정 폴더>' -File -Filter '*.zip' |
    Select-Object FullName,Length,CreationTimeUtc,LastWriteTimeUtc
Get-SmbShare -Name Finance | Select-Object Name,Path
```

확정한 로컬 스테이징 폴더만 `exfil_staging.Path`에 입력한다. ZIP이 이미 삭제됐거나 절대 경로를 확인할 수 없으면 빈 설정/누락을 보존하고 별도 디스크 증거에서 보완한다. Finance는 DC의 실제 로컬 공유 Path를 모듈이 조회하며 UNC를 원본 Path로 입력하지 않는다.

## PC/DC: 사용자 프로필과 폴더 리디렉션

관리자 자신의 `$env:USERPROFILE`, `$env:APPDATA`, `$env:TEMP`는 피해 사용자 경로가 아니다. 먼저 실제 SID/프로필을 확인한다.

```powershell
Get-ChildItem -LiteralPath 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' |
    ForEach-Object {
        $v = Get-ItemProperty -LiteralPath $_.PSPath
        [pscustomobject]@{SID=$_.PSChildName;ProfileImagePath=$v.ProfileImagePath}
    }
```

확인한 사용자 SID의 하이브가 **이미 로드돼 있을 때만** 다음을 읽는다. 확인을 위해 로그온시키거나 `reg load`로 하이브를 새로 로드하지 않는다. 로드되지 않았으면 먼저 확보한 하이브 사본의 오프라인 분석 또는 기존 운영 기록으로 확인한다.

```powershell
$sid = '<확인한 사용자 SID>'
$shell = 'Registry::HKEY_USERS\'+$sid+'\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
# REG_EXPAND_SZ는 관리자 환경으로 확장하지 않고 원문을 읽는다.
foreach ($path in @($shell,('Registry::HKEY_USERS\'+$sid+'\Environment'),('Registry::HKEY_USERS\'+$sid+'\Volatile Environment'))) {
    if (Test-Path -LiteralPath $path) {
        $key = Get-Item -LiteralPath $path
        try {
            foreach ($name in @('Personal','{374DE290-123F-4565-9164-39C4925E467B}','AppData','Local AppData','TEMP','TMP','USERPROFILE','APPDATA','LOCALAPPDATA') | Select-Object -Unique) {
                [pscustomobject]@{Key=$path;Name=$name;RawValue=$key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)}
            }
        } finally { $key.Close() }
    }
}
# Personal=Documents, GUID=Downloads. 값에 환경 변수/UNC/OneDrive가 있는지 확인한다.
```

`%USERPROFILE%` 등은 해당 SID의 실제 프로필 기준으로 해석한다. 관리자 프로세스의 `ExpandEnvironmentVariables`로 다른 사용자의 값을 일괄 치환하지 않는다. 값이 없으면 프로필 아래 기본 경로는 **후보**로만 확인한다. Documents 리디렉션이 확인되면 그 아래 `결산` 위치도 확인한다. Temp는 사용자/세션마다 다를 수 있으므로 실제 실행 당시 환경과 현재 값을 구분한다.

## PC: Thunderbird의 프로필과 메일 별도 위치

1. 위에서 확인한 **그 사용자**의 실제 Roaming AppData 아래 `Thunderbird\profiles.ini`를 읽는다. 자동으로 Thunderbird를 시작하지 않는다.

```powershell
Get-Content -LiteralPath '<사용자 실제 AppData>\Thunderbird\profiles.ini'
```

2. 각 프로필의 `IsRelative`, `Path`를 대조한다. 상대 경로는 Thunderbird 설정 루트 기준, 절대 경로는 그 경로의 존재를 확인한다. 프로필 폴더의 `prefs.js`에서는 메일 디렉터리 설정 문자열만 읽는다. JS로 실행하지 않는다.

```powershell
Select-String -LiteralPath '<확인한 프로필>\prefs.js' `
    -Pattern 'mail\.server\.server\d+\.directory(-rel)?"'
```

3. Mail/ImapMail 또는 별도 mail directory의 실제 mbox/Maildir 파일을 확인한다. `.msf`/`profiles.ini`만 있어서는 메일 본문 확보 조건을 만족하지 않는다. IMAP 본문이 로컬에 내려오지 않았으면 수집기로 원격 전체 메일을 확보했다고 할 수 없다. 이 확인을 위해 온라인 동기화를 새로 실행하지 않는다.

Mozilla의 [프로필 문서](https://support.mozilla.org/en-US/kb/profiles-where-thunderbird-stores-user-data)와 [계정 Local Directory 문서](https://support.mozilla.org/en-US/kb/dangerous-directories-Thunderbird-account-settings)를 참고하되 VM의 profiles.ini/prefs.js를 근거로 한다.

## 확인 결과를 설정에 적용

- 동일 프로필 아래의 실제 상대 경로이면 기존 User Target.Path를 수정한다. 사용자마다 다르면 기존 대상과 충돌하지 않는 Name으로 검증된 **로컬** Machine Target을 추가하고, 새 Target을 참조하는 EvidenceConditions도 추가한다. Machine Subject는 `machine`이다.
- 외부 Thunderbird 루트를 새 Target으로 잡았다면 `received_mail_store`의 기본 `Profiles\...` 패턴이 그 새 루트와 맞지 않을 수 있다. 그 루트 기준 `Mail\...` 또는 **확인한 정확한 EML 이름**으로 조건을 설정한다. Target만 추가하면 기존 필수 조건의 원본 범위는 바뀌지 않는다.
- `Subjects`는 scenario의 출력 폴더 라벨(`Get-IRTargetUser`의 FolderName)이다. 계정 표시 이름을 추정해 넣지 않는다. 프로젝트 피해 사용자만 대상으로 판정하려면 실제 라벨을 확인하여 조건에 명시한다. 수집 범위와 필수 판정 범위는 별도이다.
- UNC 원본, junction/symlink, 드라이브 루트 및 수집기/결과와 겹치는 원본은 기존 모듈 23에서 거부한다. 리디렉션 목적지가 이 경우에 해당하면 이 수집기의 로컬 시나리오 대상이라고 속여 설정하지 말고, 별도 승인된 원본 서버/디스크 획득 절차로 확보한다.
- 설정은 호스트의 준비용 수집기 사본에서 변경하고 읽기 전용 실행 공유에 배포한다. 확정된 경로·근거·대상 사용자·시각을 기록한다. 확인되지 않은 값은 비워 두고 MISSING을 유지한다.
