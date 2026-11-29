param(
    [Parameter(Mandatory)][string]$MakeNsis,
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$Output
)
$ErrorActionPreference = 'Stop'
$compiler = (Resolve-Path -LiteralPath $MakeNsis).ProviderPath
$bundlePath = (Resolve-Path -LiteralPath $Bundle).ProviderPath
$outputPath = [IO.Path]::GetFullPath($Output)
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).ProviderPath

foreach ($file in @('business_war.exe', 'flutter_windows.dll', 'data/icudtl.dat')) {
    if (!(Test-Path -LiteralPath (Join-Path $bundlePath $file) -PathType Leaf)) {
        throw "Le fichier $file est absent de la compilation Windows."
    }
}

$runtime = @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll')
$missing = @($runtime | Where-Object { !(Test-Path -LiteralPath (Join-Path $bundlePath $_) -PathType Leaf) })
if ($missing.Count -gt 0) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or !$visualStudio) {
        throw 'Visual Studio avec les bibliothèques Visual C++ x64 est requis.'
    }
    $versions = Get-ChildItem -LiteralPath (Join-Path $visualStudio 'VC\Redist\MSVC') -Directory |
        Where-Object Name -Match '^\d+\.\d+\.\d+$' | Sort-Object { [version]$_.Name } -Descending
    $crt = foreach ($folder in $versions) {
        Get-ChildItem -LiteralPath (Join-Path $folder.FullName 'x64') -Filter 'Microsoft.VC*.CRT' -Directory -ErrorAction SilentlyContinue
    }
    $localRuntime = $crt | Select-Object -First 1
    if (!$localRuntime) { throw 'Bibliothèques Visual C++ x64 introuvables.' }
    foreach ($file in $missing) {
        Copy-Item -LiteralPath (Join-Path $localRuntime.FullName $file) -Destination $bundlePath
    }
}

$pubspec = Get-Content -Raw -LiteralPath (Join-Path $root 'pubspec.yaml')
$version = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)(?:\+(\d+))?\s*$')
if (!$version.Success) { throw 'La version du projet Flutter est introuvable.' }
$displayVersion = $version.Groups[1].Value
$build = if ($version.Groups[2].Success) { $version.Groups[2].Value } else { '0' }
$icon = Join-Path $root 'windows\runner\resources\app_icon.ico'
$compilerArgs = @(
    '/V3', '/INPUTCHARSET', 'UTF8', "/DAPP_BUNDLE=$bundlePath", "/DOUTPUT_EXE=$outputPath",
    "/DAPP_ICON=$icon", "/DDISPLAY_VERSION=$displayVersion", "/DPRODUCT_VERSION=$displayVersion.$build",
    (Join-Path $PSScriptRoot 'Installer.nsi')
)
New-Item -ItemType Directory -Force -Path (Split-Path $outputPath -Parent) | Out-Null
& $compiler @compilerArgs
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $outputPath -PathType Leaf)) {
    throw "La compilation de l’installateur Windows a échoué."
}
Get-Item -LiteralPath $outputPath
