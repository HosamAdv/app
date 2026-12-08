# =====================================================================
#  Adobe <-> Claude Desktop bridge installer (adb-mcp) - Windows
#  Installs: Git, Node.js LTS, Python 3.12, uv, adb-mcp, proxy,
#            MCP servers for Photoshop / Premiere / After Effects / Illustrator
#  Run:  powershell -ExecutionPolicy Bypass -File .\install-adobe-mcp.ps1
# =====================================================================

$ErrorActionPreference = "Stop"
$InstallDir = Join-Path $env:USERPROFILE "adb-mcp"
$RepoUrl    = "https://github.com/mikechambers/adb-mcp.git"

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Ok($msg)   { Write-Host "    [OK] $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "    [!]  $msg" -ForegroundColor Yellow }

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
                [Environment]::GetEnvironmentVariable("Path","User") + ";" +
                (Join-Path $env:USERPROFILE ".local\bin")
}

function Ensure-Winget($id, $cmd) {
    if (Get-Command $cmd -ErrorAction SilentlyContinue) { Ok "$cmd already installed"; return }
    Write-Host "    Installing $id ..."
    winget install --id $id -e --silent --accept-package-agreements --accept-source-agreements | Out-Null
    Refresh-Path
    if (Get-Command $cmd -ErrorAction SilentlyContinue) { Ok "$cmd installed" }
    else { throw "$cmd not found after install. Close PowerShell, reopen it, and run the script again." }
}

# ---------------------------------------------------------------- 0. Choose apps
Step "Which Adobe apps do you want to connect?"
$useAE = (Read-Host "    Photoshop + Premiere are always installed. Add After Effects? (y/n)") -eq "y"
$useAI = (Read-Host "    Add Illustrator? (y/n)") -eq "y"
$useID = (Read-Host "    Add InDesign? (y/n)") -eq "y"

# ---------------------------------------------------------------- 1. Prerequisites
Step "Checking winget"
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget missing. Install 'App Installer' from Microsoft Store, then rerun."
}
Ok "winget found"

Step "Installing prerequisites"
Ensure-Winget "Git.Git"                 "git"
Ensure-Winget "OpenJS.NodeJS.LTS"       "node"
Ensure-Winget "Python.Python.3.12"      "python"
if (Get-Command uv -ErrorAction SilentlyContinue) { Ok "uv already installed" }
else {
    Write-Host "    Installing uv (official installer) ..."
    powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex" | Out-Null
    Refresh-Path
    if (Get-Command uv -ErrorAction SilentlyContinue) { Ok "uv installed" }
    else { throw "uv not found after install. Close PowerShell, reopen it, and run the script again." }
}

Step "Checking Claude Desktop"
$ClaudeCfgDir = Join-Path $env:APPDATA "Claude"
if (-not (Test-Path $ClaudeCfgDir)) {
    Warn "Claude Desktop config folder not found. Install Claude Desktop from claude.ai/download, open it once, then rerun."
    New-Item -ItemType Directory -Force -Path $ClaudeCfgDir | Out-Null
} else { Ok "Claude Desktop found" }

# ---------------------------------------------------------------- 2. Get adb-mcp
Step "Downloading adb-mcp to $InstallDir"
$ProxyDir = Join-Path $InstallDir "adb-proxy-socket"
if ((Test-Path $InstallDir) -and -not (Test-Path $ProxyDir)) {
    Warn "Incomplete copy found - removing and downloading again"
    Remove-Item $InstallDir -Recurse -Force
}
if (Test-Path (Join-Path $InstallDir ".git")) {
    git -C $InstallDir pull --ff-only
    Ok "Updated existing copy"
} else {
    git clone $RepoUrl $InstallDir
}
if (-not (Test-Path $ProxyDir)) {
    throw "Download of adb-mcp failed. Check internet connection, then rerun."
}
Ok "adb-mcp ready"

# ---------------------------------------------------------------- 3. Proxy
Step "Installing proxy dependencies"
Push-Location (Join-Path $InstallDir "adb-proxy-socket")
npm install --no-audit --no-fund | Out-Null
Pop-Location
Ok "Proxy ready"

# ---------------------------------------------------------------- 4. MCP servers -> Claude Desktop
Step "Registering MCP servers in Claude Desktop"
$McpDir = Join-Path $InstallDir "mcp"
Push-Location $McpDir

$common = @("--with","fonttools","--with","python-socketio","--with","mcp<2",
            "--with","requests","--with","websocket-client")

uv run --with "mcp[cli]<2" mcp install @common --with numpy  ps-mcp.py
Ok "Photoshop MCP registered"
uv run --with "mcp[cli]<2" mcp install @common --with numpy  ps-batch-play.py
Ok "Photoshop Batch Play MCP registered"
uv run --with "mcp[cli]<2" mcp install @common --with pillow pr-mcp.py
Ok "Premiere MCP registered"
if ($useAE) { uv run --with "mcp[cli]<2" mcp install @common --with pillow ae-mcp.py; Ok "After Effects MCP registered" }
if ($useAI) { uv run --with "mcp[cli]<2" mcp install @common --with pillow ai-mcp.py; Ok "Illustrator MCP registered" }
if ($useID) { uv run --with "mcp[cli]<2" mcp install @common --with pillow id-mcp.py; Ok "InDesign MCP registered" }
Pop-Location

# Fix: use absolute path to uv (known Windows issue)
Step "Patching Claude config with absolute uv path"
$CfgFile = Join-Path $ClaudeCfgDir "claude_desktop_config.json"
$UvPath  = (Get-Command uv).Source
if (Test-Path $CfgFile) {
    Copy-Item $CfgFile "$CfgFile.bak" -Force
    $cfg = Get-Content $CfgFile -Raw | ConvertFrom-Json
    foreach ($p in $cfg.mcpServers.PSObject.Properties) {
        if ($p.Value.command -eq "uv") { $p.Value.command = $UvPath }
        # Smart App Control blocks the unsigned mcp.exe shim - launch via python instead
        $a = [System.Collections.ArrayList]@($p.Value.args)
        for ($i = $a.Count - 2; $i -ge 0; $i--) {
            if ($a[$i] -eq 'mcp' -and $a[$i+1] -eq 'run') {
                $a.RemoveAt($i); $a.InsertRange($i, @('python','-c','from mcp.cli import app; app()')); break
            }
        }
        $p.Value.args = @($a)
    }
    $json = $cfg | ConvertTo-Json -Depth 20
    $enc  = New-Object System.Text.UTF8Encoding($false)   # no BOM
    [IO.File]::WriteAllText($CfgFile, $json, $enc)
    Ok "Config patched (backup: claude_desktop_config.json.bak)"

    # Microsoft Store build of Claude Desktop reads config from its package folder
    $dirs = @()
    Get-ChildItem "$env:LOCALAPPDATA\Packages" -Filter "Claude_*" -ErrorAction SilentlyContinue |
        ForEach-Object { $dirs += (Join-Path $_.FullName "LocalCache\Roaming\Claude") }
    Get-ChildItem "$env:LOCALAPPDATA\Claude-Data" -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { $dirs += $_.FullName }
    foreach ($dstDir in $dirs) {
        New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
        $dstFile = Join-Path $dstDir "claude_desktop_config.json"
        if (Test-Path $dstFile) {
            Copy-Item $dstFile "$dstFile.bak" -Force
            $dst = Get-Content $dstFile -Raw | ConvertFrom-Json
            $dst | Add-Member -NotePropertyName mcpServers -NotePropertyValue $cfg.mcpServers -Force
            [IO.File]::WriteAllText($dstFile, ($dst | ConvertTo-Json -Depth 20), $enc)
        } else {
            [IO.File]::WriteAllText($dstFile, $json, $enc)
        }
        Ok "Config also copied to $dstDir"
    }
} else { Warn "Config file not created - open Claude Desktop once and rerun." }

# ---------------------------------------------------------------- 5. CEP (After Effects / Illustrator)
if ($useAE -or $useAI) {
    Step "Setting up CEP extensions (After Effects / Illustrator)"
    foreach ($v in 9..13) {
        $k = "HKCU:\Software\Adobe\CSXS.$v"
        New-Item -Path $k -Force | Out-Null
        Set-ItemProperty -Path $k -Name "PlayerDebugMode" -Value "1"
    }
    Ok "Unsigned extensions allowed (PlayerDebugMode=1)"

    $ExtDir = Join-Path $env:APPDATA "Adobe\CEP\extensions"
    New-Item -ItemType Directory -Force -Path $ExtDir | Out-Null
    $exts = @()
    if ($useAE) { $exts += "com.mikechambers.ae" }
    if ($useAI) { $exts += "com.mikechambers.ai" }
    foreach ($e in $exts) {
        $link = Join-Path $ExtDir $e
        if (Test-Path $link) { Remove-Item $link -Recurse -Force }
        New-Item -ItemType Junction -Path $link -Target (Join-Path $InstallDir "cep\$e") | Out-Null
        Ok "Linked $e"
    }
}

# ---------------------------------------------------------------- 6. Desktop launcher
Step "Creating desktop shortcut to start the proxy"
$Bat = Join-Path ([Environment]::GetFolderPath("Desktop")) "Start Adobe MCP Proxy.bat"
@"
@echo off
title Adobe MCP Proxy - keep this window open
cd /d "$InstallDir\adb-proxy-socket"
node proxy.js
pause
"@ | Set-Content $Bat -Encoding ASCII
Ok "Created: $Bat"

# ---------------------------------------------------------------- 7. Manual steps
Write-Host @"

=====================================================================
 INSTALL DONE. Finish these manual steps (one time):
=====================================================================
 1. Creative Cloud app -> install 'UXP Developer Tools'.
 2. Photoshop (26+): Settings > Plugins > 'Enable Developer Mode' > restart.
    Premiere (Beta 25.3+ / 26+): same setting > restart.
 3. UXP Developer Tools > File > Add Plugin:
      $InstallDir\uxp\ps\manifest.json   (Photoshop)
      $InstallDir\uxp\pr\manifest.json   (Premiere)
      $InstallDir\uxp\id\manifest.json   (InDesign)
    Then click 'Load' for each.

 EVERY TIME you work (in this order):
   a) Open Claude Desktop
   b) Double-click 'Start Adobe MCP Proxy' on Desktop (keep it open)
   c) Open Photoshop / Premiere -> load plugin in UXP Developer Tools
   d) Photoshop: Plugins > Photoshop MCP Agent > Connect
      Premiere : Window > UXP Plugins > Premiere MCP Agent > Connect
      AE / AI  : Window > Extensions > MCP panel > Connect
   e) In Claude Desktop chat: '+' > Add from Adobe Photoshop > get_instructions
=====================================================================
"@ -ForegroundColor White
