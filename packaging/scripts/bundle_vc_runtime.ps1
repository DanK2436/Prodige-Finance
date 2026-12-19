param(
  [Parameter(Mandatory=$true)][string]$ReleaseDir
)

# Copie le runtime Visual C++ (msvcp140*, vcruntime140*) à côté de l'exe Flutter.
#
# Pourquoi : l'exe est compilé avec le Visual Studio récent du runner GitHub. Sur un PC
# dont le "Visual C++ Redistributable" est plus ancien (ex. 14.34), l'app plante dès le
# démarrage dans MSVCP140.dll (0xC0000005). Windows charge en priorité les DLL du dossier
# de l'application : les embarquer rend l'app indépendante du runtime installé.

$ErrorActionPreference = 'Stop'

if (-not (Test-Path (Join-Path $ReleaseDir '*.exe'))) {
  throw "Aucun exe dans $ReleaseDir : lancer ce script après flutter build windows."
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) { throw "vswhere.exe introuvable : Visual Studio est requis." }
$vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsPath) { throw "Installation Visual Studio avec outils C++ introuvable." }

# Ex. VC\Redist\MSVC\14.44.35112\x64\Microsoft.VC143.CRT (le dossier "onecore" est exclu)
$crtDir = Get-ChildItem -Path (Join-Path $vsPath 'VC\Redist\MSVC') -Directory -ErrorAction Stop |
  Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
  Sort-Object { [version]$_.Name } -Descending |
  ForEach-Object { Get-ChildItem -Path (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue } |
  Select-Object -First 1
if (-not $crtDir) { throw "Runtime Visual C++ redistribuable (x64) introuvable sous $vsPath\VC\Redist\MSVC." }

$dlls = Get-ChildItem -Path $crtDir.FullName -Filter '*.dll' |
  Where-Object { $_.Name -match '^(msvcp140.*|vcruntime140.*)\.dll$' }
if (-not ($dlls | Where-Object Name -eq 'msvcp140.dll')) { throw "msvcp140.dll absent de $($crtDir.FullName)." }

$dlls | Copy-Item -Destination $ReleaseDir -Force
Write-Output "Runtime Visual C++ embarqué depuis $($crtDir.FullName) :"
$dlls | ForEach-Object { Write-Output "  $($_.Name) $($_.VersionInfo.FileVersion)" }
