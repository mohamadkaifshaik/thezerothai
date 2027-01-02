# Makes the key that signs Dzeroth's Android uploads to Google Play, then stores it as secrets of the GitHub "prod"
# environment, where release-prod.yml reads it. Run it once, in PowerShell, from the repository:
#
#   powershell -ExecutionPolicy Bypass -File scripts\android\create-upload-key.ps1
#
# keytool and gh ask for the password themselves: this script never sees it, prints it or puts it on a command line.
# PowerShell, not Bash: in Git Bash keytool cannot hide what you type.
param([string]$KeyFile = (Join-Path $HOME 'dzeroth-upload-key.p12'))

$ErrorActionPreference = 'Stop'
$keyAlias = 'upload'

function Stop-With([string]$Message) { Write-Host $Message -ForegroundColor Red; exit 1 }

$repo = (& git rev-parse --show-toplevel)
if ($LASTEXITCODE -ne 0) { Stop-With 'Run this from inside the Dzeroth repository.' }
$KeyFile = [IO.Path]::GetFullPath($KeyFile)
$repoPath = [IO.Path]::GetFullPath($repo).TrimEnd('\') + '\'
if ($KeyFile.StartsWith($repoPath, [StringComparison]::OrdinalIgnoreCase)) {
    Stop-With 'Keep the key outside the repository: the repository is public.'
}

$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool -and $env:JAVA_HOME) { $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe' }
if (-not $keytool -or -not (Test-Path $keytool)) { Stop-With 'keytool was not found. Install a JDK, or set JAVA_HOME.' }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-With 'The GitHub CLI (gh) was not found.' }
& gh auth status | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-With 'Sign in to GitHub first: gh auth login' }

if (Test-Path $KeyFile) {
    Write-Host "Using the key that is already at $KeyFile"
} else {
    Write-Host "Making the key at $KeyFile"
    Write-Host 'Choose a long password and save it in your password manager first. keytool asks for it twice.'
    & $keytool -genkeypair -storetype PKCS12 -keystore $KeyFile -alias $keyAlias -keyalg RSA -keysize 4096 `
        -validity 10950 -dname 'CN=Dzeroth'
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $KeyFile)) { Stop-With 'keytool did not make the key.' }
}

# The file is encrypted with the password, so its text alone opens nothing.
Write-Host 'Storing the key in the GitHub "prod" environment.'
& gh secret set DZEROTH_UPLOAD_STORE_BASE64 --env prod --body ([Convert]::ToBase64String([IO.File]::ReadAllBytes($KeyFile)))
if ($LASTEXITCODE -ne 0) { Stop-With 'GitHub did not take the key.' }
& gh secret set DZEROTH_UPLOAD_KEY_ALIAS --env prod --body $keyAlias
if ($LASTEXITCODE -ne 0) { Stop-With 'GitHub did not take the key name.' }

Write-Host 'Now paste the same password twice. GitHub keeps it in two secrets, because Android asks for both.'
foreach ($name in 'DZEROTH_UPLOAD_STORE_PASSWORD', 'DZEROTH_UPLOAD_KEY_PASSWORD') {
    & gh secret set $name --env prod
    if ($LASTEXITCODE -ne 0) { Stop-With "GitHub did not take $name." }
}

Write-Host ''
Write-Host 'Done. Now copy this file to a safe place that is not this computer:' -ForegroundColor Green
Write-Host "  $KeyFile"
Write-Host 'If you lose it, Google can replace it, but that takes days. The release build tells you if a password was wrong.'
