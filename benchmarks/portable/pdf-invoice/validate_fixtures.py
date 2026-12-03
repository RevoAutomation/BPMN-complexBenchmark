"""Validate fixed ZUGFeRD/Factur-X benchmark PDFs before setup."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def validate(pdf, jar):
    entry = {"file": pdf.name, "valid": False}
    try:
        entry["sha256"] = sha256(pdf)
        result = subprocess.run(
            ["java", "-jar", str(jar), "--action", "validate", "--source", str(pdf)],
            capture_output=True, timeout=120, check=False,
        )
        entry["exitCode"] = result.returncode
        report = ET.fromstring(result.stdout)
    except (OSError, subprocess.TimeoutExpired) as error:
        entry["error"] = str(error)
        return entry
    except ET.ParseError as error:
        entry["error"] = f"Unreadable Mustang report: {error}"
        entry["stderr"] = result.stderr.decode("utf-8", errors="replace")
        return entry

    summaries = {
        label: report.find(path)
        for label, path in (("overall", "summary"), ("pdf", "pdf/summary"), ("xml", "xml/summary"))
    }
    entry["status"] = {
        label: node.get("status") if node is not None else None
        for label, node in summaries.items()
    }
    entry["profile"] = report.findtext("xml/info/profile")
    version = report.find("xml/info/validator")
    entry["validatorVersion"] = version.get("version") if version is not None else None
    entry["messages"] = [
        {"severity": message.tag, "text": (message.text or "").strip(), **message.attrib}
        for message in report.findall(".//messages/*")
    ]
    entry["valid"] = (
        result.returncode == 0
        and report.tag == "validation"
        and bool(entry["profile"])
        and all(status == "valid" for status in entry["status"].values())
    )
    return entry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mustang-jar", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("pdfs", type=Path, nargs="*")
    parser.add_argument("--corpus-dir", type=Path, help="Directory of source PDFs")
    args = parser.parse_args()
    jar = args.mustang_jar.resolve()
    try:
        validator_digest = sha256(jar)
    except OSError as error:
        parser.error(str(error))

    if args.corpus_dir is not None and args.pdfs:
        parser.error("Provide either --corpus-dir or individual PDFs.")
    sources = args.corpus_dir.glob("*.pdf") if args.corpus_dir is not None else args.pdfs
    pdfs = sorted(path.resolve() for path in sources)
    if not pdfs:
        parser.error("Provide at least one source PDF.")
    if len(set(pdfs)) != len(pdfs) or any(path.suffix.lower() != ".pdf" for path in pdfs):
        parser.error("Provide each source PDF exactly once.")

    entries = []
    for pdf in pdfs:
        entry = validate(pdf, jar)
        entries.append(entry)
        print(f"{pdf.name}: {'valid' if entry['valid'] else 'failed'}", flush=True)

    passed = sum(entry["valid"] for entry in entries)
    report = {
        "validator": "Mustang CLI",
        "validatorSha256": validator_digest,
        "valid": passed == len(entries),
        "files": entries,
    }
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{passed}/{len(entries)} PDFs valid. Report: {args.report}", flush=True)
    return 0 if report["valid"] else 1


if __name__ == "__main__":
    sys.exit(main())
