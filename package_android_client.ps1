param(
    [Parameter(Mandatory)][string]$BuildTools,
    [Parameter(Mandatory)][string]$AndroidJar,
    [Parameter(Mandatory)][string]$Stage
)
$ErrorActionPreference = 'Stop'
$BuildTools = (Resolve-Path $BuildTools).Path
$AndroidJar = (Resolve-Path $AndroidJar).Path
$Stage = (Resolve-Path $Stage).Path
$source = Join-Path $PSScriptRoot 'android-client'
$gen = Join-Path $Stage 'generated'
$classes = Join-Path $Stage 'classes'
$dex = Join-Path $Stage 'dex'
$unsigned = Join-Path $Stage 'unsigned.apk'
New-Item -ItemType Directory -Force -Path $gen,$classes,$dex | Out-Null

& "$BuildTools/aapt.exe" package -f -m -M "$source/AndroidManifest.xml" -S "$source/res" -I $AndroidJar -J $gen -F $unsigned
if ($LASTEXITCODE) { throw 'Compilation des ressources Android impossible.' }
$javaFiles = @("$source/src/bf/businesswar/arena/client/MainActivity.java", "$gen/bf/businesswar/arena/client/R.java")
& "$env:JAVA_HOME/bin/javac.exe" --release 8 -encoding UTF-8 -classpath $AndroidJar -d $classes @javaFiles
if ($LASTEXITCODE) { throw 'Compilation Java impossible.' }
$jar = Join-Path $Stage 'client.jar'
& "$env:JAVA_HOME/bin/jar.exe" --create --file $jar -C $classes .
if ($LASTEXITCODE) { throw 'Création du paquet Java impossible.' }
& "$BuildTools/d8.bat" --release --min-api 24 --lib $AndroidJar --output $dex $jar
if ($LASTEXITCODE) { throw 'Compilation DEX impossible.' }
@'
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED
apk, dex = map(Path, sys.argv[1:])
with ZipFile(apk, "a", ZIP_DEFLATED) as archive:
    archive.write(dex / "classes.dex", "classes.dex")
'@ | python - $unsigned $dex
if ($LASTEXITCODE) { throw 'Assemblage APK impossible.' }
& "$BuildTools/zipalign.exe" -f 4 $unsigned (Join-Path $Stage 'aligned.apk')
if ($LASTEXITCODE) { throw 'Alignement APK impossible.' }
