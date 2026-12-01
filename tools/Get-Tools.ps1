#Requires -Version 5.1
<#
    Get-Tools.ps1  (사전 준비 단계 전용: 수집 대상 PC에서 실행하지 않는다)
    config\tools.json의 각 도구를 SourceUrl(커밋 고정 주소)에서 tools\bin\<FileName>으로 내려받고,
    SHA-256을 tools.json의 Sha256과 대조한다. 해시가 다르면 받은 파일을 지우고 실패로 끝낸다.
    해시 대조는 lib\Tools.psm1의 Test-IRToolHash를 그대로 쓴다(수집 시 검증과 같은 기준).
.PARAMETER Name
    특정 도구만 처리(예: RawCopy). 생략하면 Tools 배열 전체.
.PARAMETER Force
    이미 있고 해시가 맞는 파일도 다시 내려받는다.
.PARAMETER VerifyOnly
    내려받지 않고 tools\bin의 파일 해시만 대조한다.
.OUTPUTS
    도구마다 {Name, Version, File, Expected, Actual, Match, Action}. 하나라도 불일치·실패면 종료 코드 1.
#>
[CmdletBinding()]
param(
    [string[]]$Name,
    [switch]$Force,
    [switch]$VerifyOnly
)

$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'lib\Tools.psm1') -Force -DisableNameChecking
$config = [IO.File]::ReadAllText((Join-Path $repo 'config\tools.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$binDir = Join-Path $PSScriptRoot 'bin'
[void][IO.Directory]::CreateDirectory($binDir)
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$failed = 0
foreach ($tool in @($config.Tools)) {
    if ($Name -and $Name -notcontains $tool.Name) { continue }
    $dest = Join-Path $binDir ([IO.Path]::GetFileName([string]$tool.FileName))
    $action = 'Verified'

    if (-not $VerifyOnly) {
        $current = Test-IRToolHash -Path $dest -Expected ([string]$tool.Sha256)
        if ($Force -or -not $current.Match) {
            if (-not $tool.SourceUrl) {
                Write-Warning ("{0}: SourceUrl이 없어 내려받을 수 없습니다." -f $tool.Name)
                $failed++
                continue
            }
            $tmp = $dest + '.download'
            try {
                Invoke-WebRequest -Uri ([string]$tool.SourceUrl) -OutFile $tmp -UseBasicParsing -ErrorAction Stop
            }
            catch {
                Write-Warning ("{0}: 내려받기 실패: {1}" -f $tool.Name, $_.Exception.Message)
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
                $failed++
                continue
            }
            $downloaded = Test-IRToolHash -Path $tmp -Expected ([string]$tool.Sha256)
            if (-not $downloaded.Match) {
                # 해시가 다른 파일은 tools\bin에 남기지 않는다.
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
                Write-Warning ("{0}: {1} — 받은 파일을 지웠습니다." -f $tool.Name, $downloaded.Message)
                $failed++
                continue
            }
            Move-Item -LiteralPath $tmp -Destination $dest -Force
            $action = 'Downloaded'
        }
    }

    $check = Test-IRToolHash -Path $dest -Expected ([string]$tool.Sha256)
    if (-not $check.Match) { $failed++ }
    [pscustomobject]@{
        Name     = $tool.Name
        Version  = $tool.Version
        File     = $dest
        Expected = $check.Expected
        Actual   = $check.Actual
        Match    = $check.Match
        Action   = $(if ($check.Match) { $action } else { 'Mismatch: ' + $check.Message })
    }
}

if ($failed -gt 0) { exit 1 }
