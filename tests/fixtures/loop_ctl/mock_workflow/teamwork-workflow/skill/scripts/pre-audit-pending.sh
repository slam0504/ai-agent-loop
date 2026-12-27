#!/usr/bin/env bash
set -euo pipefail
mode="${MOCK_PENDING_MODE:-count}"
ARG_PROFILE=""
ARG_CORPUS_ROOT=""
ARG_STAGING_DIR=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --profile)
      ARG_PROFILE="${2:-}"
      shift 2
      ;;
    --corpus-root)
      ARG_CORPUS_ROOT="${2:-}"
      shift 2
      ;;
    --staging-dir)
      ARG_STAGING_DIR="${2:-}"
      shift 2
      ;;
    --rag-queue)
      shift 2
      ;;
    --json)
      shift
      ;;
    *)
      shift
      ;;
  esac
done

case "$mode" in
  respect_env_and_args)
    if [ -n "${MOCK_EXPECT_ARG_PROFILE:-}" ] && [ "$ARG_PROFILE" != "$MOCK_EXPECT_ARG_PROFILE" ]; then
      printf 'missing or mismatched --profile arg: %s\n' "$ARG_PROFILE" >&2
      exit 7
    fi
    if [ -n "${MOCK_EXPECT_ENV_PROFILE:-}" ] && [ "${WORKFLOW_RAG_PROFILE:-}" != "$MOCK_EXPECT_ENV_PROFILE" ]; then
      printf 'missing or mismatched WORKFLOW_RAG_PROFILE env\n' >&2
      exit 8
    fi
    if [ -n "${MOCK_EXPECT_ARG_CORPUS:-}" ] && [ "$ARG_CORPUS_ROOT" != "$MOCK_EXPECT_ARG_CORPUS" ]; then
      printf 'missing or mismatched --corpus-root arg: %s\n' "$ARG_CORPUS_ROOT" >&2
      exit 9
    fi
    if [ -n "${MOCK_EXPECT_ENV_CORPUS:-}" ] && [ "${WORKFLOW_RAG_CORPUS_ROOT:-}" != "$MOCK_EXPECT_ENV_CORPUS" ]; then
      printf 'missing or mismatched WORKFLOW_RAG_CORPUS_ROOT env\n' >&2
      exit 10
    fi
    eff_profile="${ARG_PROFILE:-${WORKFLOW_RAG_PROFILE:-}}"
    case "$eff_profile" in
      *nonexistent*)
        printf '{"gate":"pending-surface","ok":true,"state":"unknown","pending_count":null,"reason":"exit_4","line":"Pending RAG Approvals: unknown (exit_4)"}\n'
        exit 0
        ;;
    esac
    if [ -n "$eff_profile" ] && [ ! -f "$eff_profile" ]; then
      case "$eff_profile" in
        *.json|*/*)
          printf '{"gate":"pending-surface","ok":true,"state":"unknown","pending_count":null,"reason":"exit_4","line":"Pending RAG Approvals: unknown (exit_4)"}\n'
          exit 0
          ;;
      esac
    fi
    printf '{"gate":"pending-surface","ok":true,"state":"zero","pending_count":0,"reason":null,"line":"Pending RAG Approvals: 0"}\n'
    exit 0
    ;;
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
