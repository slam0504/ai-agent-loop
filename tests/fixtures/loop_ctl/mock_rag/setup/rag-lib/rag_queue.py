#!/usr/bin/env python3
import json
import os
import sys

mode = os.environ.get("MOCK_RAG_QUEUE_MODE", "count")
if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: rag_queue.py list")
    raise SystemExit(0)

if mode == "respect_args":
    arg_profile = None
    arg_corpus = None
    i = 1
    while i < len(sys.argv):
        tok = sys.argv[i]
        if tok == "--profile" and i + 1 < len(sys.argv):
            arg_profile = sys.argv[i + 1]
            i += 2
        elif tok == "--corpus-root" and i + 1 < len(sys.argv):
            arg_corpus = sys.argv[i + 1]
            i += 2
        else:
            i += 1
    exp_prof = os.environ.get("MOCK_EXPECT_ARG_PROFILE")
    if exp_prof and arg_profile != exp_prof:
        sys.stderr.write(f"mismatched --profile: {arg_profile}\n")
        raise SystemExit(7)
    exp_corp = os.environ.get("MOCK_EXPECT_ARG_CORPUS")
    if exp_corp and arg_corpus != exp_corp:
        sys.stderr.write(f"mismatched --corpus-root: {arg_corpus}\n")
        raise SystemExit(8)
    if arg_profile and ("nonexistent" in arg_profile or ((arg_profile.endswith(".json") or "/" in arg_profile) and not os.path.isfile(arg_profile))):
        sys.stderr.write("PROFILE_UNKNOWN: profile file not found\n")
        raise SystemExit(4)
    print(json.dumps({"ok": True, "role": "queue", "payload": {"pending_count": 0}}))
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
