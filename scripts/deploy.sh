#!/usr/bin/env bash
set -euo pipefail

NETWORK="${NETWORK:-sandbox}" # sandbox | testnet
DEPLOYER="${DEPLOYER:-accounts:test0}"
ARTIFACT_PATH="${ARTIFACT_PATH:-}"
CONSTRUCTOR_ARGS="${CONSTRUCTOR_ARGS:-}"

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "error: required command not found: $1" >&2
    exit 1
  fi
}

require_cmd nargo
require_cmd aztec-wallet

if [[ "$NETWORK" != "sandbox" && "$NETWORK" != "testnet" ]]; then
  echo "error: NETWORK must be 'sandbox' or 'testnet'" >&2
  exit 1
fi

if [[ "$NETWORK" == "testnet" && "$DEPLOYER" == "accounts:test0" ]]; then
  echo "error: set DEPLOYER to a funded testnet account alias/address" >&2
  exit 1
fi

echo "Compiling Noir package..."
nargo compile

if [[ -z "$ARTIFACT_PATH" ]]; then
  ARTIFACT_PATH="$(ls target/*Registry*.json 2>/dev/null | head -n 1 || true)"
fi

if [[ -z "$ARTIFACT_PATH" || ! -f "$ARTIFACT_PATH" ]]; then
  echo "error: contract artifact not found." >&2
  echo "set ARTIFACT_PATH explicitly (example: target/<package>-AARRegistry.json)" >&2
  exit 1
fi

echo "Deploying artifact: $ARTIFACT_PATH"
echo "Network: $NETWORK"
echo "Deployer: $DEPLOYER"

deploy_cmd=(aztec-wallet deploy "$ARTIFACT_PATH" --from "$DEPLOYER")
if [[ -n "$CONSTRUCTOR_ARGS" ]]; then
  read -r -a parsed_args <<<"$CONSTRUCTOR_ARGS"
  deploy_cmd+=(--args "${parsed_args[@]}")
fi

set +e
deploy_output="$("${deploy_cmd[@]}" 2>&1)"
deploy_status=$?
set -e

echo "$deploy_output"

if [[ $deploy_status -ne 0 ]]; then
  echo "error: deployment command failed" >&2
  exit $deploy_status
fi

contract_address="$(echo "$deploy_output" | rg -o '0x[a-fA-F0-9]+' | head -n 1 || true)"
if [[ -n "$contract_address" ]]; then
  printf '%s\n' "$contract_address" > .registry-address
  echo "Saved deployed address to .registry-address: $contract_address"
else
  echo "warning: deploy output did not contain a contract address; .registry-address not written" >&2
fi
