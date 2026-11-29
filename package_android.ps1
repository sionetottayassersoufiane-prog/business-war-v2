param(
    [Parameter(Mandatory)][string]$BuildTools,
    [Parameter(Mandatory)][string]$AndroidJar,
    [Parameter(Mandatory)][string]$OriginalAndroid,
    [Parameter(Mandatory)][string]$Stage
)

$ErrorActionPreference = 'Stop'
$Stage = (Resolve-Path $Stage).Path
$OriginalAndroid = (Resolve-Path $OriginalAndroid).Path
$BuildTools = (Resolve-Path $BuildTools).Path
$AndroidJar = (Resolve-Path $AndroidJar).Path
$source = Join-Path $PSScriptRoot 'android'
$manifest = Join-Path $source 'AndroidManifest.xml'
$resources = Join-Path $source 'res'
$assets = Join-Path $Stage 'assets'
$classes = Join-Path $Stage 'classes'
$dex = Join-Path $Stage 'dex'
$generated = Join-Path $Stage 'generated'
$unsigned = Join-Path $Stage 'unsigned.apk'
$aligned = Join-Path $Stage 'aligned.apk'
$java = Join-Path $source 'src/bf/businesswar/arena/MainActivity.java'
$jna = Join-Path $OriginalAndroid 'jna.jar'
$native = Join-Path $OriginalAndroid 'lib'
New-Item -ItemType Directory -Path $assets,$classes,$dex,$generated -Force | Out-Null

# The local server is compiled and bundled before invoking this script.
if (-not (Test-Path (Join-Path $assets 'business-war.zip'))) {
    throw 'Le serveur Android doit être créé dans assets/business-war.zip.'
}

& "$BuildTools/aapt.exe" package -f -m -M $manifest -S $resources -A $assets -I $AndroidJar -J $generated -F $unsigned -0 zip
if ($LASTEXITCODE) { throw 'Compilation des ressources Android impossible.' }
& "$env:JAVA_HOME/bin/javac.exe" --release 8 -encoding UTF-8 -classpath "$AndroidJar;$jna" -d $classes $java (Join-Path $generated 'bf/businesswar/arena/R.java')
if ($LASTEXITCODE) { throw 'Compilation Java impossible.' }
$wrapper = Join-Path $Stage 'wrapper.jar'
& "$env:JAVA_HOME/bin/jar.exe" --create --file $wrapper -C $classes .
if ($LASTEXITCODE) { throw 'Création du paquet Java impossible.' }
& "$BuildTools/d8.bat" --release --min-api 24 --lib $AndroidJar --output $dex $wrapper $jna
if ($LASTEXITCODE) { throw 'Compilation DEX impossible.' }
@'
import sys
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED
apk, classes, lib = map(Path, sys.argv[1:])
with ZipFile(apk, "a", ZIP_DEFLATED) as archive:
    for file in sorted(classes.glob("classes*.dex")):
        archive.write(file, file.name)
    for file in sorted((lib / "arm64-v8a").glob("*.so")):
        archive.write(file, f"lib/arm64-v8a/{file.name}", ZIP_STORED)
'@ | python - $unsigned $dex $native
if ($LASTEXITCODE) { throw 'Assemblage des fichiers APK impossible.' }
& "$BuildTools/zipalign.exe" -P 16 -f 4 $unsigned $aligned
if ($LASTEXITCODE) { throw 'Alignement Android impossible.' }
