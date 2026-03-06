# AAR Verifier — Noir Circuit for Aztec

Zero-knowledge proof circuit for verifying [Agent Action Receipts (AAR)](https://github.com/Cyberweasel777/agent-action-receipt-spec) on Aztec.

## What This Proves

Given a signed AAR receipt as a **private input**, this circuit proves:

1. ✅ The receipt composition is valid (input/output hashes are bound to the receipt)
2. ✅ The agent's public key is in an authorized set
3. ✅ The timestamp is within an acceptable window

**Without revealing:**
- ❌ What the agent did (action type)
- ❌ What data was processed (input/output hashes)
- ❌ Which specific authorized agent acted
- ❌ The full receipt contents

## Use Cases

### Private DeFi Agent Verification
An agent manages a vault strategy → produces AAR receipts of each trade decision → Aztec contract verifies the agent followed the strategy rules without exposing the strategy.

### Cross-Agent Trust
Agent A delegates to Agent B → B's AAR receipt chain is verified in a private Aztec contract → A can trust B's work without seeing B's internals.

### Compliance Proofs
Regulated entity proves their agent acted within compliance boundaries without revealing the agent's full action history.

### Selective Disclosure
Prove a receipt is valid AND reveal only specific fields — e.g., prove an agent acted and reveal the action type, but keep the data private.

## Circuit Architecture

```
Private Inputs:
  - receipt_hash (32 bytes)     — SHA-256 of canonicalized receipt
  - input_hash (32 bytes)       — SHA-256 of action inputs
  - output_hash (32 bytes)      — SHA-256 of action outputs
  - agent_pubkey (32 bytes)     — Ed25519 public key
  - signature (64 bytes)        — Ed25519 signature
  - action_type_hash (32 bytes) — SHA-256 of action type string
  - agent_id_hash (32 bytes)    — SHA-256 of agent ID string
  - timestamp (u64)             — Unix timestamp

Public Inputs:
  - authorized_keys (4 × 32 bytes) — Authorized agent public keys
  - num_authorized (u32)            — Number of authorized agents
  - min_timestamp (u64)             — Earliest acceptable timestamp
  - max_timestamp (u64)             — Latest acceptable timestamp

Output:
  - bool: receipt is valid
```

## Building

```bash
# Install Noir
curl -L https://raw.githubusercontent.com/noir-lang/noirup/main/install | bash
noirup

# Compile
nargo compile

# Run tests
nargo test

# Generate proof
nargo prove

# Verify proof
nargo verify
```

## Integration with Aztec

This library circuit can be imported into Aztec contracts:

```noir
use aar_verifier::main as verify_aar;

#[aztec(private)]
fn execute_with_proof(receipt: AARReceiptProof) {
    let valid = verify_aar(
        receipt,
        storage.authorized_agents.read(),
        storage.num_agents.read(),
        context.timestamp() - 3600, // 1 hour window
        context.timestamp(),
    );
    assert(valid, "Invalid AAR receipt");
    
    // Proceed with private execution...
}
```

## Links

- [AAR Spec](https://github.com/Cyberweasel777/agent-action-receipt-spec)
- [AAR SDK (TypeScript)](https://www.npmjs.com/package/botindex-aar)
- [AAR SDK (Python)](https://pypi.org/project/botindex-aar/) *(coming soon)*
- [AAR Landing](https://aar.botindex.dev)
- [BotIndex API](https://botindex.dev)

## License

MIT
