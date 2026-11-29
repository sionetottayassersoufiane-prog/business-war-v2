param(
    [Parameter(Mandatory)][string]$Installer,
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$ScratchRoot
)
$ErrorActionPreference = 'Stop'
$setup = (Resolve-Path -LiteralPath $Installer).ProviderPath
$source = (Resolve-Path -LiteralPath $Bundle).ProviderPath
$scratch = (Resolve-Path -LiteralPath $ScratchRoot).ProviderPath
$testRoot = Join-Path $scratch ('business-war-setup-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testRoot | Out-Null
$target = Join-Path $testRoot 'installation'
$installed = Join-Path $target 'app'
$probe = Join-Path $testRoot 'temoin.txt'
Set-Content -LiteralPath $probe -Value 'dossier parent'

$setupRun = Start-Process -FilePath $setup -ArgumentList '/S','/PORTABLE',"/D=$target" -WindowStyle Hidden -PassThru -Wait
if ($setupRun.ExitCode -ne 0 -or (Get-Content (Join-Path $target '.business-war-nsis') -Raw) -ne 'portable') {
    throw "L’installation de test a échoué."
}
foreach ($file in (Get-ChildItem -LiteralPath $source -File -Recurse)) {
    $relative = [IO.Path]::GetRelativePath($source, $file.FullName)
    $copy = Join-Path $installed $relative
    if ((Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
        throw "Le fichier installé $relative diffère de la compilation."
    }
}

$program = Start-Process -FilePath (Join-Path $installed 'business_war.exe') -WorkingDirectory $installed -WindowStyle Hidden -PassThru
try {
    if (!$program.WaitForInputIdle(12000) -or $program.HasExited) {
        throw 'Le démarrage Windows a échoué.'
    }
    Start-Sleep -Milliseconds 800
    if ($program.HasExited) { throw 'Le processus Windows a quitté prématurément.' }
} finally {
    if (!$program.HasExited) { Stop-Process -Id $program.Id -Force }
}

$remove = Start-Process -FilePath (Join-Path $target 'Uninstall.exe') -ArgumentList '/S' -WindowStyle Hidden -Wait -PassThru
if ($remove.ExitCode -ne 0) { throw 'La désinstallation a échoué.' }
for ($attempt = 0; $attempt -lt 20 -and (Test-Path -LiteralPath $installed); $attempt++) {
    Start-Sleep -Milliseconds 250
}
if ((Test-Path -LiteralPath $installed) -or !(Test-Path -LiteralPath $probe -PathType Leaf)) {
    throw 'La désinstallation ne respecte pas les fichiers de test.'
}
"Installation, lancement et désinstallation Windows vérifiés."
