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

# 실행 전 확인: 64비트 프로세스, 관리자 권한. 하나라도 아니면 아무것도 바꾸지 않고 종료한다.
# (x86 PowerShell에서는 HKLM\SOFTWARE·System32 경로가 리디렉션되어 엉뚱한 곳을 지우거나 흔적을 남겨 둔다.)
$problems = @()
if (-not [Environment]::Is64BitProcess) {
    $problems += ('32비트(x86) PowerShell입니다. 64비트 PowerShell로 다시 실행하세요: {0}' -f (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'))
}
$principal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $problems += '관리자 권한이 아닙니다. PowerShell을 [관리자 권한으로 실행]으로 연 뒤 다시 실행하세요.'
}
if ($problems.Count -gt 0) {
    foreach ($p in $problems) { Write-Warning ('[Remove] 중단: ' + $p) }
    Write-Warning '[Remove] 아무것도 변경하지 않았습니다.'
    exit 1
}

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
