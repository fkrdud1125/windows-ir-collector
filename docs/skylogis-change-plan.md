# SkyLogis 변경 계획 및 근거 (2026-12-07 KST)

## 분석 기준

- 작업 시작: main / af6dede, 작업 트리 깨끗함. 원격 origin은 요청서의 protruser가 아닌 fkrdud1125 포크. 자동 pull/merge/commit/push 하지 않음.
- 로컬 skylogis-docs 38개 Markdown을 읽고 SSOT → infra → attack → DFIR → 나머지 문서 순으로 수집 관련 근거를 대조했다. 프로젝트 문서는 읽기 전용이며 모든 변경은 windows-ir-collector 내부에 한정한다.
- 메인에는 import만 있고 00_Case/80_Report/실행안내서/acceptance는 빈 파일이다. 기존 10/20/21/22/30 수집 및 CSV 계약을 재사용한다.
- 공통 설정에 Sysmon 누락, Profile 없음, 사전 점검은 22631/26100만 인지하고 RAM 기준 공간 확인을 항상 수행함. 사용자 ProfileList가 기본 사용자 디렉터리 밖에 있는 등록 프로필을 버림. File.Exists가 접근 거부를 미존재로 분류함. 휘발성 CSV 갱신은 File.Replace에 의존하여 HGFS에서 실패할 수 있음.

## 구현 순서 및 검증

1. 공통 설정 재귀 병합 + PC/DC 차이 설정, main 독립 자식 스코프 디스패치. 기존 CSV 스키마와 11개 휘발성 항목은 보존.
2. CIM ProductType/DomainRole/NTDS 기능으로 역할 확인, 관리자·AMD64·Desktop 5.1·저장 경로 생성/이동 시험. 프로젝트 출력은 UNC 또는 네트워크 드라이브만 허용하고 로컬 폴백 없음. 공간 미상은 경고, 비메모리 최소 여유 공간만 적용. 승인 도구 사전 검증은 실행 없이 수행하고 실패를 기록.
3. wevtutil gl/gli/epl 전체 EVTX 재사용. Sysmon 추가, DC Directory Service와 DNS/DFSR 서비스 존재 조건 채널. 실패별 ABSENT/UNSUPPORTED/FAILED 기록하고 다음 항목 진행. 감사 정책 변경 없음.
4. 23_ScenarioArtifacts: 기존 Copy-IRFile 재사용, 설정 루트·패턴·파일 수·탐색 수·깊이·용량 상한, 재분석 지점 거부, 사용자별 프로필, MOTW 별도 파일, 원본 메타데이터와 사본 SHA-256 manifest.
5. 사건 정보/보고서 작성, 메모리 외부 VMware 계획은 Completed=false/확인 안 됨. 보고서와 로그를 모두 확정하고 evidence_hashes.csv를 마지막으로 생성. 자체 해시 제외, 실패 행 기록, 이후 해시 대상 파일 수정 금지.
6. 변경 전에 기존 JSON/CSV 계약 회귀 검증을 준비하고 PS AST 구문 검사, 모의 파일 수집/해시/프로필/모듈 충돌 테스트. macOS 검사와 Windows 5.1 실제 VM 수집은 구분. 신규 테스트 흔적은 tests 아래에만 생성.

## 근거와 경로 결정

| 요구 | 로컬 skylogis-docs 근거 | 적용 |
| --- | --- | --- |
| Windows 10 PC / Server 2022 DC | 00-ssot/hosts-and-network.md §2 | 공통 코드 + 역할 설정 |
| 피싱 첨부 이름 | 00-ssot/decision-log.md D-03, 02-attack/stage2-phishing-winrar.md | `2025년 12월 결산 제출 패키지.zip` 이름 보존 (시나리오 연도 차이를 임의 수정하지 않음) |
| 사용자 결산 | 01-infra/onprem-workstation-sky-pc01.md §5 | 각 실제 프로필의 Documents\결산, `.SKYLOCK`, README_SKYLOCK.txt |
| Thunderbird 원문 | 02-attack/stage2-phishing-winrar.md §5 | 표준 Roaming\Thunderbird를 후보로 명시, profiles.ini/mbox/Maildir 원형 보존; 실제 재지정 위치는 설정 필요 |
| Temp | stage2 §3/§5, memory-vol3-and-disk-eztools.md §2 | AppData\Local\Temp 내 Rar$DI* 하위와 skylogis_stage2_marker.txt, 전체 Temp 무제한 복사 금지 |
| hMailServer 로그 | 01-infra/onprem-servers-dc-db-api.md §1.4 | C:\Program Files (x86)\hMailServer\Logs |
| Finance | 00-ssot/decision-log.md D-38, stage4 §1 | DC Get-SmbShare Finance의 로컬 Path를 런타임 조회. 로컬 실제 경로 임의 고정 금지 |
| 휘발성 TXT | 03-dfir/triage-and-wazuh-logs.md E3 | netstat -ano, tasklist /v, Get-Process |
| 외부 메모리 | 같은 문서 E1/E2 | PC/DC에서 WinPmem 꺼짐, VMware 완료 여부 자동 확정 안 함 |
| 디스크/중앙/클라우드 로그 | 같은 문서 E5–E10 | 별도 획득 절차로 문서화, 본 수집기의 획득 완료 주장 없음 |

## 충돌 및 미확정 사항

- 기존 명세의 WinPmem 우선 실행을 PC/DC에서 VMware 별도 획득 정책으로 대체한다. Default 프로필은 기존 WinPmem 기능을 유지한다.
- SSOT D-33의 EMP-014 시나리오 사용자와 accounts-registry §4의 실제 주 사용 Administrator가 다름. 프로필 경로를 계정명으로 가정하지 않고 실제 등록 프로필 전부 수집한다.
- Thunderbird 실제 profile/mail 저장 위치, 리디렉션된 Documents/Downloads/Temp, hMailServer Data 경로, 덤프 ZIP/랜섬노트 추가 위치는 미확정. 후보와 설정 필요 항목을 구분하고 보고서에서 누락으로 표시한다.
- 승인 도구의 UNC/HGFS 직접 출력, 희소 USN 논리 크기, 대용량 파일, FAT32 호스트 backing filesystem 제한, 5.1/Server별 실제 기능은 VM 검증 전 미검증이다. 로컬 스테이징으로 우회하지 않는다.
- 참고 공식 API: [Get-CimInstance 5.1](https://learn.microsoft.com/en-us/powershell/module/cimcmdlets/get-ciminstance?view=powershell-5.1), [wevtutil](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/wevtutil). RawCopy 원형과 승인 해시는 변경하지 않는다.
