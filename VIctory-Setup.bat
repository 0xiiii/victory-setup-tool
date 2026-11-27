<# : VIctory Easy Setup - just double-click this file.
@echo off
setlocal
set "VSETUP_FILE=%~f0"
set "VSETUP_ARGS=%*"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:VSETUP_FILE))"
exit /b %errorlevel%
#>

# =====================================================================
#  SETTINGS FOR WHOEVER SHARES THIS TOOL - fill these in before sharing
# =====================================================================
$RepoUrl        = 'https://github.com/Belobug/VIctory-Belobug-AMD.git'   # the git address of VIctory-Belobug-AMD (ends in .git)
$HelpChannel    = '#gtavi-general'         # where people should ask for help, e.g. #victory-help
$DefaultInstall = 'C:\VIctory'
# =====================================================================

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
try { $Host.UI.RawUI.WindowTitle = 'VIctory Easy Setup' } catch {}

$SelfFile  = $env:VSETUP_FILE
$SetupHome = Join-Path $env:LOCALAPPDATA 'victory-setup'
$StateFile = Join-Path $SetupHome 'settings.json'
$LogDir    = Join-Path $SetupHome 'logs'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
try { Start-Transcript -Path (Join-Path $LogDir "setup_$Stamp.txt") | Out-Null } catch {}

# ---------------------------------------------------------------- talking
function Say-Title($text) {
    Write-Host ''
    Write-Host ('=' * 64) -ForegroundColor Cyan
    Write-Host "  $text" -ForegroundColor Cyan
    Write-Host ('=' * 64) -ForegroundColor Cyan
}
function Say-Ok($text)   { Write-Host "  [ OK ]  $text" -ForegroundColor Green }
function Say-Warn($text) { Write-Host "  [ !! ]  $text" -ForegroundColor Yellow }
function Say-Bad($text)  { Write-Host "  [FAIL]  $text" -ForegroundColor Red }
function Say($text)      { Write-Host "          $text" }
function Wait-Enter($text = 'Press ENTER to continue...') { Write-Host ''; [void](Read-Host "  $text") }
function Ask-YesNo($question, [bool]$defaultYes = $true) {
    $hint = 'Y/n'; if (-not $defaultYes) { $hint = 'y/N' }
    while ($true) {
        $a = Read-Host "  $question [$hint]"
        if ([string]::IsNullOrWhiteSpace($a)) { return $defaultYes }
        switch -Regex ($a.Trim()) { '^(y|yes)$' { return $true } '^(n|no)$' { return $false } }
        Write-Host '  Please type Y for yes or N for no.' -ForegroundColor Yellow
    }
}
function Stop-WithHelp($text) {
    Say-Bad $text
    Say ''
    Say "Need help? Ask in $HelpChannel and use option 'Get help' in this tool"
    Say 'to copy your PC info. Your log is saved in:'
    Say $LogDir
    Wait-Enter 'Press ENTER to close...'
    try { Stop-Transcript | Out-Null } catch {}
    exit 1
}

# ---------------------------------------------------------------- saved settings
function Load-State {
    $s = @{ installDir = ''; gameDir = ''; exe = ''; kbm = $true; played = $false; setupDone = $false }
    if (Test-Path $StateFile) {
        try {
            $j = Get-Content -Raw $StateFile | ConvertFrom-Json
            foreach ($p in $j.PSObject.Properties) { $s[$p.Name] = $p.Value }
        } catch {}
    }
    return $s
}
function Save-State {
    $State | ConvertTo-Json | Set-Content -Path $StateFile -Encoding UTF8
}
$State = Load-State

# ---------------------------------------------------------------- helpers
function Update-PathFromSystem {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$m;$u;$env:USERPROFILE\.cargo\bin"
}
function Find-Tool($name, $fallback) {
    $c = Get-Command $name -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    if ($fallback -and (Test-Path $fallback)) { return $fallback }
    return $null
}
function Find-Cargo  { Find-Tool 'cargo'  "$env:USERPROFILE\.cargo\bin\cargo.exe" }
function Find-Rustup { Find-Tool 'rustup' "$env:USERPROFILE\.cargo\bin\rustup.exe" }
function Find-Git    { Find-Tool 'git'    "$env:ProgramFiles\Git\cmd\git.exe" }
function Test-Msvc {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (-not (Test-Path $vswhere)) { return $false }
    $p = & $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    return [bool]$p
}
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
# Runs a program, shows its output and also keeps it in the log.
function Invoke-Logged($exe, [string[]]$arguments, $workDir) {
    Push-Location $workDir
    try {
        & $exe @arguments 2>&1 | ForEach-Object { Write-Host "    $_" }
        return $LASTEXITCODE
    } finally { Pop-Location }
}
function Test-Inside($child, $parent) {
    $c = [IO.Path]::GetFullPath($child).TrimEnd('\') + '\'
    $p = [IO.Path]::GetFullPath($parent).TrimEnd('\') + '\'
    return $c.StartsWith($p, [StringComparison]::OrdinalIgnoreCase)
}
function Get-VictoryExe { Join-Path $State.installDir 'target\diag\victory.exe' }

# ---------------------------------------------------------------- PC check
function Get-PcInfo {
    $info = [ordered]@{}
    $os  = Get-CimInstance Win32_OperatingSystem
    $cs  = Get-CimInstance Win32_ComputerSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $info.Windows = "$($os.Caption) (build $($os.BuildNumber))"
    $info.Is64    = [Environment]::Is64BitOperatingSystem
    $info.CPU     = ($cpu.Name -replace '\s+', ' ').Trim()
    $info.RamGB   = [math]::Round($cs.TotalPhysicalMemory / 1GB)
    try {
        if (-not ('VSetup.Cpu' -as [type])) {
            Add-Type -Namespace VSetup -Name Cpu -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool IsProcessorFeaturePresent(uint f);'
        }
        $info.AVX2 = [VSetup.Cpu]::IsProcessorFeaturePresent(40)
    } catch { $info.AVX2 = $null }
    $gpus = @()
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    Get-ChildItem $key -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not $p.DriverDesc) { return }
        if ($p.DriverDesc -match 'Microsoft|Remote|Virtual|Parsec|Meta') { return }
        $bytes = 0
        if ($p.'HardwareInformation.qwMemorySize') { $bytes = [double]$p.'HardwareInformation.qwMemorySize' }
        elseif ($p.'HardwareInformation.MemorySize') {
            $v = $p.'HardwareInformation.MemorySize'
            if ($v -is [byte[]]) { $bytes = [double][BitConverter]::ToUInt32($v, 0) } else { $bytes = [double][uint32]$v }
        }
        $gpus += [pscustomobject]@{ Name = $p.DriverDesc; VramGB = [math]::Round($bytes / 1GB); Driver = $p.DriverVersion }
    }
    $info.GPUs = @($gpus | Sort-Object VramGB -Descending)
    return $info
}

function Format-PcInfo($info) {
    $lines = @("Windows: $($info.Windows)", "CPU: $($info.CPU) (AVX2: $($info.AVX2))", "RAM: $($info.RamGB) GB")
    foreach ($g in $info.GPUs) { $lines += "GPU: $($g.Name), $($g.VramGB) GB VRAM, driver $($g.Driver)" }
    return $lines
}

function Test-Pc([switch]$CheckOnly) {
    Say-Title 'Step 1: Checking your PC'
    $info = Get-PcInfo
    $stop = $false
    if ($info.Is64) { Say-Ok "Windows: $($info.Windows)" } else { Say-Bad 'Windows is 32-bit. VIctory needs 64-bit Windows.'; $stop = $true }

    if ($info.AVX2 -eq $true) { Say-Ok "Processor: $($info.CPU)" }
    elseif ($info.AVX2 -eq $false) { Say-Bad "Processor: $($info.CPU) is too old (it has no AVX2)."; $stop = $true }
    else { Say-Warn "Processor: $($info.CPU) (could not check AVX2)" }

    if ($info.RamGB -ge 64)     { Say-Ok   "Memory (RAM): $($info.RamGB) GB" }
    elseif ($info.RamGB -ge 32) { Say-Warn "Memory (RAM): $($info.RamGB) GB. 64 GB is recommended, it may run out of memory." }
    else                        { Say-Warn "Memory (RAM): $($info.RamGB) GB. This is LOW: the game can use about 30 GB. It may crash or run very slowly." }

    if ($info.GPUs.Count -eq 0) { Say-Warn 'Graphics card: could not find one.' }
    foreach ($g in $info.GPUs) {
        $old = $g.Name -match 'GTX|RX\s*[45]\d{2}\b|RX\s*5[0-9]{3}\b|Vega|UHD|Iris|HD Graphics|Radeon\(TM\) Graphics'
        if ($old)              { Say-Warn "Graphics card: $($g.Name) is probably too old (needs DirectX 12 mesh shaders)." }
        elseif ($g.VramGB -ge 12) { Say-Ok "Graphics card: $($g.Name) ($($g.VramGB) GB)" }
        else                   { Say-Warn "Graphics card: $($g.Name) ($($g.VramGB) GB). 12 GB or more is recommended." }
    }
    if ($stop) { Stop-WithHelp 'Sorry, this PC cannot run VIctory.' }
    if ($CheckOnly) { Say ''; Say-Ok 'Your PC passed the basic checks.'; Wait-Enter; return }
    Say ''
    Say 'Yellow [ !! ] lines mean it may run badly or not at all.'
    if (-not (Ask-YesNo 'Continue?')) { exit 0 }
}

# ---------------------------------------------------------------- tools
function Install-Tools {
    Say-Title 'Step 2: Installing the tools VIctory needs'
    Update-PathFromSystem
    $needGit = -not (Find-Git); $needRust = -not (Find-Cargo); $needMsvc = -not (Test-Msvc)
    if ($needGit)  { Say-Warn 'Git: not installed' }                 else { Say-Ok 'Git' }
    if ($needRust) { Say-Warn 'Rust: not installed' }                else { Say-Ok 'Rust' }
    if ($needMsvc) { Say-Warn 'Visual Studio Build Tools (C++): not installed' } else { Say-Ok 'Visual Studio Build Tools (C++)' }
    if ($needGit -or $needRust -or $needMsvc) {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            Say-Bad "Windows' installer helper (winget / 'App Installer') is missing."
            Say 'The Microsoft Store will open. Click Get / Update on "App Installer",'
            Say 'then run this tool again.'
            Start-Process 'ms-windows-store://pdp/?productid=9NBLGGH4NNS1'
            Stop-WithHelp 'Install App Installer first.'
        }
        Say ''
        Say 'The missing tools will be downloaded from Microsoft (winget) and installed.'
        Say 'This can take 10-30 minutes. If Windows asks "Do you want to allow this app'
        Say 'to make changes?", click YES.'
        if (-not (Ask-YesNo 'Install them now?')) { Stop-WithHelp 'VIctory cannot be built without these tools.' }
        $common = @('-e', '--source', 'winget', '--accept-package-agreements', '--accept-source-agreements')
        if ($needGit)  { Say 'Installing Git...';  Invoke-Logged 'winget' (@('install', '--id', 'Git.Git', '--silent') + $common) $env:TEMP | Out-Null }
        if ($needRust) { Say 'Installing Rust...'; Invoke-Logged 'winget' (@('install', '--id', 'Rustlang.Rustup', '--silent') + $common) $env:TEMP | Out-Null }
        if ($needMsvc) {
            Say 'Installing Visual Studio Build Tools (the biggest one, please wait)...'
            Invoke-Logged 'winget' (@('install', '--id', 'Microsoft.VisualStudio.2022.BuildTools', '--override',
                '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended') + $common) $env:TEMP | Out-Null
        }
        Update-PathFromSystem
        if (-not (Find-Git))   { Stop-WithHelp 'Git did not install.' }
        if (-not (Find-Cargo)) { Stop-WithHelp 'Rust did not install.' }
        if (-not (Test-Msvc))  { Stop-WithHelp 'Visual Studio Build Tools did not install. Try restarting your PC and run this tool again.' }
        Say-Ok 'All tools installed.'
    }
}

# ---------------------------------------------------------------- download
function Get-Source {
    Say-Title 'Step 3: Downloading VIctory'
    if (-not $State.installDir) {
        Say "VIctory will be put in $DefaultInstall"
        $a = Read-Host '  Press ENTER to accept, or type a different folder'
        if ([string]::IsNullOrWhiteSpace($a)) { $State.installDir = $DefaultInstall } else { $State.installDir = $a.Trim().Trim('"') }
    }
    $dir = $State.installDir
    $drive = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($dir))
    $free = (Get-PSDrive -Name $drive.Substring(0, 1) -ErrorAction SilentlyContinue).Free
    if ($free -and $free -lt 20GB) { Say-Warn ("Only {0:N0} GB free on {1}. About 20 GB is needed." -f ($free / 1GB), $drive) }

    if (Test-Path (Join-Path $dir 'Cargo.toml')) { Say-Ok "VIctory is already in $dir"; Save-State; return }
    if ((Test-Path $dir) -and (Get-ChildItem $dir -Force | Select-Object -First 1)) {
        $State.installDir = ''
        Stop-WithHelp "The folder $dir already has other files in it. Run again and pick an empty folder."
    }
    if ($RepoUrl -like '*<<*') { Stop-WithHelp 'This copy of the tool has no download address filled in. Ask whoever shared it.' }
    $code = Invoke-Logged (Find-Git) @('clone', $RepoUrl, $dir) $env:TEMP
    if ($code -ne 0 -or -not (Test-Path (Join-Path $dir 'Cargo.toml'))) { Stop-WithHelp 'Downloading VIctory failed. Check your internet connection.' }
    Say-Ok "Downloaded to $dir"
    Save-State
}

# ---------------------------------------------------------------- game folder
function Select-Folder($description) {
    Add-Type -AssemblyName System.Windows.Forms
    $owner = New-Object System.Windows.Forms.Form
    $owner.TopMost = $true
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = $description
    $d.ShowNewFolderButton = $false
    $r = $d.ShowDialog($owner)
    $owner.Dispose()
    if ($r -eq [System.Windows.Forms.DialogResult]::OK) { return $d.SelectedPath }
    return $null
}

function Set-GameFolder {
    Say-Title 'Step 4: Choosing your game folder'
    Say 'A window will open. Pick the folder that holds YOUR copy of the game.'
    Say '(The game folder must NOT be inside the VIctory folder.)'
    Wait-Enter 'Press ENTER to open the folder picker...'
    while ($true) {
        $game = Select-Folder 'Choose the folder that contains YOUR copy of the game'
        if (-not $game) {
            if (Ask-YesNo 'No folder was picked. Try again?') { continue } else { Stop-WithHelp 'A game folder is needed.' }
        }
        if (Test-Inside $game $State.installDir) {
            Say-Bad 'That folder is inside the VIctory folder. Move your game somewhere else (for example D:\Games\MyGame) and pick it again.'
            continue
        }
        $exes = @(Get-ChildItem -Path $game -Filter *.exe -File -ErrorAction SilentlyContinue)
        if ($exes.Count -eq 0) { $exes = @(Get-ChildItem -Path $game -Filter *.exe -File -Recurse -Depth 2 -ErrorAction SilentlyContinue) }
        $exes = @($exes | Sort-Object Length -Descending)
        if ($exes.Count -eq 0) { Say-Bad "No game program (.exe) was found in $game. Pick the right folder."; continue }
        $pick = $exes[0]
        if ($exes.Count -gt 1) {
            Say 'More than one program was found. Which one is the game?'
            for ($i = 0; $i -lt [math]::Min($exes.Count, 9); $i++) {
                Say ("[{0}] {1}  ({2:N0} MB)" -f ($i + 1), $exes[$i].FullName.Substring($game.Length).TrimStart('\'), ($exes[$i].Length / 1MB))
            }
            $a = Read-Host '  Type its number (or press ENTER for 1, usually right)'
            $n = 1; if ($a -match '^\d$') { $n = [int]$a }
            if ($n -ge 1 -and $n -le $exes.Count) { $pick = $exes[$n - 1] }
        }
        $State.gameDir = $game
        $State.exe = $pick.FullName
        Write-Config
        Save-State
        Say-Ok "Game folder: $game"
        Say-Ok "Game program: $($pick.Name)"
        return
    }
}

function Write-Config {
    $dir = $State.installDir
    $toml = Join-Path $dir 'victory.toml'
    if (-not (Test-Path $toml)) { Copy-Item (Join-Path $dir 'victory.example.toml') $toml }
    $text = [IO.File]::ReadAllText($toml)
    $line = 'game_dir = "' + ($State.gameDir -replace '\\', '\\') + '"'
    $rx = New-Object Text.RegularExpressions.Regex '(?m)^[ \t]*game_dir[ \t]*=.*$'
    if ($rx.IsMatch($text)) { $text = $rx.Replace($text, [Text.RegularExpressions.MatchEvaluator] { param($m) $line }, 1) }
    else { $text = $text -replace '(?m)^\[paths\][ \t]*\r?$', "[paths]`r`n$line" }
    [IO.File]::WriteAllText($toml, $text, (New-Object Text.UTF8Encoding $false))
}

# ---------------------------------------------------------------- build
function Build-Victory {
    Say-Title 'Step 5: Building VIctory'
    Say 'This is the LONG part: 10 to 60 minutes depending on your PC.'
    Say 'Lots of text will scroll by. That is normal. Do not close this window.'
    Say ''
    $dir = $State.installDir
    $rustup = Find-Rustup
    $tc = Get-Content (Join-Path $dir 'rust-toolchain.toml') -Raw
    if ($rustup -and $tc -match 'channel\s*=\s*"([^"]+)"') {
        Invoke-Logged $rustup @('toolchain', 'install', $Matches[1], '--profile', 'minimal', '--target', 'x86_64-pc-windows-msvc') $dir | Out-Null
    }
    $code = Invoke-Logged (Find-Cargo) @('build', '--locked', '--profile', 'diag', '-p', 'victory', '--features', 'diagnostics') $dir
    if ($code -ne 0 -or -not (Test-Path (Get-VictoryExe))) { Stop-WithHelp 'Building VIctory failed.' }
    Say-Ok 'VIctory is built.'
}

function Prepare-Shaders {
    Say-Title 'Step 6: Preparing the game''s shaders'
    Say 'This takes a few minutes and makes the game run smoother.'
    $code = Invoke-Logged (Get-VictoryExe) @('shaders', $State.gameDir) $State.installDir
    if ($code -ne 0) { Say-Warn 'Shader preparation reported a problem. The game may still work; it will just stutter more.' }
    else { Say-Ok 'Shaders ready.' }
}

function Warm-Pipelines {
    if (-not $State.played) { return }
    Say-Title 'Getting ready for next time (less stutter)'
    Say 'You can close this window to skip this.'
    Invoke-Logged (Get-VictoryExe) @('warm', '--used') $State.installDir | Out-Null
    Say-Ok 'Done.'
}

# ---------------------------------------------------------------- shortcuts
function New-Shortcuts {
    Say-Title 'Step 7: Making desktop shortcuts'
    $home2 = Join-Path $SetupHome 'VIctory-Setup.bat'
    if ($SelfFile -and ([IO.Path]::GetFullPath($SelfFile) -ne [IO.Path]::GetFullPath($home2))) { Copy-Item $SelfFile $home2 -Force }
    $desk = [Environment]::GetFolderPath('Desktop')
    $ws = New-Object -ComObject WScript.Shell
    $s = $ws.CreateShortcut((Join-Path $desk 'Play VIctory.lnk'))
    $s.TargetPath = $home2; $s.Arguments = 'play'; $s.WorkingDirectory = $SetupHome
    if ($State.exe -and (Test-Path $State.exe)) { $s.IconLocation = "$($State.exe),0" }
    $s.Save()
    $s = $ws.CreateShortcut((Join-Path $desk 'VIctory Setup and Help.lnk'))
    $s.TargetPath = $home2; $s.WorkingDirectory = $SetupHome
    $s.IconLocation = "$env:SystemRoot\System32\shell32.dll,21"
    $s.Save()
    Say-Ok "'Play VIctory' and 'VIctory Setup and Help' are on your desktop."
}

# ---------------------------------------------------------------- play
function Start-Game([switch]$Safe, [switch]$RayTracing) {
    if (-not $State.setupDone -or -not (Test-Path (Get-VictoryExe))) { Say-Bad 'VIctory is not set up yet. Choose "Set up VIctory" first.'; Wait-Enter; return }
    if (-not (Test-Path $State.exe)) { Say-Bad "The game file is missing: $($State.exe)"; Say 'Use "Change game folder".'; Wait-Enter; return }
    if (Test-Admin) { Say-Warn 'This window runs as Administrator. VIctory works best when started normally.' }
    Say-Title 'Starting the game'
    Say 'The game window will open soon. The first start of a new version is slow and stutters.'
    if ($State.kbm) { Say 'Keyboard & mouse: press F2 to lock/unlock the mouse for looking around.' }
    Say 'Keep this black window open while you play. Close the game to come back here.'
    $more = @{ VICTORY_PIPELINE_BOOK = '1' }
    if ($State.kbm) { $more.VICTORY_KBM_GTA = '1' }
    $play = Join-Path $State.installDir 'scripts\play.ps1'
    $gameLog = Join-Path $LogDir "game_$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss').txt"
    $splat = @{ Exe = $State.exe; More = $more }
    if ($Safe) { $splat.Safe = $true }
    if ($RayTracing) { $splat.RayTracing = $true }
    & $play @splat 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $gameLog
    $State.played = $true; Save-State
    Say ''
    Say "The game closed. Its log is saved in $gameLog"
    Warm-Pipelines
}

# ---------------------------------------------------------------- update / help
function Update-Victory {
    Say-Title 'Updating VIctory'
    Update-PathFromSystem
    $code = Invoke-Logged (Find-Git) @('pull', '--ff-only') $State.installDir
    if ($code -ne 0) { Stop-WithHelp 'Downloading the update failed.' }
    Build-Victory
    Prepare-Shaders
    Warm-Pipelines
    Say-Ok 'VIctory is up to date.'
    Wait-Enter
}

function Show-HelpInfo {
    Say-Title 'Get help'
    $lines = @('**VIctory help request**') + (Format-PcInfo (Get-PcInfo))
    if ($State.installDir -and (Find-Git)) {
        $commit = & (Find-Git) -C $State.installDir rev-parse --short HEAD 2>$null
        $lines += "VIctory version: $commit"
    }
    $last = Get-ChildItem $LogDir -Filter 'game_*.txt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($last) { $lines += '```'; $lines += @(Get-Content $last.FullName -Tail 25); $lines += '```' }
    $lines += 'What happened: (write it here)'
    Set-Clipboard -Value ($lines -join "`r`n")
    Say-Ok 'Your PC info and the end of the last game log were COPIED.'
    Say "Go to $HelpChannel on Discord, press Ctrl+V to paste it,"
    Say 'then write what went wrong and send it.'
    if (Ask-YesNo 'Open the logs folder too (to attach the full log)?' $false) { Start-Process explorer.exe $LogDir }
    Wait-Enter
}

# ---------------------------------------------------------------- full setup
function Invoke-Setup {
    if (Test-Admin) {
        Say-Warn 'You started this as Administrator. Please close it and just double-click it normally.'
        if (-not (Ask-YesNo 'Continue anyway?' $false)) { exit 0 }
    }
    Test-Pc
    Install-Tools
    Get-Source
    Set-GameFolder
    Say-Title 'Controls'
    $State.kbm = Ask-YesNo 'Do you want to play with KEYBOARD AND MOUSE? (N = controller)'
    Save-State
    Build-Victory
    Prepare-Shaders
    $State.setupDone = $true; Save-State
    New-Shortcuts
    Say-Title 'All done!'
    Say-Ok 'To play: double-click "Play VIctory" on your desktop.'
    Say 'For updates, safe mode or help: double-click "VIctory Setup and Help".'
    if (Ask-YesNo 'Start the game now?') { Start-Game }
}

# ---------------------------------------------------------------- menu
function Show-Menu {
    while ($true) {
        Clear-Host
        Say-Title 'VIctory Easy Setup'
        if (-not $State.setupDone) {
            Say 'VIctory is not set up yet on this PC.'
            Write-Host ''
            Write-Host '   [1]  Set up VIctory (first time)' -ForegroundColor Green
            Write-Host '   [2]  Check if my PC can run it'
            Write-Host '   [Q]  Quit'
            $a = Read-Host "`n  Type a number and press ENTER"
            switch ($a.Trim().ToUpper()) {
                '1' { Invoke-Setup; Wait-Enter }
                '2' { Test-Pc -CheckOnly }
                'Q' { return }
            }
            continue
        }
        $kbmText = 'controller'; if ($State.kbm) { $kbmText = 'keyboard & mouse' }
        Write-Host '   [1]  Play' -ForegroundColor Green
        Write-Host '   [2]  Play in SAFE MODE (try this if the game is broken)'
        Write-Host '   [3]  Play with RAY TRACING (prettier, slower)'
        Write-Host '   [4]  Update VIctory'
        Write-Host "   [5]  Switch controls (now: $kbmText)"
        Write-Host '   [6]  Change game folder'
        Write-Host '   [7]  Get help (copies your PC info for Discord)'
        Write-Host '   [8]  Repair (run the full setup again)'
        Write-Host '   [Q]  Quit'
        $a = Read-Host "`n  Type a number and press ENTER"
        switch ($a.Trim().ToUpper()) {
            '1' { Start-Game; Wait-Enter }
            '2' { Start-Game -Safe; Wait-Enter }
            '3' { Start-Game -RayTracing; Wait-Enter }
            '4' { Update-Victory }
            '5' { $State.kbm = -not $State.kbm; Save-State }
            '6' { Set-GameFolder; New-Shortcuts; Wait-Enter }
            '7' { Show-HelpInfo }
            '8' { Invoke-Setup; Wait-Enter }
            'Q' { return }
        }
    }
}

try {
    Update-PathFromSystem
    if ($env:VSETUP_ARGS -match '\bplay\b' -and $State.setupDone) { Start-Game; Wait-Enter 'Press ENTER to close...' }
    elseif ($env:VSETUP_ARGS -match '\bcheck\b') { Test-Pc -CheckOnly }
    else { Show-Menu }
} catch {
    Say-Bad "Something unexpected went wrong: $($_.Exception.Message)"
    Stop-WithHelp 'The setup stopped.'
} finally {
    try { Stop-Transcript | Out-Null } catch {}
}
