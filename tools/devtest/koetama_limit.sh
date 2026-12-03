#!/bin/sh
# Dev only: the test Koetama with a higher token limit (the user, 2026-11-21: "raise the token limit to 2x the amount
# on your koetama" - its own default for a run, 5,000,000 in and 500,000 out, was used up 22 minutes into a long run,
# and every villager stood still from then on). The harness (Proximity Comms' tools/devtest/run.sh) starts "$KOETAMA"
# with its own arguments: this stands in for it and adds --llm-limit. KOETAMA_REAL: the build; KOETAMA_LLM_LIMIT: IN,OUT.
exec "${KOETAMA_REAL:-$HOME/Projects/koetama/app/target/debug/koetama.exe}" "$@" --llm-limit "${KOETAMA_LLM_LIMIT:-10000000,1000000}"
