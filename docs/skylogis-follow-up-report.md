# 6193b21 후속 검토·보완 결과

기준 커밋: `6193b21`. 버전: `1.1.1-skylogis`. 검증일: 2026-12-07 KST. 변경 범위는 windows-ir-collector 내부로 한정했다. 기존 수집 모듈·공통 PC/DC 구조·CSV 열·인코딩 규칙을 유지했으며 침해 분석/판정 기능은 추가하지 않았다.

## 반영한 변경

| 파일 | 변경 이유와 결과 |
| --- | --- |
| `modules/80_Report.ps1` | 원본/볼륨별 기존 필수 항목 + 실제 사본/acquisition에 연결된 File/Scenario 조건 판정. 특정 첨부·메일 저장소·피해 파일·MOTW의 누락을 다른 파일 성공으로 가리지 않음. 전체 상태 산출 |
| `modules/23_ScenarioArtifacts.ps1` | 시도한 Target/사용자/원본 루트 관계를 실행 컨텍스트에 보존. 기존 scenario_files.csv 변경 없음 |
| `lib/Common.psm1` | EvidenceConditions 추가 병합, 상태/시나리오 원본 컨텍스트, 버전 갱신 |
| `modules/00_Case.ps1` | 상태/종료 코드·무결성 별도 검증 필요 표시를 system.json에 추가. 기존 필드는 유지 |
| `Invoke-IRCollect.ps1` | COMPLETE/0, PARTIAL/2, FAILED/1 콘솔 표시와 실제 프로세스 종료. 최종화 실패는 콘솔/코드로만 알려 해시 이후 파일 변경 방지 |
| `config/collect*.json` | 공통 Amcache/주 사용자 하이브/휘발성 TXT, PC의 지정 Prefetch/첨부/MOTW/메일/피해 조건, DC의 선택 Prefetch/메일/Finance/ZIP 조건. 의미 없던 Target.Required 대신 명시적 조건 사용 |
| `tests/Test-Core.ps1`, `Test-RequiredEvidence.ps1`, `Test-RunStatus.ps1` | 실제 무해한 파일·CSV와 모의 OS/프로세스로 누락·원본 혼동·종료 코드·해시 실패를 회귀 검증 |
| 문서/README | 필수 조건 명세, 읽기 전용 경로 확인, 실제 Windows/VMware 인수 절차 및 미수행 표시 |

정책 상세와 설정 예시는 [필수 증거 명세](required-evidence.md)에 있다. JSON/summary는 해시 **직전** 수집 상태이며 해시 완료 후 수정하지 않는다. 최종화 실패는 OverallStatus=FAILED/1과 manifest 실패/미생성으로 확인한다. 무결성 verifier가 PASS여도 필수 누락으로 PARTIAL일 수 있다.

## 이번에 실제 수행한 검증

macOS ARM64 / 임시 PowerShell 7.4.6에서 수행했다. 임시 런타임·개발 도구·fixture는 tests 아래에만 두고 검증 후 제거했다. 수집기 실행 의존성을 추가하지 않았다.

| 검증 | 실제 결과 | 적용 한계 |
| --- | --- | --- |
| Test-Core | 51개 회귀 assertion PASS | 실제 복사/로그/해시/봉인/독립 검증 사용. Windows 메타데이터·원본 검사는 모의 |
| Test-RequiredEvidence | 39개 assertion PASS | 첨부 누락, 사용자/볼륨 분리, 사본·MOTW 연결, 주 하이브/LOG1/RegSave, 메일 본문 컨테이너와 인덱스 구분, 전체 상태/설정 오류 |
| Test-RunStatus | 23개 assertion PASS | 실제 메인/최종 보고서를 별도 프로세스에서 실행. 수집/사전 점검은 stub. 정상 0, 누락/모듈 실패 2, 증거 없음/사전 실패/실제 잠금 파일 해시 오류 1. 해시한 다른 파일이 이후 변경되지 않음 |
| Test-Static | 27개 PowerShell 파일 구문·JSON·BOM/CRLF 검사 PASS | PS7 파서이며 실제 Windows PS5.1 실행 결과가 아님 |
| PSScriptAnalyzer 1.23.0 | PS5.1 syntax/command 호환성 대리 카탈로그 0건, 변경한 PS 파일 기본 Warning/Error 0건 | 번들 Windows 17763 Desktop 5.1 카탈로그. 19045/20348 API/권한/외부 도구 검증을 대신하지 않음 |
| 증거 독립 검증 | 정상 fixture manifest PASS, 변경/추가/봉인 후 기록/재최종화 거부 검증 | 시험 사본에 한정. 실제 증거 원본 동일성/VMware 획득 완료를 뜻하지 않음 |

**Windows 10 22H2·Server 2022의 실제 수집, Windows PowerShell 5.1 실행, VMware HGFS, RawCopy 실행, 실제 EVTX/ADS/USN/긴 경로/공간 부족 시험은 수행하지 않았다.** 인수 절차에 PASS로 표시하지 않았다.

## VM에서 운영자가 확인할 사항

1. [경로 확인](vm-path-checks.md): hMail 서비스/실제 INI의 DataFolder, 덤프 생성 당시 작업 디렉터리와 staging 폴더, 사용자별 ProfileList/Downloads/Documents/Temp/AppData 및 Thunderbird 외부 프로필/메일 저장소를 읽기 전용으로 확인한다.
2. `29ddea1` 검증 시점에는 두 미확정 DC Path가 빈 값이었다. 프로젝트 문서는 hMail 로그 경로와 상대 `dump.zip` 예시만 제공한다. 추정 운영 경로를 입력하지 않았다. 확인 후 준비용 설정 사본에 실제 한정 로컬 경로를 반영한다.
3. [acceptance.md](../tests/acceptance.md)의 V-01~10을 PC/DC 각각에서 실행한다. RawCopy **UNC exe 시작과 UNC 직접 출력**을 분리 확인하고 EVTX 읽기, ADS sidecar, 큰 USN, 긴 경로, 알려진/알 수 없는 공간을 시험한다. 정책/저널 크기를 바꾸거나 공격을 재실행하지 않는다.
4. 기본 조건은 발견한 사용자별로 적용된다. 피해 계정 범위/정확한 EML 이름/필요한 피해 파일 수가 확정되면 조건을 좁힌다. Inbox/EML 존재만으로 특정 피싱 원문 전체가 확보됐다고 주장하지 않는다. 미로그인 사용자 하이브와 Server Prefetch의 생성 이력도 확인한다.
5. 새 결과 폴더로 수집하고 콘솔 종료 코드·필수 결과·manifest FAILED 행/미생성·호스트 독립 검증을 함께 기록한다. 외부 VMware 메모리/디스크 획득은 별도이며 수집기는 계속 미검증으로 기록한다.


## 이후 사용자 VM 조회 결과 반영

사용자가 제공한 DC INI/폴더/.eml 조회 결과를 근거로 hmail_mailstore.Path를 `C:\Program Files (x86)\hMailServer\Data`로 설정했다. Logs는 같은 조회로 기존 경로를 재확인했다. Finance는 `C:\Finance`가 확인됐지만 기존 ShareName 기반 실행 시 조회를 유지한다. staging은 아직 해당 단계 미실행이라 빈 값이다. 사용자 폴더 값은 출력 잘림, 실제 폴더·Thunderbird 확인 미수행 때문에 추정하지 않았다. 상세 관측 범위는 [VM 경로 확인](vm-path-checks.md)에 기록했다.

이 반영은 설정·문서 변경이다. JSON 형식과 변경 범위를 검사했으며 수집 모듈은 수정하지 않았다. 위 113개 회귀 검증은 `29ddea1` 코드 검증 결과이고, 이 VM 출력만으로 실제 수집기 통합 시험이 통과했다고 주장하지 않는다.
