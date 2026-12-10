"""Write and verify one SimpleAppHub release ZIP (invoked by package.ps1)."""
import json
from pathlib import Path
import shutil
import stat
import struct
import sys
import zipfile


APP = "SimpleAppHub.TestApp"
ELF = b"\x7fELF"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def entry(name, executable=False):
    # ZipInfo's default timestamp is 1980-01-01. Do not copy host timestamps,
    # path separators, or Windows file attributes into the release.
    info = zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.create_system = 3  # Unix creator; extractors interpret the high mode bits.
    info.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
    return info


def verify_machine(z, name, linux, arm):
    with z.open(name) as f:
        header = f.read(64)
        if linux:
            require(header[:6] == ELF + b"\x02\x01", f"{name}: not 64-bit little-endian ELF")
            machine = struct.unpack_from("<H", header, 18)[0]
            require(machine == (183 if arm else 62), f"{name}: wrong ELF architecture")
            info = z.getinfo(name)
            require(info.create_system == 3 and info.external_attr >> 16 == 0o100755,
                    f"{name}: missing Unix executable mode")
        else:
            require(header[:2] == b"MZ", f"{name}: not a PE executable")
            f.seek(struct.unpack_from("<I", header, 60)[0])
            require(f.read(4) == b"PE\0\0", f"{name}: missing PE header")
            machine = struct.unpack("<H", f.read(2))[0]
            require(machine == (0xaa64 if arm else 0x8664), f"{name}: wrong PE architecture")


def package(rid, version, runtime, directory, archive):
    linux = rid.startswith("linux-")
    launch = APP if linux else APP + ".exe"
    metadata = f"<metadata><launch>{launch}</launch></metadata>".encode()
    root = Path(directory)
    with zipfile.ZipFile(archive, "x") as z:
        for path in sorted(root.rglob("*"), key=lambda p: p.relative_to(root).as_posix()):
            if not path.is_file() or path.suffix.lower() == ".pdb":
                continue
            with path.open("rb") as src:
                # Includes the Linux apphost and runtime tools such as createdump.
                executable = linux and src.read(4) == ELF
                src.seek(0)
                with z.open(entry(path.relative_to(root).as_posix(), executable), "w") as dst:
                    shutil.copyfileobj(src, dst)
        z.writestr(entry("metadata.xml"), metadata)

    with zipfile.ZipFile(archive) as z:
        require(z.testzip() is None, "ZIP CRC check failed")
        require(z.read("metadata.xml") == metadata, "Incorrect launch metadata")
        deps = json.loads(z.read(APP + ".deps.json"))
        target = ".NETCoreApp,Version=v10.0/" + rid
        require(deps["runtimeTarget"]["name"] == target and APP + "/" + version in deps["targets"][target],
                "Unexpected app version or RID")
        frameworks = json.loads(z.read(APP + ".runtimeconfig.json"))["runtimeOptions"]["includedFrameworks"]
        require({"name": "Microsoft.NETCore.App", "version": runtime} in frameworks,
                "Missing self-contained .NET runtime")
        for name in (launch, "libcoreclr.so" if linux else "coreclr.dll",
                     "libSkiaSharp.so" if linux else "libSkiaSharp.dll"):
            verify_machine(z, name, linux, rid.endswith("-arm64"))
        if linux:
            verify_machine(z, "createdump", linux, rid.endswith("-arm64"))
        print(f"Verified {Path(archive).name}: {len(z.infolist())} entries, {rid}, {APP} {version}")


if __name__ == "__main__":
    package(*sys.argv[1:])
