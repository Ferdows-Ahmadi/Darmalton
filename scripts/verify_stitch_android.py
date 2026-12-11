"""Verify signatures, app identity and bundled artwork before local Android review."""

import json
import os
import shutil
import subprocess
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile


def main():
    root = Path(__file__).resolve().parents[1]
    out = root / "tmp/stitch-delivery"
    sdk = Path(
        os.getenv("ANDROID_HOME")
        or os.getenv("ANDROID_SDK_ROOT")
        or Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk"
    )
    candidates = [
        d for d in (sdk / "build-tools").iterdir() if (d / "apksigner.bat").is_file()
    ]
    buildtools = max(candidates, key=lambda d: tuple(map(int, d.name.split("."))))
    apk = out / "Darmalton-emulator.apk"
    aab = out / "Darmalton-release.aab"

    def run(cmd):
        p = subprocess.run(
            [str(x) for x in cmd], capture_output=True, text=True, check=True
        )
        return p.stdout

    signature = run([buildtools / "apksigner.bat", "verify", "--verbose", apk])
    if (
        "Verified using v2 scheme (APK Signature Scheme v2): true" not in signature
        and "Verified using v3 scheme (APK Signature Scheme v3): true" not in signature
    ):
        raise RuntimeError("Missing verified Android v2/v3 APK signature.")
    info = run([buildtools / "aapt.exe", "dump", "badging", apk])
    if (
        "package: name='com.darmalton.pharmacy.review'" not in info
        or "application-debuggable" in info
    ):
        raise RuntimeError("Incorrect application identity or build mode.")
    verify_jar = run([shutil.which("jarsigner") or "jarsigner", "-verify", aab])
    if "jar verified." not in verify_jar.lower():
        raise RuntimeError("Android bundle signature was not verified.")
    assets = root / "mobile/assets"
    required = [
        *sorted((assets / "stitch").glob("*.webp")),
        assets / "branding/google-g.png",
        assets / "fonts/StitchSymbols.ttf",
        *[
            assets / "fonts" / ("Vazirmatn-" + weight + ".ttf")
            for weight in ("Regular", "Medium", "SemiBold", "Bold")
        ],
    ]
    manifest = {}
    for f in (apk, aab):
        with ZipFile(f) as z:
            names = z.namelist()
            actual = {
                n.split("/flutter_assets/assets/", 1)[1]: n
                for n in names
                if "/flutter_assets/assets/" in n and not n.endswith("/")
            }
            wanted = {p.relative_to(assets).as_posix(): p for p in required}
            if set(actual) != set(wanted):
                raise RuntimeError(
                    f"Unexpected or missing Flutter application assets in {f.name}"
                )
            # Flutter subsets icon families in optimized builds.
            symbols = "fonts/StitchSymbols.ttf"
            shipped_symbols = z.read(actual[symbols])
            if not shipped_symbols.startswith(b"\0\1\0\0"):
                raise RuntimeError("Missing TrueType data for Material Symbols.")
            if any(
                z.read(actual[k]) != path.read_bytes()
                for k, path in wanted.items()
                if k != symbols
            ):
                raise RuntimeError("Artwork differs from the reviewed source files.")
            if any(
                n.endswith(
                    (
                        "kernel_blob.bin",
                        "journey.json",
                        "key.properties",
                        ".jks",
                        ".sqlite3",
                    )
                )
                for n in names
            ):
                raise RuntimeError("Unexpected development data in build.")
            if not any(n.endswith("/x86_64/libapp.so") for n in names):
                raise RuntimeError("Missing optimized x86_64 Flutter application.")
        manifest[f.name] = {
            "sha256": sha256(f.read_bytes()).hexdigest(),
            "bytes": f.stat().st_size,
            "customer_assets": len(required),
        }
    (out / "android-manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
