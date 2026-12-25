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
    parser.add_argument("--candidate-only", type=Path, metavar="OUTPUT",
                        help="write only to a new file, without promotion")
    args = parser.parse_args()
    candidate = args.candidate_only or CANDIDATE
    if args.candidate_only:
        if candidate.exists() or candidate.is_symlink():
            raise FileExistsError(candidate)
        # Protect the entire resource tree, including aliased directories
        # and case variants on macOS, even if the bundle file is absent.
        resources = str(BUNDLE.parent.resolve()).casefold()
        for path in (candidate.absolute(), candidate.resolve()):
            if any(str(parent.resolve()).casefold() == resources for parent in path.parents):
                raise ValueError("Candidate cannot be inside bundled resources")
    inputs = verified_sources(args.manifest)
    candidate.parent.mkdir(parents=True, exist_ok=True)
    if args.candidate_only:
        with tempfile.TemporaryDirectory(dir=candidate.parent) as tmp:
            stage = Path(tmp) / "candidate.db"
            build(inputs, stage, verbose=args.verify_sample)
            # Atomic publication fails if another writer took this path during conversion.
            candidate.hardlink_to(stage)
    else:
        build(inputs, candidate, verbose=args.verify_sample)
    with candidate.open("rb") as source, tempfile.TemporaryFile() as output:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
        source.seek(0)
        with gzip.GzipFile(fileobj=output, mode="wb", compresslevel=9, mtime=0) as compressed:
            shutil.copyfileobj(source, compressed)
        size = candidate.stat().st_size
        packed = output.tell()
    print(f"{candidate}: sha256={digest} indexed={size} gzip={packed} bytes")
    # Approved 2026-12-12 limits for the complete indexed dataset and gzip.
    if size > 50_000_000 or packed > 20_000_000:
        raise SystemExit("Above approved +50 MB / +20 MB compressed. Bundle unchanged.")
    if args.candidate_only:
        return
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
