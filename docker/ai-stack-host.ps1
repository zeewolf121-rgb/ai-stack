# The `ai-stack` command on the PC. It runs the real command inside the ai-stack container,
# in the same project folder (the shared projects folder is /work in the container).
# Windows PowerShell 5.1 compatible.
$ErrorActionPreference = 'Stop'
$confFile = Join-Path $PSScriptRoot '..\host.json'
if (-not (Test-Path $confFile)) {
    Write-Host 'ai-stack is not set up on this PC. Run Setup-AIStack first.'
    exit 1
}
$conf = Get-Content $confFile -Raw | ConvertFrom-Json
$root = [IO.Path]::GetFullPath($conf.projects).TrimEnd('\', '/')
$here = [IO.Path]::GetFullPath((Get-Location).Path).TrimEnd('\', '/')

# Commands about the whole computer run in the container's home folder.
$global = @('setup', 'check', 'doctor', 'serve', '_setkey', '--help', '-h')
$cmd = if ($args.Count -gt 0) { [string]$args[0] } else { '--help' }

if ($global -contains $cmd) {
    $wd = '/home/node'
} elseif ($here.Equals($root, [StringComparison]::OrdinalIgnoreCase) -or
          $here.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    $rel = $here.Substring($root.Length).TrimStart('\', '/') -replace '\\', '/'
    $wd = if ($rel) { "/work/$rel" } else { '/work' }
} else {
    Write-Host "ai-stack works on projects inside $root (the folder shared with the container)."
    Write-Host 'Open a project in that folder and run the command again.'
    exit 1
}

$running = (& docker inspect -f '{{.State.Running}}' $conf.container 2>$null)
if ($running -ne 'true') {
    Write-Host "The ai-stack container is not running. Start Docker Desktop; the container starts with it."
    exit 1
}

$opts = @('exec', '-i')
if (-not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) { $opts += '-t' }
$opts += @('-w', $wd, $conf.container, 'ai-stack')
if ([Console]::IsInputRedirected) {
    # Pass piped text on as UTF-8 (Windows PowerShell would otherwise send ASCII).
    $OutputEncoding = New-Object System.Text.UTF8Encoding $false
    [Console]::InputEncoding = $OutputEncoding
    [Console]::In.ReadToEnd() | & docker @opts @args
} else {
    & docker @opts @args
}
exit $LASTEXITCODE
