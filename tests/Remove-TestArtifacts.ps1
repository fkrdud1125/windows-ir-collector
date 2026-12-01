#Requires -Version 5.1
<#
    Remove-TestArtifacts.ps1  (VM 전용)
    시험용 흔적 정리 틀. 모듈별 정리 코드는 tests\artifacts\<모듈>\Remove.ps1에만 둔다.
    이 파일은 각 Remove.ps1을 폴더 이름 역순으로 실행하기만 한다(팀 공용, 모듈 코드를 넣지 않음).
    관리자 PowerShell(64비트)에서 시험용 VM에서만 실행한다.
.PARAMETER Module
    실행할 모듈 폴더 이름(예: 20_EventAutorun). 생략하면 전체.
#>
[CmdletBinding()]
param([string[]]$Module)

$root = Join-Path $PSScriptRoot 'artifacts'
$dirs = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
if ($Module) { $dirs = @($dirs | Where-Object { $Module -contains $_.Name }) }

foreach ($d in $dirs) {
    $script = Join-Path $d.FullName 'Remove.ps1'
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { continue }
    Write-Output ("[Remove] {0}" -f $d.Name)
    try {
        & $script
    }
    catch {
        # 한 모듈의 정리가 실패해도 다음 모듈은 계속 진행한다.
        Write-Warning ("[Remove] {0} 실패: {1}" -f $d.Name, $_.Exception.Message)
    }
}
