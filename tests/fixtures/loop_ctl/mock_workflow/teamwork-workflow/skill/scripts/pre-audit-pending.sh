#!/usr/bin/env bash
set -euo pipefail
mode="${MOCK_PENDING_MODE:-count}"
case "$mode" in
  count)
    printf '{"gate":"pending-surface","ok":true,"state":"count","pending_count":2,"reason":null,"line":"Pending RAG Approvals: 2"}\n'
    exit 0
    ;;
  zero)
    printf '{"gate":"pending-surface","ok":true,"state":"zero","pending_count":0,"reason":null,"line":"Pending RAG Approvals: 0"}\n'
    exit 0
    ;;
  unavailable)
    printf '{"gate":"pending-surface","ok":true,"state":"unavailable","pending_count":null,"reason":"staging_dir_unavailable","line":"Pending RAG Approvals: unavailable"}\n'
    exit 0
    ;;
  unknown_exit)
    printf '{"gate":"pending-surface","ok":false}\n'
    exit 1
    ;;
  unknown_bad_json)
    printf 'NOT_VALID_JSON\n'
    exit 0
    ;;
  unknown_state)
    printf '{"gate":"pending-surface","ok":true,"state":"unknown","pending_count":null,"reason":"timeout","line":"Pending RAG Approvals: unknown (timeout)"}\n'
    exit 0
    ;;
  *)
    printf 'unknown mock mode\n' >&2
    exit 2
    ;;
esac
