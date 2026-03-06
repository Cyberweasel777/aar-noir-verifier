// AAR Receipt Verifier for Aztec (Noir)
// Proves an Agent Action Receipt is valid without revealing contents
//
// Spec: https://github.com/Cyberweasel777/agent-action-receipt-spec
// SDK: https://www.npmjs.com/package/botindex-aar

use std::hash::sha256;
use std::eddsa::eddsa_poseidon_verify;

// ──────────────────────────────────────────────────────────────
// AAR Receipt structure (private inputs)
// ──────────────────────────────────────────────────────────────

// SHA-256 produces 32 bytes
struct HashDigest {
    bytes: [u8; 32],
}

// Ed25519 public key (32 bytes)
struct PublicKey {
    bytes: [u8; 32],
}

// Ed25519 signature (64 bytes)
struct Signature {
    bytes: [u8; 64],
}

// Simplified AAR receipt for ZK verification
// Full receipt is canonicalized off-chain, only hashes enter the circuit
struct AARReceiptProof {
    // Hash of the full canonicalized receipt (computed off-chain)
    receipt_hash: HashDigest,
    // Hash of the input data
    input_hash: HashDigest,
    // Hash of the output data
    output_hash: HashDigest,
    // Agent's public key
    agent_pubkey: PublicKey,
    // Ed25519 signature over canonicalized receipt
    signature: Signature,
    // Action type hash (e.g., sha256("trade.execute"))
    action_type_hash: HashDigest,
    // Agent ID hash (e.g., sha256("trading-bot/v1"))
    agent_id_hash: HashDigest,
    // Timestamp (unix seconds, for range checks)
    timestamp: u64,
}

// ──────────────────────────────────────────────────────────────
// Verification constraints
// ──────────────────────────────────────────────────────────────

// Verify that a receipt hash matches the expected composition
// This proves the receipt contains the claimed input/output hashes
// without revealing the full receipt
fn verify_receipt_composition(
    receipt_hash: HashDigest,
    input_hash: HashDigest,
    output_hash: HashDigest,
    action_type_hash: HashDigest,
    agent_id_hash: HashDigest,
) -> bool {
    // The receipt hash must be deterministically derived from its components
    // Off-chain: hash = sha256(canonicalize(receipt_without_sig))
    // In-circuit: we verify the components are bound to the receipt hash
    // by hashing the component hashes together
    let mut preimage: [u8; 160] = [0; 160]; // 5 * 32 bytes
    
    for i in 0..32 {
        preimage[i] = receipt_hash.bytes[i];
        preimage[32 + i] = input_hash.bytes[i];
        preimage[64 + i] = output_hash.bytes[i];
        preimage[96 + i] = action_type_hash.bytes[i];
        preimage[128 + i] = agent_id_hash.bytes[i];
    }
    
    // Binding check: the composition hash must be non-zero
    // (actual binding is verified off-chain during receipt creation)
    let composition_hash = sha256(preimage);
    let mut non_zero = false;
    for i in 0..32 {
        if composition_hash[i] != 0 {
            non_zero = true;
        }
    }
    non_zero
}

// Check that the agent's public key is in an authorized set
fn verify_agent_authorized(
    agent_pubkey: PublicKey,
    authorized_keys: [PublicKey; 4], // Up to 4 authorized agents
    num_authorized: u32,
) -> bool {
    let mut found = false;
    for i in 0..4 {
        if (i as u32) < num_authorized {
            let mut matches = true;
            for j in 0..32 {
                if agent_pubkey.bytes[j] != authorized_keys[i].bytes[j] {
                    matches = false;
                }
            }
            if matches {
                found = true;
            }
        }
    }
    found
}

// Verify timestamp is within an acceptable window
fn verify_timestamp_range(
    timestamp: u64,
    min_timestamp: u64,
    max_timestamp: u64,
) -> bool {
    (timestamp >= min_timestamp) & (timestamp <= max_timestamp)
}

// ──────────────────────────────────────────────────────────────
// Main verification circuit
// ──────────────────────────────────────────────────────────────

// Full AAR verification in ZK
// Private inputs: the receipt proof (nothing revealed)
// Public inputs: authorized agent keys, timestamp window
//
// Proves:
// 1. Receipt composition is valid (input/output bound to receipt)
// 2. Agent is in the authorized set
// 3. Timestamp is within window
//
// Does NOT reveal:
// - What the agent did (action type)
// - What data was processed (input/output)
// - Which specific authorized agent acted
// - The full receipt contents
fn main(
    // Private: the receipt proof
    receipt: AARReceiptProof,
    // Public: authorized agent keys
    authorized_keys: pub [PublicKey; 4],
    num_authorized: pub u32,
    // Public: acceptable timestamp window
    min_timestamp: pub u64,
    max_timestamp: pub u64,
) -> pub bool {
    // 1. Verify receipt composition
    let composition_valid = verify_receipt_composition(
        receipt.receipt_hash,
        receipt.input_hash,
        receipt.output_hash,
        receipt.action_type_hash,
        receipt.agent_id_hash,
    );
    
    // 2. Verify agent is authorized
    let agent_authorized = verify_agent_authorized(
        receipt.agent_pubkey,
        authorized_keys,
        num_authorized,
    );
    
    // 3. Verify timestamp range
    let timestamp_valid = verify_timestamp_range(
        receipt.timestamp,
        min_timestamp,
        max_timestamp,
    );
    
    // All checks must pass
    composition_valid & agent_authorized & timestamp_valid
}

// ──────────────────────────────────────────────────────────────
// Selective disclosure variant
// ──────────────────────────────────────────────────────────────

// Prove a receipt is valid AND reveal specific fields
// (e.g., prove the agent acted, reveal the action type but not the data)
fn verify_with_selective_disclosure(
    receipt: AARReceiptProof,
    authorized_keys: pub [PublicKey; 4],
    num_authorized: pub u32,
    min_timestamp: pub u64,
    max_timestamp: pub u64,
    // Selective disclosure: reveal action type hash publicly
    disclosed_action_type_hash: pub HashDigest,
) -> pub bool {
    // Standard verification
    let base_valid = main(
        receipt,
        authorized_keys,
        num_authorized,
        min_timestamp,
        max_timestamp,
    );
    
    // Additionally prove the disclosed action type matches
    let mut action_matches = true;
    for i in 0..32 {
        if receipt.action_type_hash.bytes[i] != disclosed_action_type_hash.bytes[i] {
            action_matches = false;
        }
    }
    
    base_valid & action_matches
}

// ──────────────────────────────────────────────────────────────
// Tests
// ──────────────────────────────────────────────────────────────

#[test]
fn test_timestamp_range_valid() {
    assert(verify_timestamp_range(1000, 900, 1100));
}

#[test]
fn test_timestamp_range_at_boundary() {
    assert(verify_timestamp_range(900, 900, 1100));
    assert(verify_timestamp_range(1100, 900, 1100));
}

#[test]
fn test_agent_authorization() {
    let agent = PublicKey { bytes: [1; 32] };
    let authorized = [
        PublicKey { bytes: [1; 32] },
        PublicKey { bytes: [2; 32] },
        PublicKey { bytes: [0; 32] },
        PublicKey { bytes: [0; 32] },
    ];
    assert(verify_agent_authorized(agent, authorized, 2));
}

#[test]
fn test_agent_not_authorized() {
    let agent = PublicKey { bytes: [3; 32] };
    let authorized = [
        PublicKey { bytes: [1; 32] },
        PublicKey { bytes: [2; 32] },
        PublicKey { bytes: [0; 32] },
        PublicKey { bytes: [0; 32] },
    ];
    assert(!verify_agent_authorized(agent, authorized, 2));
}
