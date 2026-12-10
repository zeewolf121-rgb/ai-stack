# One-line install for Windows (PowerShell):
#   irm https://raw.githubusercontent.com/zeewolf121-rgb/ai-stack/main/windows/install.ps1 | iex
# Downloads the package (no Git needed) and starts the question-and-answer setup.
$ErrorActionPreference = 'Stop'
$branch = if ($env:AI_STACK_BRANCH) { $env:AI_STACK_BRANCH } else { 'main' }
$zip = Join-Path $env:TEMP 'ai-stack.zip'
$dir = Join-Path $env:TEMP 'ai-stack-package'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Write-Host "· Downloading ai-stack ($branch)"
Invoke-WebRequest -UseBasicParsing "https://github.com/zeewolf121-rgb/ai-stack/archive/refs/heads/$branch.zip" -OutFile $zip
if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
Expand-Archive $zip -DestinationPath $dir
$root = Get-ChildItem $dir -Directory | Select-Object -First 1
Get-ChildItem $root.FullName -Recurse -File | Unblock-File
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root.FullName 'windows\setup.ps1')
