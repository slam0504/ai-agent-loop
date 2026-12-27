#!/usr/bin/env python3
import json
import os
import sys

mode = os.environ.get("MOCK_RAG_QUEUE_MODE", "count")
if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: rag_queue.py list")
    raise SystemExit(0)

if mode == "count":
    print(json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": 3}}))
    raise SystemExit(0)
if mode == "zero":
    print(json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": 0}}))
    raise SystemExit(0)
if mode == "unavailable":
    print(json.dumps({"ok": False, "role": "queue", "payload": {"error": "STAGING_DIR_UNAVAILABLE"}}))
    raise SystemExit(1)
if mode == "unknown_fail":
    print(json.dumps({"ok": False, "role": "queue", "payload": {"error": "DB_CORRUPT"}}))
    raise SystemExit(3)
if mode == "unknown_bad_json":
    print("{broken")
    raise SystemExit(0)

raise SystemExit(2)
