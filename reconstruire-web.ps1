$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Push-Location (Join-Path $root 'app')
try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get a échoué.' }
    flutter build web --release --no-pub --no-web-resources-cdn --pwa-strategy=none
    if ($LASTEXITCODE -ne 0) { throw 'La compilation Web a échoué.' }
    $source = Join-Path (Get-Location).Path 'build/web'
} finally {
    Pop-Location
}
$public = Join-Path $root 'server/public'
$version = (Get-Content (Join-Path $source 'version.json') -Raw | ConvertFrom-Json).version
Copy-Item (Join-Path $source 'main.dart.js') (Join-Path $public 'arena-final.dart.js') -Force
$bootstrap = [IO.File]::ReadAllText((Join-Path $source 'flutter_bootstrap.js'))
[IO.File]::WriteAllText((Join-Path $public 'arena-final-bootstrap.js'),
    $bootstrap.Replace('main.dart.js', "arena-final.dart.js?v=$version"))
$index = Join-Path $public 'index.html'
$html = [IO.File]::ReadAllText($index)
[IO.File]::WriteAllText($index, ($html -replace 'arena-final-bootstrap\.js(?:\?v=[^"]+)?', "arena-final-bootstrap.js?v=$version"))
foreach ($asset in @('assets', 'canvaskit', 'flutter.js', 'version.json')) {
    Copy-Item (Join-Path $source $asset) $public -Recurse -Force
}
