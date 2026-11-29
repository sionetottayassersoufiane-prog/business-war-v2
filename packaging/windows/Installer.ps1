param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$app = 'Business War 2.0'
$programs = [IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Programs'))
$destination = [IO.Path]::GetFullPath((Join-Path $programs $app))
$menu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$link = Join-Path $menu 'Business War 2.0.lnk'
$marker = '.business-war-package'

function Assert-AppDirectory([string]$Path) {
    $actual = (Resolve-Path -LiteralPath $Path).ProviderPath
    if ([IO.Path]::GetDirectoryName($actual) -ne $programs) {
        throw 'Dossier hors du repertoire Programs.'
    }
    $directory = Get-Item -LiteralPath $actual -Force
    if ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'Le dossier est un lien symbolique.'
    }
    if (!(Test-Path -LiteralPath (Join-Path $actual $marker) -PathType Leaf)) {
        throw 'Le dossier ne correspond pas a une installation de Business War.'
    }
}

if ($Uninstall) {
    if (Test-Path -LiteralPath $destination) {
        Assert-AppDirectory $destination
        Remove-Item -LiteralPath $destination -Recurse -Force
    }
    if (Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link }
    Write-Output 'Application retiree.'
    return
}

$source = Join-Path $PSScriptRoot 'application'
if (!(Test-Path -LiteralPath (Join-Path $source 'business_war.exe') -PathType Leaf)) {
    throw 'Extrayez le dossier Windows complet avant de lancer ce script.'
}

New-Item -ItemType Directory -Path $programs, $menu -Force | Out-Null
$id = [guid]::NewGuid().ToString('N')
$stage = Join-Path $programs ('BusinessWar-stage-' + $id)
$previous = Join-Path $programs ('BusinessWar-previous-' + $id)
New-Item -ItemType Directory -Path $stage | Out-Null
New-Item -ItemType File -Path (Join-Path $stage $marker) | Out-Null
try {
    Get-ChildItem -LiteralPath $source -Force | Copy-Item -Destination $stage -Recurse -Force
    if (Test-Path -LiteralPath $destination) {
        Assert-AppDirectory $destination
        Move-Item -LiteralPath $destination -Destination $previous
    }
    try {
        Assert-AppDirectory $stage
        Move-Item -LiteralPath $stage -Destination $destination
    } catch {
        if ((Test-Path -LiteralPath $previous) -and !(Test-Path -LiteralPath $destination)) {
            Assert-AppDirectory $previous
            Move-Item -LiteralPath $previous -Destination $destination
        }
        throw
    }
    if (Test-Path -LiteralPath $previous) {
        Assert-AppDirectory $previous
        Remove-Item -LiteralPath $previous -Recurse -Force
    }
    $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($link)
    $shortcut.TargetPath = Join-Path $destination 'business_war.exe'
    $shortcut.WorkingDirectory = $destination
    $shortcut.Save()
    Write-Output "Business War installe dans $destination"
} finally {
    if (Test-Path -LiteralPath $stage) {
        Assert-AppDirectory $stage
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
