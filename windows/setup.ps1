# ai-stack for Windows: a question-and-answer setup that runs everything in Docker.
#
#   Double-click Setup-AIStack.cmd, or in PowerShell:  .\setup.ps1
#   .\setup.ps1 -AnswersFile answers.json   no questions (keys from AI_STACK_OPENROUTER_KEY / AI_STACK_NVIDIA_KEY)
#   .\setup.ps1 -Uninstall [-RemoveData]    stop and remove it (with -RemoveData also sign-ins, keys and models)
#
# Written for Windows PowerShell 5.1 (built into Windows 10 and 11). Also runs under PowerShell 7
# on macOS or Linux, which is how it is tested.
param(
    [string]$AnswersFile,
    [switch]$Uninstall,
    [switch]$RemoveData
)
$ErrorActionPreference = 'Stop'
$IsWin = ($env:OS -eq 'Windows_NT')
if ($IsWin) { $AppDir = Join-Path $env:LOCALAPPDATA 'ai-stack' } else { $AppDir = Join-Path $HOME '.ai-stack-docker' }
$Src = Split-Path $PSScriptRoot -Parent           # the package: ai-stack, docker\, defaults\, templates\
$Kit = Join-Path $AppDir 'kit'
$Bin = Join-Path $AppDir 'bin'
$EnvFile = Join-Path $AppDir 'compose.env'
$Compose = Join-Path (Join-Path $Kit 'docker') 'compose.yml'
$Container = 'ai-stack'
$Unattended = [bool]$AnswersFile
$A = $null
if ($Unattended) { $A = Get-Content $AnswersFile -Raw | ConvertFrom-Json }

# ---------------------------------------------------------------- helpers

function Say([string]$msg, [string]$kind = '·') { Write-Host "$kind $msg" }
function Title([string]$msg) { Write-Host ''; Write-Host "== $msg ==" -ForegroundColor Cyan }
function Stop-Setup([string]$msg) { Write-Host ''; Write-Host "✖ $msg" -ForegroundColor Red; exit 1 }

function Open-Page([string]$url) {
    if ($Unattended) { return }
    Say "Opening $url"
    try {
        if ($IsWin) { Start-Process $url } elseif ($IsMacOS) { & open $url } else { & xdg-open $url 2>$null }
    } catch { Say "Open this page yourself: $url" '!' }
}

function Ask([string]$key, [string]$question, [string]$default) {
    if ($Unattended) {
        $v = $A.$key
        if ($null -eq $v -or "$v" -eq '') { return $default }
        return "$v"
    }
    $r = Read-Host "$question [$default]"
    if ([string]::IsNullOrWhiteSpace($r)) { return $default }
    return $r.Trim()
}

function Ask-Choice([string]$key, [string]$question, [string[]]$letters, [string]$default) {
    while ($true) {
        $r = (Ask $key $question $default).ToUpper()
        if ($letters -contains $r) { return $r }
        if ($Unattended) { Stop-Setup "Answer '$key' must be one of: $($letters -join ', ')" }
        Say "Please type one of: $($letters -join ', ')" '!'
    }
}

function Ask-Secret([string]$envName, [string]$question) {
    if ($Unattended) { return [Environment]::GetEnvironmentVariable($envName) }
    $s = Read-Host $question -AsSecureString
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

function Wait-Enter([string]$msg) { if (-not $Unattended) { [void](Read-Host $msg) } }

function Test-Command([string]$name) { return [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Docker-Running {
    if (-not (Test-Command 'docker')) { return $false }
    $v = & docker version --format '{{.Server.Version}}' 2>$null
    return ($LASTEXITCODE -eq 0 -and [bool]$v)
}

function Memory-GB {
    try {
        if ($IsWin) { return [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) }
        if ($IsMacOS) { return [math]::Round([double](& sysctl -n hw.memsize) / 1GB) }
        $kb = (Get-Content /proc/meminfo | Select-String '^MemTotal:\s+(\d+)').Matches[0].Groups[1].Value
        return [math]::Round([double]$kb / 1MB)
    } catch { return 0 }
}

function Refresh-Path {
    if ($IsWin) {
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    }
}

function Winget-Install([string]$id) {
    if (-not (Test-Command 'winget')) {
        Stop-Setup "winget is missing. Install 'App Installer' from the Microsoft Store, then run setup again."
    }
    Say "Installing $id (Windows may ask for permission)"
    & winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
    Refresh-Path
}

function Weekly-ToUtc([string]$spec) {
    # The container keeps UTC time, so the chosen local day and time are converted once here.
    $parts = $spec.Split(' ')
    $names = @('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat')
    $dow = [array]::IndexOf($names, $parts[0].Substring(0, 3))
    if ($dow -lt 0 -or $parts.Count -ne 2) { Stop-Setup "Weekly check time '$spec' should look like: Sun 09:30" }
    $hm = $parts[1].Split(':')
    $d = (Get-Date).Date
    while ([int]$d.DayOfWeek -ne $dow) { $d = $d.AddDays(1) }
    $local = $d.AddHours([int]$hm[0]).AddMinutes([int]$hm[1])
    $utc = $local.ToUniversalTime()
    return '{0} {1:HH:mm}' -f $names[[int]$utc.DayOfWeek], $utc
}

function Compose([string[]]$extra) {
    $profileArgs = @()
    if ((Get-Content $EnvFile -Raw) -match 'AI_STACK_OLLAMA=docker') { $profileArgs = @('--profile', 'ollama') }
    & docker compose -p ai-stack -f $Compose --env-file $EnvFile @profileArgs @extra
    if ($LASTEXITCODE -ne 0) { Stop-Setup "docker compose $($extra -join ' ') failed (see above)." }
}

function Wait-Healthy {
    Say 'Waiting for the router to answer (up to 5 minutes)'
    for ($i = 0; $i -lt 60; $i++) {
        $h = & docker inspect -f '{{.State.Health.Status}}' $Container 2>$null
        if ($h -eq 'healthy') { Say 'The container is running and the router answers' '✔'; return }
        Start-Sleep -Seconds 5
    }
    Stop-Setup "The container did not become healthy. See: docker logs $Container"
}

# ---------------------------------------------------------------- uninstall

if ($Uninstall) {
    Title 'Removing ai-stack'
    if ((Test-Path $EnvFile) -and (Docker-Running)) {
        $down = @('down')
        if ($RemoveData) { $down += '--volumes' }
        Compose $down
    }
    if ($IsWin) {
        $p = [Environment]::GetEnvironmentVariable('Path', 'User')
        $keep = ($p -split ';') | Where-Object { $_ -and ($_ -ne $Bin) }
        [Environment]::SetEnvironmentVariable('Path', ($keep -join ';'), 'User')
    }
    if (Test-Path $AppDir) { Remove-Item $AppDir -Recurse -Force }
    Say 'ai-stack removed.' '✔'
    if (-not $RemoveData) { Say 'Sign-ins, keys and models were kept in Docker volumes. Add -RemoveData to delete them too.' }
    exit 0
}

# ---------------------------------------------------------------- questions

Write-Host ''
Write-Host 'ai-stack setup for Windows' -ForegroundColor Green
Write-Host 'Free and local AI models first, Claude for judgment, every call logged. Everything runs'
Write-Host 'inside Docker; your PC only gets Docker Desktop and an ai-stack command.'
Write-Host 'Answer each question, or press Enter to take the answer in [brackets].'

Title 'Step 1 of 4: Docker Desktop'
$needDocker = $false
if (Docker-Running) {
    Say 'Docker is installed and running' '✔'
} elseif (Test-Command 'docker') {
    if ($IsWin) {
        Say 'Docker Desktop is installed but not running. Starting it.'
        $dd = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
        if (Test-Path $dd) { Start-Process $dd }
        for ($i = 0; $i -lt 36 -and -not (Docker-Running); $i++) { Start-Sleep -Seconds 5 }
    }
    if (-not (Docker-Running)) { Stop-Setup 'Start Docker Desktop, wait until it says it is running, then run setup again.' }
    Say 'Docker is running' '✔'
} else {
    if (-not $IsWin) { Stop-Setup 'Install Docker first (https://docs.docker.com/get-docker/), then run setup again.' }
    Say 'Docker Desktop is not installed. It is free for personal use, education and small businesses'
    Say '(under 250 employees and under $10 million a year); larger companies need a paid Docker plan.'
    $c = Ask-Choice 'install_docker' 'Install Docker Desktop now? It needs administrator permission and usually a restart. [Y]es / [N]o' @('Y', 'N') 'Y'
    if ($c -eq 'N') { Stop-Setup 'Docker Desktop is needed. Install it from https://www.docker.com/products/docker-desktop/ and run setup again.' }
    $needDocker = $true
}

Title 'Step 2 of 4: accounts'
Write-Host 'The wizard cannot create accounts for you. For each one you do not have yet it opens the'
Write-Host 'sign-up page; come back when you are done. You sign in to each tool later, in step 4.'
$accounts = @(
    @{ key = 'claude'; tool = 'claude'; name = 'Claude (Pro or Max plan, or API billing)'; use = 'planning, code and the final say'; url = 'https://claude.ai/upgrade' },
    @{ key = 'chatgpt'; tool = 'codex'; name = 'ChatGPT (a plan that includes Codex)'; use = 'code review'; url = 'https://chatgpt.com/' },
    @{ key = 'google'; tool = 'gemini'; name = 'Google account'; use = 'Gemini second opinions, free'; url = 'https://accounts.google.com/signup' }
)
$skipped = @()
$skipTools = @()
foreach ($acc in $accounts) {
    $c = Ask-Choice "account_$($acc.key)" "Do you have a $($acc.name) for $($acc.use)? [Y]es / [N]o, open the sign-up page / [S]kip it" @('Y', 'N', 'S') 'Y'
    if ($c -eq 'N') { Open-Page $acc.url; Wait-Enter 'Press Enter when the account is ready' }
    if ($c -eq 'S') { $skipped += $acc.name; $skipTools += $acc.tool }
}

Write-Host ''
Write-Host 'Two free API keys power the free cloud models. Keys are typed hidden and stored only inside'
Write-Host "the ai-stack container's private volume."
$keys = @{}
$keySpecs = @(
    @{ name = 'OPENROUTER_API_KEY'; env = 'AI_STACK_OPENROUTER_KEY'; label = 'OpenRouter'; url = 'https://openrouter.ai/settings/keys' },
    @{ name = 'NVIDIA_API_KEY'; env = 'AI_STACK_NVIDIA_KEY'; label = 'NVIDIA NIM'; url = 'https://build.nvidia.com/settings/api-keys' }
)
foreach ($k in $keySpecs) {
    $c = 'Y'
    if (-not $Unattended) {
        $c = Ask-Choice "key_$($k.label)" "$($k.label) API key: [Y] I have it / [N] open the page to create one / [S]kip" @('Y', 'N', 'S') 'Y'
    }
    if ($c -eq 'S') { continue }
    if ($c -eq 'N') { Open-Page $k.url }
    $v = Ask-Secret $k.env "Paste the $($k.label) key (hidden; Enter to skip)"
    if ($v) { $keys[$k.name] = $v.Trim() }
}

Title 'Step 3 of 4: the local model and the shared folder'
$mem = Memory-GB
if ($mem -ge 16) { $model = 'qwen2.5-coder:14b'; $size = '9 GB' } else { $model = 'qwen2.5-coder:7b'; $size = '5 GB' }
Write-Host "This PC has about $mem GB of memory. Suggested local model: $model ($size download)."
Write-Host '  [P] on this PC with Ollama (fastest, uses your graphics card)'
Write-Host '  [D] inside Docker too (fully isolated, slower)'
Write-Host '  [N] no local model (private questions will have nowhere to go)'
$defaultWhere = 'P'
if ($mem -lt 8) { $defaultWhere = 'N' }
$where = Ask-Choice 'local_model_where' 'Where should the local model run?' @('P', 'D', 'N') $defaultWhere
if ($where -ne 'N') { $model = Ask 'local_model' 'Which model?' $model } else { $model = '' }

if ($IsWin) { $defaultProjects = Join-Path $env:USERPROFILE 'Projects' } else { $defaultProjects = Join-Path $HOME 'Projects' }
Write-Host ''
Write-Host 'The container can only see one folder of your PC: the one where you keep your projects.'
$projects = Ask 'projects_folder' 'Projects folder to share' $defaultProjects
$weekly = Ask 'weekly_check' 'Weekly health check, day and time' 'Sun 09:30'
$weeklyUtc = Weekly-ToUtc $weekly
$port = Ask 'router_port' 'Router port on this PC' '20128'

# ---------------------------------------------------------------- summary

Title 'Ready to set up. This will:'
$steps = @()
if ($needDocker) { $steps += 'Install Docker Desktop with winget, accepting its licence and the winget source agreement' }
if ($where -eq 'P' -and -not (Test-Command 'ollama')) {
    $steps += 'Install Ollama with winget, accepting its licence and the winget source agreement'
}
if (-not (Test-Path $projects)) { $steps += "Create the folder $projects" }
$steps += "Copy the kit to $Kit"
$steps += 'Build the ai-stack image (about 3.5 GB of disk, built once) and start the container, restarting with Docker'
if ($where -eq 'P') { $steps += "Download the local model $model to Ollama on this PC" }
if ($where -eq 'D') { $steps += "Start an Ollama container and download $model into it" }
$steps += "Share $projects with the container (it sees nothing else)"
$steps += "Store $($keys.Count) API key(s) in the container's private volume"
$signTools = @(@('Claude', 'claude'), @('Codex', 'codex'), @('Gemini', 'gemini')) | Where-Object { $skipTools -notcontains $_[1] } | ForEach-Object { $_[0] }
if ($signTools) { $steps += "Open the sign-ins for $($signTools -join ', ') (each shows a link and a code to paste)" }
$steps += "Run the health check every $weekly (your time)"
$steps += "Publish the router on 127.0.0.1:$port only (not on your network)"
$steps += "Add the ai-stack command for this user ($Bin)"
$i = 1
foreach ($s in $steps) { Write-Host ("  {0,2}. {1}" -f $i, $s); $i++ }
if ($skipped.Count) { Say "Skipped accounts: $($skipped -join '; '). Their roles fall back to other models." '!' }
$go = Ask-Choice 'confirm' 'Start? [Y]es / [N]o' @('Y', 'N') 'Y'
if ($go -ne 'Y') { Stop-Setup 'Nothing was changed.' }

# ---------------------------------------------------------------- do it

Title 'Step 4 of 4: setting up'
if ($needDocker) {
    Winget-Install 'Docker.DockerDesktop'
    Stop-Setup 'Docker Desktop is installed. Restart Windows if asked, start Docker Desktop once, then run setup again. Your answers are not saved yet, so you will be asked again.'
}
if ($where -eq 'P' -and -not (Test-Command 'ollama')) {
    if ($IsWin) { Winget-Install 'Ollama.Ollama' } else { Stop-Setup 'Install Ollama (https://ollama.com/download), then run setup again.' }
}
if (-not (Test-Path $projects)) { New-Item -ItemType Directory -Path $projects | Out-Null }
$projects = (Resolve-Path $projects).Path

New-Item -ItemType Directory -Force -Path $AppDir, $Bin | Out-Null
if ((Test-Path $Kit) -and ((Resolve-Path $Src).Path.TrimEnd('\', '/') -eq (Resolve-Path $Kit).Path.TrimEnd('\', '/'))) {
    # Run from the installed copy: stage it first, since the kit folder is replaced below.
    $stage = Join-Path ([IO.Path]::GetTempPath()) ('ai-stack-stage-' + [guid]::NewGuid())
    Copy-Item $Kit $stage -Recurse
    $Src = $stage
}
if (Test-Path $Kit) { Remove-Item $Kit -Recurse -Force }
New-Item -ItemType Directory -Path $Kit | Out-Null
foreach ($item in @('ai-stack', 'defaults', 'templates', 'docker', 'windows', '.dockerignore', 'LICENSE')) {
    $from = Join-Path $Src $item
    if (Test-Path $from) { Copy-Item $from -Destination $Kit -Recurse -Force }
}
if ($IsWin) { Get-ChildItem $Kit -Recurse -File | Unblock-File }
Say "Kit copied to $Kit" '✔'

switch ($where) {
    'P' { $url = 'http://host.docker.internal:11434'; $ollama = 'pc' }
    'D' { $url = 'http://ollama:11434'; $ollama = 'docker' }
    default { $url = ''; $ollama = 'none' }
}
$envLines = @(
    "AI_STACK_PROJECTS=$projects",
    "AI_STACK_LOCAL_MODEL=$model",
    "AI_STACK_LOCAL_URL=$url",
    "AI_STACK_WEEKLY=$weeklyUtc",
    "AI_STACK_PORT=$port",
    "AI_STACK_OLLAMA=$ollama",
    "AI_STACK_SKIP=$($skipTools -join ',')"
)
[IO.File]::WriteAllLines($EnvFile, $envLines)

Say 'Building and starting the container (the first time takes a few minutes)'
Compose @('up', '-d', '--build')
Wait-Healthy

if ($where -eq 'P') {
    Say "Downloading $model on this PC (one time)"
    & ollama pull $model
} elseif ($where -eq 'D') {
    Say "Downloading $model into the Ollama container (one time)"
    & docker exec ai-stack-ollama ollama pull $model
}

foreach ($name in $keys.Keys) {
    $keys[$name] | & docker exec -i $Container ai-stack _setkey $name
}
$keys.Clear()

Say 'Running ai-stack setup inside the container: sign-ins, router, model test'
if ($Unattended) {
    & docker exec -e AI_STACK_NONINTERACTIVE=1 $Container ai-stack setup
} else {
    & docker exec -it $Container ai-stack setup
}

# The ai-stack command on the PC.
if ($IsWin) {
    Copy-Item (Join-Path (Join-Path $Kit 'docker') 'ai-stack-host.ps1') $Bin -Force
    $cmd = "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0ai-stack-host.ps1`" %*`r`nexit /b %ERRORLEVEL%`r`n"
    [IO.File]::WriteAllText((Join-Path $Bin 'ai-stack.cmd'), $cmd)
    $conf = @{ projects = $projects; container = $Container } | ConvertTo-Json
    [IO.File]::WriteAllText((Join-Path $AppDir 'host.json'), $conf)
    $p = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($p -split ';') -notcontains $Bin) {
        [Environment]::SetEnvironmentVariable('Path', (($p.TrimEnd(';') + ";$Bin").TrimStart(';')), 'User')
    }
    $env:Path += ";$Bin"
} else {
    $hostCmd = Join-Path $Bin 'ai-stack'
    Copy-Item (Join-Path (Join-Path $Kit 'docker') 'ai-stack-host.sh') $hostCmd -Force
    & chmod +x $hostCmd
    [IO.File]::WriteAllLines((Join-Path $AppDir 'host.env'), @("AI_STACK_PROJECTS='$projects'", "AI_STACK_CONTAINER='$Container'"))
}

$saved = [ordered]@{
    account_claude = $(if ($skipTools -contains 'claude') { 'S' } else { 'Y' })
    account_chatgpt = $(if ($skipTools -contains 'codex') { 'S' } else { 'Y' })
    account_google = $(if ($skipTools -contains 'gemini') { 'S' } else { 'Y' })
    local_model_where = $where; local_model = $model; projects_folder = $projects
    weekly_check = $weekly; router_port = $port; confirm = 'Y'
}
[IO.File]::WriteAllText((Join-Path $AppDir 'answers.json'), ($saved | ConvertTo-Json))

Title 'Done'
Write-Host "Open a new terminal, go to a project inside $projects, then:"
Write-Host '  ai-stack init                                   once per project'
Write-Host '  ai-stack ask --role draft "Summarise this" --input notes.md'
Write-Host '  ai-stack doctor                                 status of everything'
Write-Host "Router for other tools: http://127.0.0.1:$port/v1 (this PC only)"
Write-Host "To run setup again without questions: setup.ps1 -AnswersFile `"$(Join-Path $AppDir 'answers.json')`""
Write-Host 'To remove: setup.ps1 -Uninstall'
