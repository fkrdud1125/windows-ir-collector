# SkyLogis Windows VM 인수 검증

## 현재 검증 상태

2026-12-07 KST: macOS ARM64 / PowerShell 7.4.6에서 정적 구문 및 무해한 모의 회귀 검증을 수행했다. **Windows 10 19045 / Server 2022 20348 / Windows 11 22631·26100에서 실제 수집은 수행하지 않았다.** 아래는 실행해야 할 절차와 합격 기준이며 합격 결과가 아니다. 외부 도구 실행/라이브 증거는 macOS 시험에 포함하지 않았다.

## 공통 준비

1. 정상 상태의 격리된 시험 VM을 사용한다. PC는 SKY-PC01(19045), DC는 AD DS/DNS가 구성된 SKY-DC01(20348)이어야 한다. 빌드/역할/시간/타임존/VMware Tools 버전을 기록한다.
2. 필요하면 먼저 메모리 포함 VMware 스냅샷과 디스크 체인을 별도 보존하고 호스트에서 해시한다. 수집 결과의 ExternalVerified=false를 임의로 true로 수정하지 않는다.
3. 수집기 읽기 전용 공유와 결과 쓰기 공유를 분리한다. 결과 경로에 한글/공백을 포함하고 호스트 여유 공간과 대용량 파일 지원을 확인한다. 관리자 창에서 UNC를 직접 확인한다. 도구는 호스트에서 사전 준비·해시 검증한다.
4. 원본 경로가 불명확한 메일/덤프/리디렉션 폴더는 실제 위치를 확인하여 설정한다. 확인하지 못하면 빈 값/누락을 유지한다.
5. `Test-Static.ps1`, `Test-Core.ps1`을 **Windows PowerShell 5.1**에서도 실행한다. 쓰기 가능한 시험용 수집기 사본에서만 Test-Core를 실행한다(tests/.work 사용). 실제 수집은 읽기 전용 사본으로 실행한다.
6. PC/Finance의 시험 자료는 운영 증거와 분리된 정상 문서·일반 텍스트만 사용한다. `.SKYLOCK`은 무해한 텍스트의 이름으로만 만들고 암호화/랜섬웨어/공격은 실행하지 않는다. 필요하다면 기존 tests/에만 작성된 시험 생성 스크립트를 검토한 후 사용한다. 이번 추가 회귀 스크립트 자체는 운영 사용자 폴더를 변경하지 않는다.

## 업무 PC: Windows 10 22H2

```powershell
& "$repo\Invoke-IRCollect.ps1" -Profile PC -CaseId 'LAB-PC-001' -Operator 'tester' -OutputPath $out
```

| 확인 | 합격 기준 |
| --- | --- |
| 사전 점검/출력 | Desktop 5.1 x64·관리자·ProductType=1 확인. 결과는 지정 공유에만 생성. 읽기 전용 수집기에서 정상 시작 |
| 휘발성 | 기존 11개 CSV 열/순서 유지. SMB 0건은 EMPTY 허용, 권한/조회 오류는 별도 기록. netstat.txt/tasklist.txt/get_process.txt 생성 |
| 이벤트 | Security/System/Application/Sysmon/두 PowerShell 및 기존 채널을 전체 EVTX로 확보. Get-WinEvent -Path로 읽을 수 있음. 빈 export는 파일/EMPTY 기록으로 확인 |
| NTFS | 승인 RawCopy가 C:의 MFT/LogFile/USN J·Max/SDS를 직접 UNC에 확보. 각 실패 사유 확인. 결과 볼륨은 대상에서 제외 |
| 레지스트리 | 시스템 5개 하이브 및 실제 로컬/도메인 사용자 NTUSER/UsrClass와 존재하는 로그 확보. 잠금/RegSave 대체는 로그에서 구별 |
| 활동 | Prefetch/Amcache/SRUM/LNK/JumpList/브라우저/휴지통/MOTW가 존재 여부에 맞는 상태. PCA는 폴더 존재 기준 |
| 시나리오 | Thunderbird mbox/Maildir/profile 설정, 지정 피싱 ZIP/추출 Temp/결산의 무해한 파일이 설정 범위 내 복사됨. 다른 Temp 파일은 복사하지 않음 |
| MOTW | 시험 파일의 Zone.Identifier 원문이 _motw의 별도 파일에 있음. ADS 없는 파일은 ABSENT, 거부는 FAILED |
| 보고/무결성 | 사건/담당자/OS/시간/프로파일 정확. 메모리 계획 제외는 UNSUPPORTED, VMware 미검증 false 유지. 필수 누락 표시. 호스트 Verify-Evidence 통과 |

Thunderbird 실제 저장소를 앱에서 확인하고 profiles.ini와 prefs.js를 대조한다. IMAP 원격 본문이 동기화되지 않았다면 전체 메일 확보로 판정하지 않는다. 리디렉션된 프로필과 표준 외부 위치는 별도 Target 설정 후 시험한다.

## DC: Windows Server 2022

```powershell
& "$repo\Invoke-IRCollect.ps1" -Profile DC -CaseId 'LAB-DC-001' -Operator 'tester' -OutputPath $out
```

PC 공통 항목 외에 다음을 확인한다.

| 확인 | 합격 기준 |
| --- | --- |
| 실제 DC 역할 | ProductType=2, DomainRole=4/5, NTDS 존재. 멤버 서버는 DC로 통과하지 않음 |
| 이벤트 | Directory Service 전체 EVTX, DNS 서비스 존재 시 DNS Server, DFSR 존재 시 DFS Replication. 서비스 없음은 UNSUPPORTED 후 계속 |
| SMB/사용자 | 세션/공유/열린 파일이 정상 조회됨. 도메인 사용자 SID/실제 프로필 경로를 확인, 기본 C:\Users 밖의 등록 프로필도 포함 |
| hMailServer | 문서의 Logs 및 운영 확인한 Data의 무해한 메일 원문을 사본/메타데이터/해시로 확보 |
| Finance | Get-SmbShare Finance의 실제 로컬 Path 아래 정상 시험 xlsx 및 무해한 피해 표식 파일만 비교. 원본 내용 변경 없음 |
| 미지원 자료 | Prefetch 미생성/브라우저 미설치/PCA 미존재가 전체 중단을 일으키지 않음 |
| 메모리/해시 | WinPmem 실행 없음, 미검증 외부 계획 기록, Directory Service/시나리오 필수 누락을 확인하고 호스트 독립 검증 통과 |

## 예외 및 저장 매체 검증

격리 시험 사본/공유만 사용한다. 정상 증거를 변조하거나 시스템 정책을 바꾸지 않는다.

| 조건 | 기대 결과 |
| --- | --- |
| 일반 사용자 / x86 / pwsh | 수집 전 Stop, 결과 폴더 없음(출력 점검 임시 probe는 정리) |
| -Profile Typo | ValidateSet 오류, 수집 시작 안 함 |
| PC에 DC / DC에 PC | 실제 역할 불일치 Stop |
| 공유 해제/없는 경로/읽기 전용 | 명확한 Stop, 시스템 디스크 폴백 없음 |
| 출력=수집기 폴더 | Stop, 읽기 전용 코드 영역에 결과 없음 |
| PC/DC에 C:\결과 또는 로컬 드라이브 | 외부 네트워크 매체 필요 오류 |
| 관리자에게 안 보이는 매핑 | Stop. 관리자 창에서 보이는 UNC로 재시도 |
| 알려진 여유 공간 < MinimumFreeBytes | Stop. 공유 여유 공간을 줄이는 대신 시험용 설정에서 최소치를 실제보다 높여 안전하게 검증 |
| 여유 공간 조회 불가(HGFS) | 경고 후 비메모리 계속. 호스트에서 실제 용량 직접 확인 |
| RawCopy 없음/해시 불일치 | 실행 거부/경고, 관련 항목 실패, 다른 항목 계속. 시험용 도구 사본만 사용 |
| 채널 없음/비활성 | ABSENT 또는 명확한 사유 기록, 나머지 EVTX 계속. 운영 감사 정책을 변경하지 말고 모의/정상 미존재 채널로 시험 |
| 원본 폴더/파일 없음 | ABSENT/EMPTY 또는 미설정 UNSUPPORTED. 접근 거부는 FAILED/PARTIAL과 AccessDenied |
| 파일 잠김 | 21/22 기존 RawCopy/RegSave 예외 경로 확인. 23은 상한 보장을 위해 RawCopy 우회 없이 실패 기록 |
| 파일 수/깊이/용량 상한 | 한도 내 확보, 초과/탐색 생략 명시, PARTIAL/FAILED 표시 |
| junction/symlink | 시나리오 탐색 시 제외/오류, 출력 재분석 지점은 해시 최종화 거부 |
| 중복/동시 실행 | 같은 사건·호스트·초 경로를 재사용하지 않고 중단, 기존 파일 변경 없음 |
| 일부 항목 예외 | 실패 로그 후 다음 항목/모듈 실행, 필수 누락 표시 |
| 결과 해시 검증 | 정상 사본 PASS. 별도 시험 복제본에서 파일 한 바이트 변경/추가/삭제 시 verifier 실패 |
| 대용량/UNC 외부 도구 | 4 GiB 초과 무해한 파일과 실제 USN 논리 크기를 직접 출력할 수 있음. FAT32/용량/공유 제한 실패를 성공으로 간주하지 않음 |
| 수집기 디렉터리 읽기 전용 | 전체 실행 완료. 출력 runtime 정리됨, 코드 폴더에 도구 임시파일 없음 |

RawCopy 실행 직후 원래 파일명과 정규화된 결과명, USN/SDS ADS 추출 잔여 파일 및 acquisition 기록을 점검한다. 모의 검증만으로 UNC 직접 쓰기와 sparse journal 크기를 보증하지 않는다. 호스트의 manifest 검증 후 공유를 해제한다. 최종 결과와 manifest 별도 해시를 인수 기록에 보존하며 분석은 복제본으로 수행한다.

Windows 11 회귀는 22631/26100 VM에서도 같은 Default/PC 절차를 수행한다. Default WinPmem 검증은 별도 승인된 시험 환경에서만 수행하며 이번 프로젝트 인수 조건과 분리한다.
