import json
import os
import sys

if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: python -m agent_context.memory_lifecycle.cli")
    raise SystemExit(0)

mode = os.environ.get("MOCK_AC_MODE", "ok")
if mode == "fail":
    print(json.dumps({"ok": False, "error": {"code": "PARSE_ERROR", "message": "corrupt fixture"}}))
    raise SystemExit(3)
if mode == "bad_json":
    print("not-json")
    raise SystemExit(0)

fixture_path = None
for i, tok in enumerate(sys.argv):
    if tok == "--memory-fixture" and i + 1 < len(sys.argv):
        fixture_path = sys.argv[i + 1]
        break

if not fixture_path or not os.path.isfile(fixture_path):
    print(json.dumps({"ok": False, "error": {"code": "RESOURCE_UNAVAILABLE", "message": "missing fixture"}}))
    raise SystemExit(2)

with open(fixture_path, "r", encoding="utf-8") as fh:
    data = json.load(fh)

entries = data.get("entries", [])
stale = [e for e in entries if e.get("stale")]
conflicts = [e for e in entries if e.get("conflict")]
drafts = [e for e in entries if e.get("draft")]

print(
    json.dumps(
        {
            "ok": True,
            "mode": "dry-run-readonly",
            "total_entries": len(entries),
            "stale_candidates": stale,
            "conflicts": conflicts,
            "draft_candidates": drafts,
        }
    )
)
raise SystemExit(0)
