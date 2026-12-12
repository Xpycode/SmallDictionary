#!/usr/bin/env python3
"""Build a verified offline WordInfo candidate and promote only within the size budget."""
import argparse
import gzip
import hashlib
from pathlib import Path
import shutil
import tempfile

from wordinfo.convert import build
from wordinfo.sources import verified_sources

ROOT = Path(__file__).resolve().parents[1]
CANDIDATE = ROOT / "04_Exports/WordInfo/WordInfo.candidate.sqlite3"
BUNDLE = ROOT / "01_Project/SmallDictionary/Resources/WordInfo.sqlite3"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--verify-sample", action="store_true", help="print trial comparison (always checked)")
    args = parser.parse_args()
    inputs = verified_sources(args.manifest)
    CANDIDATE.parent.mkdir(parents=True, exist_ok=True)
    build(inputs, CANDIDATE, verbose=args.verify_sample)
    with CANDIDATE.open("rb") as source, tempfile.TemporaryFile() as output:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
        source.seek(0)
        with gzip.GzipFile(fileobj=output, mode="wb", compresslevel=9, mtime=0) as compressed:
            shutil.copyfileobj(source, compressed)
        size = CANDIDATE.stat().st_size
        packed = output.tell()
    print(f"{CANDIDATE}: sha256={digest} indexed={size} gzip={packed} bytes")
    # Stop at 10% above either approximate trial estimate, retaining the candidate.
    if size > 35_200_000 or packed > 14_300_000:
        raise SystemExit("Material growth above +32 MB / +13 MB compressed. Bundle unchanged.")
    with tempfile.TemporaryDirectory(dir=BUNDLE.parent) as tmp:
        stage = Path(tmp) / BUNDLE.name
        shutil.copyfile(CANDIDATE, stage)
        with stage.open("rb") as source:
            if hashlib.file_digest(source, "sha256").hexdigest() != digest:
                raise ValueError("Candidate changed during promotion")
        stage.replace(BUNDLE)
    print(f"Installed {BUNDLE}")


if __name__ == "__main__":
    main()
