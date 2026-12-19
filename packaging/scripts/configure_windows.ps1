param(
  [Parameter(Mandatory=$true)][string]$AppDir,
  [Parameter(Mandatory=$true)][string]$AppTitle,
  [Parameter(Mandatory=$true)][string]$ExeBaseName,
  [Parameter(Mandatory=$true)][string]$IconSource
)

$ErrorActionPreference = 'Stop'

$runnerDir = Join-Path $AppDir 'windows\runner'
if (-not (Test-Path $runnerDir)) {
  throw "Dossier Windows runner introuvable : $runnerDir"
}

$iconDest = Join-Path $runnerDir 'resources\app_icon.ico'
Copy-Item -Path $IconSource -Destination $iconDest -Force

$mainCpp = Join-Path $runnerDir 'main.cpp'
if (Test-Path $mainCpp) {
  $content = Get-Content $mainCpp -Raw -Encoding UTF8
  $content = $content -replace 'L"prodige_finance_app"|L"prodige_finance_admin"', "L`"$AppTitle`""
  Set-Content -Path $mainCpp -Value $content -Encoding UTF8
}

$rcFile = Join-Path $runnerDir 'Runner.rc'
if (Test-Path $rcFile) {
  $rc = Get-Content $rcFile -Raw -Encoding UTF8
  $rc = $rc -replace 'VALUE "CompanyName", "[^"]*"', 'VALUE "CompanyName", "Prodige Finance"'
  $rc = $rc -replace 'VALUE "FileDescription", "[^"]*"', "VALUE `"FileDescription`", `"$AppTitle`""
  $rc = $rc -replace 'VALUE "ProductName", "[^"]*"', "VALUE `"ProductName`", `"$AppTitle`""
  $rc = $rc -replace 'VALUE "InternalName", "[^"]*"', "VALUE `"InternalName`", `"$ExeBaseName`""
  Set-Content -Path $rcFile -Value $rc -Encoding UTF8
}

$cmakeFile = Join-Path $AppDir 'windows\CMakeLists.txt'
if (Test-Path $cmakeFile) {
  $cm = Get-Content $cmakeFile -Raw -Encoding UTF8
  if ($cm -notmatch '_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS') {
    $cm = $cm -replace '(project\([^)]+\))', "`$1`nadd_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)"
  }
  # Compatibilité avec un runtime Visual C++ < 14.40 installé sur le PC : sans cette option,
  # std::mutex (constructeur constexpr depuis VS 17.10) fait planter l'app dans MSVCP140.dll.
  # Complète l'embarquement du runtime fait par bundle_vc_runtime.ps1.
  if ($cm -notmatch '_DISABLE_CONSTEXPR_MUTEX_CONSTRUCTOR') {
    $cm = $cm -replace '(project\([^)]+\))', "`$1`nadd_compile_definitions(_DISABLE_CONSTEXPR_MUTEX_CONSTRUCTOR)"
  }
  Set-Content -Path $cmakeFile -Value $cm -Encoding UTF8
}

Write-Output "Windows branding applied in $AppDir ($AppTitle)"
