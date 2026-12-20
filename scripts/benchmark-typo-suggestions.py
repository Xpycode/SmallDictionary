#!/usr/bin/env python3
"""Compile unchanged Swift production sources and retain bounded TS-3 evidence."""
import datetime
import hashlib
import json
import math
from pathlib import Path
import statistics
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "04_Exports/TypoSuggestions/Wave3/Benchmark"
DB = ROOT / "01_Project/SmallDictionary/Resources/Dictionary.sqlite3"
CORPUS = ROOT / "04_Exports/UIFollowUp/TypoSpike/cases.json"
SOURCE_ROOT = ROOT / "01_Project/SmallDictionary"
SOURCES = [SOURCE_ROOT / part for part in (
    "Services/PersonalDictionaryStore.swift", "Services/DictionaryStore.swift", "Services/DictionaryModels.swift",
    "Services/SpellingSuggestions.swift", "Services/Fold.swift",
    "ViewModels/LookupViewModel.swift", "Views/LookupPresentation.swift")]
SOURCES += [ROOT / "scripts/typo-benchmark.swift"]

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def stats(values):
    values = sorted(values)
    return {"samples": len(values), "median_ms": statistics.median(values),
            "p95_ms": values[math.ceil(len(values) * .95) - 1], "maximum_ms": max(values)}

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    meta = {"started_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "db_path": str(DB), "db_bytes": DB.stat().st_size, "db_sha256_before": sha(DB),
            "corpus_sha256": sha(CORPUS), "sources": {str(p): sha(p) for p in SOURCES}}
    expected_hash = json.loads((CORPUS.parent / "metadata.json").read_text())["db_sha256_before"]
    assert meta["db_sha256_before"] == expected_hash, "Database differs from spike"
    for label, command in {
        "hardware": ["system_profiler", "SPHardwareDataType"],
        "os": ["sw_vers"], "swift": ["xcrun", "swiftc", "--version"]}.items():
        meta[label] = subprocess.check_output(command, text=True)
    compile_command = ["xcrun", "swiftc", "-swift-version", "6", "-Onone", "-g",
                       "-target", "arm64-apple-macos15.0", "-module-cache-path", str(OUT / "ModuleCache"),
                       "-parse-as-library", *map(str, SOURCES), "-o", str(OUT / "typo-benchmark")]
    run_command = [str(OUT / "typo-benchmark"), str(DB), str(CORPUS), str(OUT / "raw.json")]
    meta["compile_command"] = compile_command
    meta["run_command"] = run_command
    with (OUT / "run.log").open("w") as log:
        for command in [compile_command, run_command]:
            log.write(json.dumps(command) + "\n"); log.flush()
            result = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, timeout=180)
            log.write(f"exit_status={result.returncode}\n"); log.flush()
            result.check_returncode()
    meta["db_sha256_after"] = sha(DB)
    meta["binary_sha256"] = sha(OUT / "typo-benchmark")
    meta["finished_utc"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    (OUT / "metadata.json").write_text(json.dumps(meta, indent=2) + "\n")
    raw = json.loads((OUT / "raw.json").read_text())
    summary = {"eligible_queries": len({s["query"] for s in raw["samples"] if s["eligibleNoMatch"]}),
               "parity_failures": [s for s in raw["samples"] if not s["parity"]],
               "deadline_count_all_samples": sum(s["deadlineObserved"] for s in raw["samples"]),
               "debounce": stats(raw["debounceMS"]),
               "connection_setup": stats([s["connectionMS"] for s in raw["samples"] if "connectionMS" in s])}
    for mode in ["connection-cold", "warm"]:
        selected = [s for s in raw["samples"] if s["mode"] == mode and s["eligibleNoMatch"]]
        summary[mode] = {field: stats([s[field] for s in selected]) for field in
                         ["ordinaryAndDispatchMS", "candidateThroughReturnMS", "candidateThroughLastCheckMS", "totalLookupMS"]}
        summary[mode]["timeouts"] = sum(s["deadlineObserved"] for s in selected)
    summary["passed"] = (summary["eligible_queries"] >= 20 and not summary["parity_failures"]
                         and summary["deadline_count_all_samples"] == 0
                         and meta["db_sha256_after"] == meta["db_sha256_before"]
                         and all(summary[m]["candidateThroughReturnMS"]["p95_ms"] <= 50 for m in ["connection-cold", "warm"]))
    (OUT / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))
    return 0 if summary["passed"] else 1

if __name__ == "__main__":
    sys.exit(main())
