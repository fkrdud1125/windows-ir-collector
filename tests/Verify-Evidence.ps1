#Requires -Version 5.1
<# Independent host-side verification; reads evidence only and writes no files. #>
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root)
$ErrorActionPreference='Stop'
$rootPath=[IO.Path]::GetFullPath($Root).TrimEnd('\','/')
$manifest=Join-Path $rootPath '80_report\evidence_hashes.csv'
$rows=@(Import-Csv -LiteralPath $manifest)
if (-not $rows.Count) {throw 'Manifest is empty.'}
$seen=@{};$errors=New-Object System.Collections.Generic.List[string]
foreach ($row in $rows) {
    $relative=[string]$row.OutputFile
    if ([IO.Path]::IsPathRooted($relative) -or $relative -match ':' -or @($relative -split '[\\/]') -contains '..') {throw ('Unsafe manifest path: '+$relative)}
    $file=Join-Path $rootPath $relative
    $full=[IO.Path]::GetFullPath($file)
    if (-not $full.StartsWith($rootPath+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or $full -eq $manifest) {throw 'Manifest path leaves evidence root or hashes itself.'}
    if ($seen.ContainsKey($relative)) {throw ('Duplicate manifest entry: '+$relative)}
    $seen[$relative]=$true
    try {
        if ($row.Status -ne 'SUCCESS' -or $row.SHA256 -notmatch '^[0-9A-Fa-f]{64}$') {throw 'Hash status is not SUCCESS or SHA256 is invalid.'}
        $item=Get-Item -LiteralPath $full -Force -ErrorAction Stop
        if ($item.Length -ne [long]$row.SizeBytes) {throw 'Size mismatch.'}
        $actual=(Get-FileHash -LiteralPath $full -Algorithm SHA256 -ErrorAction Stop).Hash
        if ($actual -ine $row.SHA256) {throw 'SHA256 mismatch.'}
    } catch {$errors.Add($relative+': '+$_.Exception.Message)}
}
# Detect added files, not only modified/missing files in the manifest.
$stack=New-Object System.Collections.Generic.Stack[string];$stack.Push($rootPath)
while ($stack.Count) {
    foreach ($item in (Get-Item -LiteralPath $stack.Pop()).GetFileSystemInfos()) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {throw 'Reparse point in evidence output.'}
        if ($item -is [IO.DirectoryInfo]) {$stack.Push($item.FullName);continue}
        if ($item.FullName -eq $manifest) {continue}
        $relative=$item.FullName.Substring($rootPath.Length+1).Replace('/','\')
        if (-not $seen.ContainsKey($relative)) {$errors.Add('Unlisted file: '+$relative)}
    }
}
if ($errors.Count) {throw ($errors.ToArray() -join "`n")}
"PASS: $($rows.Count) evidence files match SHA-256 and sizes; no unlisted files. Preserve a separate trusted copy/hash of the manifest."
