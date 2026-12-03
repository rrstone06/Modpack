# ============================================================
#  Roommates Create 1.21.1 modpack installer
#  Installs Prism Launcher, creates a NeoForge 1.21.1 instance,
#  adds the server to the multiplayer list, and wires packwiz
#  so mods download/update automatically on every launch.
# ============================================================

# ---------- EDIT THESE (Brant) ----------
$PackUrl    = 'https://raw.githubusercontent.com/rrstone06/Modpack/neoforge-1.21.1/pack.toml'
$ServerIP   = '192.168.1.130'
$ServerName = 'Roommates Create Server'
# ----------------------------------------

$InstName    = 'Roommates-Create-1.21.1'
$ForgeVer    = '21.1.268'
$MaxRamMB    = 6144
$ErrorActionPreference = 'Stop'

function Step($msg) { Write-Host "`n>> $msg" -ForegroundColor Cyan }
function WriteUtf8($path, $text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false))) }

if ($PackUrl -like '*YOUR-USER*' -or $ServerIP -like '*XX*') {
    Write-Host 'Installer not configured yet (pack URL / server IP placeholders). Ask Brant for the updated file.' -ForegroundColor Red
    return
}

# 1. Prism Launcher
Step 'Checking for Prism Launcher...'
$PrismExe = Join-Path $env:LOCALAPPDATA 'Programs\PrismLauncher\prismlauncher.exe'
if (-not (Test-Path $PrismExe)) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Host 'winget not found. Install Prism manually from https://prismlauncher.org, then rerun this file.' -ForegroundColor Red
        return
    }
    Step 'Installing Prism Launcher (winget)...'
    winget install --id PrismLauncher.PrismLauncher -e --silent --accept-source-agreements --accept-package-agreements
    if (-not (Test-Path $PrismExe)) {
        Write-Host "Prism installed but not found at $PrismExe. Open Prism once, close it, and rerun this file." -ForegroundColor Yellow
        return
    }
} else { Write-Host 'Prism already installed.' }

# 2. Instance folder
Step "Creating instance '$InstName'..."
$InstRoot = Join-Path $env:APPDATA "PrismLauncher\instances\$InstName"
$McDir    = Join-Path $InstRoot '.minecraft'
New-Item -ItemType Directory -Force -Path $McDir | Out-Null

# NeoForge 1.21.1 component list (Prism resolves LWJGL/libraries itself)
$pack = @"
{
    "components": [
        { "uid": "net.minecraft", "version": "1.21.1", "important": true },
        { "uid": "net.neoforged", "version": "$ForgeVer" }
    ],
    "formatVersion": 1
}
"@
WriteUtf8 (Join-Path $InstRoot 'mmc-pack.json') $pack

# Pre-launch: packwiz syncs mods from the GitHub pack each launch
$preLaunch = '\"$INST_JAVA\" -jar packwiz-installer-bootstrap.jar ' + $PackUrl
$cfg = @"
[General]
ConfigVersion=1.2
InstanceType=OneSix
name=$InstName
iconKey=default
OverrideCommands=true
PreLaunchCommand="$preLaunch"
OverrideMemory=true
MinMemAlloc=1024
MaxMemAlloc=$MaxRamMB
"@
WriteUtf8 (Join-Path $InstRoot 'instance.cfg') $cfg

# 3. packwiz bootstrap
Step 'Downloading packwiz bootstrap...'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-WebRequest -UseBasicParsing `
  -Uri 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar' `
  -OutFile (Join-Path $McDir 'packwiz-installer-bootstrap.jar')

# 4. servers.dat (uncompressed NBT) with the server pre-added
Step "Adding '$ServerName' ($ServerIP) to the multiplayer list..."
$ms = New-Object IO.MemoryStream
function B([byte]$b) { $ms.WriteByte($b) }
function S([int]$v)  { B (($v -shr 8) -band 0xFF); B ($v -band 0xFF) }
function I([int]$v)  { B (($v -shr 24) -band 0xFF); B (($v -shr 16) -band 0xFF); B (($v -shr 8) -band 0xFF); B ($v -band 0xFF) }
function Str([string]$t) { $bytes = [Text.Encoding]::UTF8.GetBytes($t); S $bytes.Length; $ms.Write($bytes, 0, $bytes.Length) }
B 10; Str ''                       # root compound
B 9;  Str 'servers'; B 10; I 1     # list of 1 compound
B 8;  Str 'name'; Str $ServerName
B 8;  Str 'ip';   Str $ServerIP
B 0                                # end server entry
B 0                                # end root
[IO.File]::WriteAllBytes((Join-Path $McDir 'servers.dat'), $ms.ToArray())

# 5. Done
Step 'Done!'
Write-Host @"

Next:
  1. Prism opens now. Finish its first-run setup and sign in with your Microsoft account
     (Accounts, top right).
  2. If it asks about Java, let it download Java 21 automatically.
  3. Select '$InstName' and hit Launch. A packwiz window downloads the mods on the first run.
  4. Multiplayer: '$ServerName' is already in the list.
"@ -ForegroundColor Green
Start-Process explorer.exe -ArgumentList ("`"" + $PrismExe + "`"")   # detached, so Prism logs stay out of this window
