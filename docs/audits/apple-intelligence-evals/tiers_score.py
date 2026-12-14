"""Scores the on-device runs of tiers.swift against the server's stored outputs.

Usage: python3 tiers_score.py <dir>   (the scratchpad dir holding inputs and out-*.jsonl)

Every score is mechanical, so neither the developer nor the athlete grades it:
- faithful: every number written appears in the input (rounding tolerated);
- agreement: the on-device verdict / tone equals the server's;
- meals: foods found among the athlete's confirmed ones, and total grams against theirs.
"""
import json
import re
import statistics
import sys
import unicodedata
from pathlib import Path

DIR = Path(sys.argv[1])
NUMBER = re.compile(r"\d+(?:[.,]\d+)?")


def load_jsonl(name):
    path = DIR / name
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines() if line.startswith("{")]


def numbers(text):
    return [float(n.replace(",", ".")) for n in NUMBER.findall(text)]


def source_numbers(text):
    found = set()
    for value in numbers(text):
        found.update({value, round(value), round(value, 1), round(value, 2)})
    return found


def invented(written, source):
    """Numbers written that the input does not hold. Small counts (1-10) are words like « 2 séances »."""
    allowed = source_numbers(source)
    return [n for n in numbers(written) if n > 10 and n not in allowed and round(n) not in allowed]


def texts(value):
    if isinstance(value, str):
        return [value]
    if isinstance(value, list):
        return [t for item in value for t in texts(item)]
    if isinstance(value, dict):
        return [t for key, item in value.items() if key not in ("job", "tone", "verdict") for t in texts(item)]
    return []


ENGLISH = re.compile(r"\b(the|and|your|with|session|you|this|was)\b", re.I)


def latency(rows):
    seconds = sorted(r["seconds"] for r in rows)
    if not seconds:
        return "n/a"
    p95 = seconds[min(len(seconds) - 1, int(len(seconds) * 0.95))]
    return f"median {statistics.median(seconds):.1f} s, p95 {p95:.1f} s"


def report_text_task(name, runs, inputs_by_id, source_of, server_of):
    ok = [r for r in runs if "output" in r]
    errors = len(runs) - len(ok)
    device_invented = sum(1 for r in ok if invented(" ".join(texts(r["output"])), source_of(inputs_by_id[r["id"]])))
    english = sum(1 for r in ok if ENGLISH.search(" ".join(texts(r["output"]))))
    line = f"{name}: {len(ok)}/{len(runs)} answered ({errors} errors), {latency(ok)}; "
    line += f"invented a number in {device_invented}/{len(ok)}; English words in {english}/{len(ok)}"
    if server_of:
        server_invented = sum(
            1 for r in ok if invented(" ".join(texts(server_of(inputs_by_id[r["id"]]))), source_of(inputs_by_id[r["id"]]))
        )
        line += f"; server on the same input invented in {server_invented}/{len(ok)}"
    return line, ok


def fold(text):
    text = unicodedata.normalize("NFD", text.lower())
    return "".join(c for c in text if unicodedata.category(c) != "Mn")


def words(text):
    return {w for w in re.findall(r"[a-z]+", fold(text)) if len(w) > 3}


def main():
    out = []
    compliance = {i["id"]: i for i in json.loads((DIR / "compliance-inputs.json").read_text())}
    nutrition = {i["date"]: i for i in json.loads((DIR / "nutrition-inputs.json").read_text())}

    judged = load_jsonl("out-compliance-judge.jsonl")
    line, ok = report_text_task("compliance-judge", judged, compliance, lambda i: i["facts"], None)
    agree = sum(1 for r in ok if r["output"]["verdict"] == compliance[r["id"]]["serverVerdict"])
    gaps = [abs(r["output"]["complianceScore"] - (compliance[r["id"]]["serverScore"] or 0)) for r in ok]
    out.append(line + f"; verdict = server's in {agree}/{len(ok)}; score gap median {statistics.median(gaps) if gaps else 'n/a'}")

    worded = load_jsonl("out-compliance-word.jsonl")
    line, _ = report_text_task("compliance-word", worded, compliance, lambda i: i["facts"], None)
    out.append(line)

    read = load_jsonl("out-nutrition.jsonl")
    line, ok = report_text_task(
        "nutrition", read, nutrition, lambda i: i["prompt"], lambda i: {k: v for k, v in i["server"].items() if k != "flaggedEntries"}
    )
    tone = sum(1 for r in ok if r["output"]["verdict"]["tone"] == nutrition[r["id"]]["server"]["verdict"]["tone"])
    out.append(line + f"; tone = server's in {tone}/{len(ok)}")

    reference = {m["label"]: m for m in json.loads((DIR / "meal-ref.json").read_text())}
    meals = load_jsonl("out-meal.jsonl")
    recall, precision, gram_errors = [], [], []
    for r in meals:
        if "output" not in r:
            continue
        ref = reference[r["id"]]["foods"]
        got = [f for d in r["output"]["dishes"] for f in d["foods"]]
        found = sum(1 for name, _, _ in ref if any(words(name) & words(f["searchName"]) for f in got))
        real = sum(1 for f in got if any(words(name) & words(f["searchName"]) for name, _, _ in ref))
        recall.append(found / len(ref))
        precision.append(real / len(got) if got else 0)
        ref_grams = sum(g for _, g, _ in ref)
        gram_errors.append(abs(sum(f["grams"] for f in got) - ref_grams) / ref_grams)
    if recall:
        out.append(
            f"meal: {len(recall)}/{len(meals)} answered, {latency([r for r in meals if 'output' in r])}; "
            f"foods found {statistics.mean(recall):.0%} of the athlete's, {statistics.mean(precision):.0%} of its foods real; "
            f"total grams off by median {statistics.median(gram_errors):.0%}, within 20 % in "
            f"{sum(1 for e in gram_errors if e <= 0.2)}/{len(gram_errors)}"
        )
    print("\n".join(out))


if __name__ == "__main__":
    main()
