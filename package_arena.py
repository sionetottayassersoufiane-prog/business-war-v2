from argparse import ArgumentParser
from io import BytesIO
from os import environ
from pathlib import Path
from struct import unpack_from
from subprocess import run
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parent
WINDOWS_EXE = "Business-War-Arena-1.1.1-Windows.exe"
MAC_ARCHIVE = "Business-War-Arena-1.1.1-Mac.zip"
MAC_SERVER = "Business War.app/Contents/Resources/server/"


def package_files(folder):
    for file in sorted(folder.rglob("*")):
        if file.is_file():
            yield file.relative_to(folder).as_posix(), file


def public_files():
    for name, file in package_files(ROOT / "server/public"):
        # The dart2js build uses CanvasKit. Flutter also emits files for other
        # renderers and debug symbol files that do not run in this build.
        if name.startswith("canvaskit/") and file.name not in ("canvaskit.js", "canvaskit.wasm"):
            continue
        yield "public/" + name, file


def release_files():
    yield from public_files()
    for name, file in package_files(ROOT / "server/src"):
        yield "src/" + name, file
    for name, file in package_files(ROOT / "server/node_modules/pdfkit/js/data"):
        yield "node_modules/pdfkit/js/data/" + name, file


def refresh_server(base, target, prefix):
    updates = {prefix + name: file for name, file in release_files()}
    for entry in base.infolist():
        if entry.filename in updates:
            continue
        if entry.filename.startswith(prefix + "public/") and not entry.is_dir():
            continue
        with base.open(entry) as data:
            target.writestr(entry, data.read(), compress_type=ZIP_DEFLATED, compresslevel=9)
    for name, file in updates.items():
        target.write(file, name)


def windows(reference, output):
    image = reference.read_bytes()
    payload_magic = image.find(b"PK\x03\x04")
    if payload_magic < 4:
        raise ValueError("Ressource ZIP Windows introuvable.")
    old_length = unpack_from("<I", image, payload_magic - 4)[0]
    end = payload_magic + old_length
    if image[end - 22:end - 18] != b"PK\x05\x06":
        raise ValueError("Format de la ressource Windows inattendu.")
    compiler = Path(environ["WINDIR"], "Microsoft.NET/Framework64/v4.0.30319/csc.exe")
    source = ROOT / "windows"
    with TemporaryDirectory(prefix="arena-runtime-", dir=output.resolve().parent) as stage:
        payload = Path(stage) / "payload.zip"
        with ZipFile(BytesIO(image[payload_magic:end])) as old:
            if "runtime/node.exe" not in old.namelist():
                raise ValueError("Moteur Windows introuvable.")
            with ZipFile(payload, "w", ZIP_DEFLATED, compresslevel=9) as new:
                refresh_server(old, new, "server/")
        with ZipFile(payload) as check:
            damaged_file = check.testzip()
            if damaged_file:
                raise ValueError("Fichier invalide dans la ressource Windows : " + damaged_file)
        run([
            str(compiler), "/nologo", "/target:winexe", "/platform:x64", "/optimize+",
            "/codepage:65001", "/reference:System.IO.Compression.dll",
            "/reference:System.IO.Compression.FileSystem.dll",
            f"/out:{output}", f"/resource:{payload},BusinessWar.Payload",
            f"/win32icon:{source / 'App.ico'}", f"/win32manifest:{source / 'App.manifest'}",
            str(source / "Launcher.cs"),
        ], check=True)
    print(WINDOWS_EXE, output.stat().st_size)


def mac(reference, output):
    with ZipFile(reference) as old:
        if any("/_CodeSignature/" in name for name in old.namelist()):
            raise ValueError("Une signature macOS empêche la modification des ressources.")
        with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=9) as new:
            refresh_server(old, new, MAC_SERVER)
    with ZipFile(output) as check:
        damaged_file = check.testzip()
        if damaged_file:
            raise ValueError("Fichier invalide dans l’application macOS : " + damaged_file)
        launcher = check.getinfo("Business War.app/Contents/MacOS/BusinessWar")
        if not launcher.external_attr >> 16 & 0o100:
            raise ValueError("Permission d’exécution du lanceur macOS manquante.")
    print(MAC_ARCHIVE, output.stat().st_size)


def android(output):
    server = ROOT / "server"
    with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=6) as target:
        for name, file in public_files():
            target.write(file, name)
        for directory in ("src", "node_modules"):
            for name, file in package_files(server / directory):
                target.write(file, f"{directory}/{name}")
        for name in ("bootstrap.cjs", "package.json", "sql-wasm.js", "sql-wasm.wasm", "LICENSE-sql-js.txt"):
            target.write(server / name, name)
    with ZipFile(output) as check:
        damaged_file = check.testzip()
        if damaged_file:
            raise ValueError("Fichier invalide dans le serveur Android : " + damaged_file)
    print(output.name, output.stat().st_size)


if __name__ == "__main__":
    parser = ArgumentParser()
    parser.add_argument("platform", choices=["windows", "mac", "android"])
    parser.add_argument("destination", type=Path)
    parser.add_argument("--reference", type=Path)
    args = parser.parse_args()
    if args.platform == "android":
        android(args.destination)
    else:
        if not args.reference:
            parser.error("--reference est nécessaire pour récupérer les moteurs d’origine.")
        (windows if args.platform == "windows" else mac)(args.reference, args.destination)
