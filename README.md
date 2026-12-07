# windows-ir-collector

현대오토에버 모빌리티 SW 스쿨 IT 보안 과정 최종 프로젝트 — Windows 침해사고 초동대응 수집기.

하나의 Windows PowerShell 5.1 코드에 공통 설정과 PC/DC 차이 설정을 병합합니다. SkyLogis 대상은 x64 Windows 10 22H2(19045) 업무 PC와 Windows Server 2022(20348) DC이며, 기존 Windows 11 23H2/24H2(22631/26100) 경로도 유지합니다. 실제 Windows VM 통합 검증은 아직 수행하지 않았습니다.

관리자 **64비트 Windows PowerShell 5.1**에서 실행합니다. 수집기 공유는 읽기 전용으로 두고 결과 공유는 별도로 미리 만들고 쓰기 권한을 부여합니다. PC/DC는 사용 가능한 외부 UNC 또는 관리자 세션에 보이는 네트워크 드라이브가 필요합니다. 공유 실패 시 로컬 디스크로 대체하지 않습니다.

```powershell
# 수집기 폴더에서 실행. DC에서는 -Profile DC로 변경
.\Invoke-IRCollect.ps1 -Profile PC -CaseId 'SKY-IR-001' -Operator 'analyst01' `
    -OutputPath '\\vmware-host\Shared Folders\IR-Evidence'
```

PC/DC는 WinPmem을 실행하지 않습니다. 실행 전 VMware 메모리 포함 스냅샷과 디스크 증거를 별도로 확보하며, 수집기는 그 완료 여부를 검증하지 않습니다. 기존 WinPmem 기능은 `-Profile Default`에 남아 있습니다.

전체 상태는 COMPLETE(0), PARTIAL(2), FAILED(1)입니다. 필수 파일 누락이나 모듈 실패는 PARTIAL, 사전 점검·최종화·해시 오류는 FAILED로 종료합니다. JSON/summary는 해시 직전 상태이므로 콘솔 종료 코드와 최종 manifest/독립 검증도 확인합니다.

실행 전 확인할 사항:

- 승인된 RawCopy를 호스트에서 준비하고 `config/tools.json` 해시를 검증합니다. 피해 VM에서 다운로드하지 않습니다.
- `collect-pc.json`의 Thunderbird 실제 프로필/메일 경로와 리디렉션된 사용자 폴더를 확인합니다.
- `collect-dc.json`의 hMailServer 메일 저장소는 사용자가 확인한 `C:\Program Files (x86)\hMailServer\Data`를 반영했습니다. 덤프 스테이징은 시나리오 미실행으로 여전히 미확정입니다. Finance는 확인된 `C:\Finance`를 하드코딩하지 않고 기존처럼 `Get-SmbShare Finance`로 조회합니다. 빈 경로는 누락으로 보고합니다.
- 용량/파일 수 제한과 필수 증거 목록을 검토합니다. 수집 결과만으로 침해 여부나 전체 메일 확보 여부를 확정하지 않습니다.

[실행 안내서](docs/실행안내서.md) · [산출물 명세](docs/output-structure.md) · [테스트](tests/README.md) · [VM 인수 검증](tests/acceptance.md) · [후속 변경 결과](docs/skylogis-follow-up-report.md) · [필수 증거 조건](docs/required-evidence.md) · [VM 경로 확인](docs/vm-path-checks.md) · [6193b21 구현 보고서](docs/skylogis-implementation-report.md)
