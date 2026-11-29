from argparse import ArgumentParser
from io import BytesIO
from pathlib import Path
from struct import pack, unpack_from
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parent
WINDOWS_EXE = "Business-War-Arena-Multi-Professeurs.exe"
MAC_ARCHIVE = "Business-War-Arena-MacBook-Multi-Professeurs.zip"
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


def bump_windows_launcher_version(after_payload):
    # The original launcher names its runtime directory after the assembly
    # version. Give this build a fresh directory and keep the existing data.
    old_assembly = pack("<IHHHHI", 0x8004, 1, 1, 1, 0, 0)
    new_assembly = pack("<IHHHHI", 0x8004, 1, 1, 2, 0, 0)
    old_file_version = pack("<IIIIII", 0xFEEF04BD, 0x10000, 0x10001, 0x10000, 0x10001, 0x10000)
    new_file_version = pack("<IIIIII", 0xFEEF04BD, 0x10000, 0x10001, 0x20000, 0x10001, 0x20000)
    for old, new in ((old_assembly, new_assembly), (old_file_version, new_file_version)):
        if after_payload.count(old) != 1:
            raise ValueError("Version du lanceur Windows d’origine inattendue.")
        after_payload = after_payload.replace(old, new)
    return after_payload.replace("1.1.1.0\0".encode("utf-16-le"), "1.1.2.0\0".encode("utf-16-le"))


def windows(reference, output):
    image = reference.read_bytes()
    payload_magic = image.find(b"PK\x03\x04")
    if payload_magic < 4:
        raise ValueError("Ressource ZIP Windows introuvable.")
    old_length = unpack_from("<I", image, payload_magic - 4)[0]
    end = payload_magic + old_length
    if image[end - 22:end - 18] != b"PK\x05\x06":
        raise ValueError("Format de la ressource Windows inattendu.")
    updated_payload = BytesIO()
    with ZipFile(BytesIO(image[payload_magic:end])) as old:
        if "runtime/node.exe" not in old.namelist():
            raise ValueError("Moteur Windows introuvable.")
        with ZipFile(updated_payload, "w", ZIP_DEFLATED, compresslevel=9) as new:
            refresh_server(old, new, "server/")
    payload = updated_payload.getvalue()
    with ZipFile(BytesIO(payload)) as check:
        damaged_file = check.testzip()
        if damaged_file:
            raise ValueError("Fichier invalide dans la ressource Windows : " + damaged_file)
    if len(payload) > old_length:
        raise ValueError("La ressource dépasse le volume réservé dans le lanceur d’origine.")
    start = payload_magic - 4
    output.write_bytes(image[:start] + pack("<I", len(payload)) + payload +
                       bytes(old_length - len(payload)) + bump_windows_launcher_version(image[end:]))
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
            parser.error("--reference est nécessaire pour réutiliser le lanceur d’origine.")
        (windows if args.platform == "windows" else mac)(args.reference, args.destination)
