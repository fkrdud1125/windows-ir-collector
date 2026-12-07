# 필수 증거 조건과 전체 수집 상태

`RequiredEvidence`의 기존 문자열과 추가 `EvidenceConditions`를 함께 평가한다. 수집 파일을 실행하거나 메일/문서 내용의 악성 여부를 분석하지 않는다. 기존 collection_log/acquisition/scenario_files 및 데이터 CSV 열은 바꾸지 않았다.

## 판정 단위

- 기존 문자열: 로그의 원본 Source별로 분리하고 실제 출력 파일 존재를 확인한다. NTFS MFT/LogFile/USN/SDS는 원본 메타파일 경로로 대상을 찾아, 결과 이름이 비어 있는 실패 볼륨도 포함한다. System 이벤트와 SYSTEM 하이브는 대소문자를 구분한다. 정상 EMPTY 조회/EVTX도 실제 파일이 있어야 COLLECTED이다.
- File 조건: ItemId + LogItemPattern + SourcePattern으로 로그 원본을 정하고 acquisition의 원본/출력 연결과 실제 파일·최소 크기를 확인한다. 사용자별 주 하이브를 별도로 판정한다. LOG1만 확보한 결과는 주 하이브를 대신하지 못한다. RegSave와 같은 부분 확보는 REVIEW이다.
- Scenario 조건: 수집 시 기록한 Target/Subject/원본 루트와 manifest의 상대 출력 폴더·원본 파일 경로를 대조한다. 그 파일의 성공 acquisition 및 실제 사본이 있어야 한다. Filename/루트 상대 패턴/최소 개수/크기/MOTW 조건을 적용한다. 다른 사용자나 Target의 성공은 대신할 수 없다.

결과는 `COLLECTED`(조건 충족), `REVIEW`(조건 파일은 있으나 부분 확보/대상 오류 동반), `MISSING`(조건 미충족)이다. `Required=false`도 결과에는 나타나지만 정상 미존재로 전체 실패를 유발하지 않는다. 실제 접근/복사 오류인 FAILED/PARTIAL 로그는 선택 조건이어도 수집 오류로 남는다. 원본 대상 열거 자체가 실패하면 COLLECTED로 추정하지 않는다.

조건을 명시하지 않은 파일을 하나도 빠짐없이 확보했다고 보증하지 않는다. 기본 메일 조건은 **본문 저장 컨테이너/EML 존재**이며 특정 피싱 메일의 발신자/본문/첨부 일치나 IMAP 원격 메일 전체 확보를 판정하지 않는다. 특정 EML 이름/상대 경로가 확인되면 별도 조건을 추가한다. 피해 파일 패턴은 최소 1개 기준이며 필요한 파일이 여러 개 확정되면 개별 조건 또는 정확한 최소 개수를 설정한다.

## PC/DC 기본 정책과 근거

프로젝트 stage2, stage4/5, triage 문서의 요구를 반영했다. PC/DC OS 차이는 아래처럼 구분한다. 시나리오 이전의 깨끗한 VM에서는 해당 필수 증거 MISSING이 정상이다.

| 대상 | 공통 필수 | PC 추가 필수 | DC 추가 필수/선택 |
| --- | --- | --- | --- |
| 휘발성 | 기존 processes/TCP/UDP + netstat_txt/tasklist_txt/get_process_txt | 동일 | 동일 |
| 이벤트/NTFS/시스템 하이브 | 기존 필수 목록 유지, 원본/볼륨별 분리 | 동일 | Directory Service 추가. DNS/DFSR는 서비스 존재에 따라 수집 |
| Amcache | 실제 Amcache.hve 본체 | 동일 | 동일. 접근 실패/미존재는 필수 누락으로 표시 |
| 사용자 하이브 | 수집 대상 사용자별 NTUSER.DAT/UsrClass.dat 본체 | 동일 | 동일. 로그인/생성 이력에 따라 없는 경우 자동 확보로 간주하지 않음 |
| Prefetch | 공통 강제 없음 | WINRAR.EXE, CMD.EXE, POWERSHELL.EXE 각각 .pf 최소 1개 | 선택 *.pf. Server 미생성은 정상 미존재 허용 |
| MOTW | 기존 활동 ADS 수집 유지 | 정확한 피싱 ZIP에 연결된 비어 있지 않은 Zone.Identifier sidecar | 일반 ADS 미존재 자체는 선택 |
| 메일/첨부 | 내용 분석 없음 | 정확한 피싱 ZIP, Thunderbird 비어 있지 않은 Inbox/EML 또는 Maildir 메시지 파일 | hMail *.log와 본문 *.eml |
| 피해/추출/덤프 | 내용 분석 없음 | 결산 *.SKYLOCK, README_SKYLOCK.txt, skylogis_stage2_marker.txt | Finance 지정 xlsx 또는 그 .SKYLOCK 사본, 피해 *.SKYLOCK, staging *.zip |
| 기타 활동 | 기존 수집 그대로 | PCA/SRUM/브라우저 등 정상 미존재는 선택 | Prefetch/PCA/브라우저 등 정상 미존재는 선택 |
| 메모리 | 별도 정책 | VMware 계획 제외; 외부 검증/획득 완료 false | 동일 |

사용자별 조건은 기본적으로 발견된 모든 대상 프로필을 평가한다. 프로젝트 피해 사용자만 필수로 삼으려면 실제 사용자 라벨을 확인한 뒤 Scenario.Subjects 또는 File.SourcePattern으로 좁힌다. 다른 사용자 파일을 성공으로 합산하지 않는다. 존재하지 않는 사용자 하이브를 생성하거나 Prefetch 정책을 켜서 충족시키지 않는다. 경로 확인은 [VM 경로 확인](vm-path-checks.md)을 따른다.

## 설정 형식

공통 collect.json의 EvidenceConditions와 프로파일의 배열은 **추가 병합**한다. Name은 전체 병합 결과에서 유일해야 하며 같은 이름으로 덮어쓰지 않는다. 기존 EventChannels/RequiredEvidence는 추가 후 중복 제거, Targets 등 나머지 배열은 교체하는 기존 규칙을 유지한다. 공통 조건의 변경/선택 전환은 공통 파일에서 한다.

`RequiredEvidence`는 기존 항목 단위 호환용이다. 특정 파일 판정에는 아래 조건을 쓴다. Target의 과거 설명용 Required 플래그는 판정에 사용하지 않으며 기본 설정에서 제거했다.

```json
{
  "Name": "confirmed_message",
  "Kind": "Scenario",
  "Required": true,
  "Target": "confirmed_mail",
  "Subjects": ["machine"],
  "FileNames": ["confirmed-message.eml"],
  "RelativePatterns": ["Inbox\\confirmed-message.eml"],
  "MinimumCount": 1,
  "MinimumBytes": 1,
  "RequireMOTW": false
}
```

이 예시는 실제 운영 파일명/경로가 아니다. Name/Kind/Required와 Scenario.Target을 지정한다. FileNames의 여러 패턴은 OR, RelativePatterns의 여러 패턴도 OR이며 두 집합은 AND로 결합한다. `*`, `?` 등 PowerShell `-like` 패턴을 사용하고 대소문자는 구분하지 않는다. 기본값은 각각 `*`, 최소 개수 1, 최소 바이트 1, RequireMOTW=false이다. Subjects 생략 시 해당 Target에서 시도한 모든 사용자/머신 단위를 판정한다. Subjects를 지정하면 존재하지 않는 라벨도 MISSING으로 남긴다. 최소 개수는 각 원본/사용자 단위이며 중복 출력 행은 한 파일로 센다.

```json
{
  "Name": "confirmed_main_hive",
  "Kind": "File",
  "Required": true,
  "ItemId": "FR-05",
  "LogItemPattern": "NTUSER.DAT (*)",
  "SourcePattern": "D:\\Profiles\\confirmed-user\\NTUSER.DAT",
  "OutputPattern": "21_ntfs_registry\\users\\*\\NTUSER.DAT",
  "MinimumCount": 1,
  "MinimumBytes": 1
}
```

File은 ItemId/LogItemPattern/OutputPattern이 필요하며 SourcePattern 기본값은 `*`이다. 출력은 사건 결과 루트 상대 경로다. 절대 출력 경로, `..`, ADS 경로 또는 사본이 없는 성공 행은 조건을 만족하지 못한다. 설정된 최소 개수는 1 이상, 최소 바이트는 0 이상이다. 누락 필드/잘못된 Kind/중복 Name/boolean이 아닌 Required는 최종화 오류로 FAILED/1이 된다. 조건 오류를 조용히 무시하여 COMPLETE로 처리하지 않는다.

`RequireMOTW=true`이면 **같은 파일**의 ZoneIdentifierStatus=SUCCESS, 실제 비어 있지 않은 sidecar, 원본 `:Zone.Identifier`와 출력이 일치하는 acquisition이 모두 필요하다. 원본 ADS가 없으면 파일 복사 자체는 성공할 수 있으나 해당 필수 조건은 MISSING이다.

## 전체 상태와 최종화

| 상태 | 기준 | 프로세스 종료 코드 |
| --- | --- | --- |
| COMPLETE | 실질 수집 파일/자료 확보 + 필수 조건 충족 + 수집 FAILED/PARTIAL 없음 + 최종화/해시 성공 | 0 |
| PARTIAL | 일부 실질 증거 확보 + 필수 MISSING/REVIEW 또는 개별 항목/모듈 FAILED/PARTIAL 또는 수집 모듈 비활성 | 2 |
| FAILED | 실질 증거 없이 메타데이터/보고서만 생성, 또는 사전 점검/최종화/해시 오류 | 1 |

실질 증거는 FR-02~07의 성공/정상 0건/부분 확보 파일 또는 확보 건수가 있는 출력 폴더를 뜻한다. 계획된 메모리 제외와 선택 항목 ABSENT/UNSUPPORTED는 실패로 세지 않는다. Default의 대상 없는 시나리오 모듈 비활성도 정상 선택 제외이다. 실제 모듈 예외/접근 거부/복사 실패는 감추지 않는다.

`system.json.CollectionStatus`, `CollectionExitCode` 및 summary에는 **해시 직전 수집 상태**를 먼저 저장한다. `IntegrityStatus=REQUIRES_FINAL_MANIFEST_VERIFICATION`은 그 파일 자체가 해시 완료의 증거가 아님을 명시한다. 이후 로그를 봉인하고 최종 해시를 만든다. 해시/최종화 실패는 콘솔 OverallStatus=FAILED와 프로세스 코드 1로 알리며, 이미 해시한 JSON/summary/log를 실패 상태로 다시 쓰지 않는다. manifest의 FAILED 행 또는 manifest 미생성도 확인해야 한다.

인수 시 **프로세스 코드 + 필수 결과 + manifest/독립 verifier**를 함께 확인한다. verifier PASS는 사본 무결성이며 필수 증거 완전성이나 침해 판정이 아니다. 최종화된 결과를 고쳐 성공으로 바꾸지 말고 새로운 사건 실행 폴더로 재수집한다.
