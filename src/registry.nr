mod events;

use aztec::macros::aztec;
use crate::events::{AnchorEvent, VerifyEvent};
use crate::main::{AARReceiptProof, PublicKey, main as verify_aar};

#[aztec]
pub contract AARRegistry {
    use aztec::{
        macros::{
            functions::{initializer, only_self, view},
            notes::note,
            storage::storage,
        },
        messages::message_delivery::MessageDelivery,
        protocol_types::address::AztecAddress,
        state_vars::{Map, PublicMutable, SinglePrivateMutable},
    };

    #[note]
    struct AnchorMeta {
        block_number: u64,
        timestamp: u64,
        anchor_id: Field,
    }

    #[storage]
    struct Storage<Context> {
        // Private notes keyed by proof hash.
        anchors: Map<Field, SinglePrivateMutable<AnchorMeta, Context>, Context>,
        // Public index for membership checks from public functions.
        anchor_exists: Map<Field, PublicMutable<bool, Context>, Context>,
        receipt_count: PublicMutable<u64, Context>,
    }

    #[aztec(public)]
    #[initializer]
    fn constructor() {
        self.storage.receipt_count.write(0);
    }

    #[aztec(private)]
    fn anchor_receipt(
        receipt: AARReceiptProof,
        proof_hash: Field,
        authorized_keys: [PublicKey; 4],
        num_authorized: u32,
        min_timestamp: u64,
        max_timestamp: u64,
        anchor_id: Field,
    ) -> Field {
        assert(num_authorized > 0, "empty_authorized_set");
        assert(num_authorized <= 4, "authorized_set_too_large");
        assert(min_timestamp <= max_timestamp, "invalid_timestamp_window");
        assert(anchor_id != 0, "anchor_id_zero");
        assert(proof_hash != 0, "proof_hash_zero");

        let is_valid = verify_aar(
            receipt,
            authorized_keys,
            num_authorized,
            min_timestamp,
            max_timestamp,
        );
        assert(is_valid, "invalid_aar_receipt");

        let anchor_timestamp = self.context.timestamp();
        let anchor_block = self.context.block_number() as u64;
        let meta = AnchorMeta {
            block_number: anchor_block,
            timestamp: anchor_timestamp,
            anchor_id,
        };

        self
            .storage
            .anchors
            .at(proof_hash)
            .initialize(meta, self.msg_sender())
            .deliver(MessageDelivery.ONCHAIN_CONSTRAINED);

        self.enqueue_self._record_anchor_index(proof_hash, anchor_timestamp, anchor_id);

        self.emit(AnchorEvent { proof_hash, timestamp: anchor_timestamp, anchor_id }).deliver_to(
            self.msg_sender(),
            MessageDelivery.ONCHAIN_UNCONSTRAINED,
        );

        proof_hash
    }

    #[aztec(public)]
    #[only_self]
    fn _record_anchor_index(proof_hash: Field, timestamp: u64, anchor_id: Field) {
        let already = self.storage.anchor_exists.at(proof_hash).read();
        assert(!already, "proof_already_anchored");

        self.storage.anchor_exists.at(proof_hash).write(true);
        let current = self.storage.receipt_count.read();
        self.storage.receipt_count.write(current + 1);

        self.emit(AnchorEvent { proof_hash, timestamp, anchor_id });
    }

    #[aztec(public)]
    #[view]
    fn verify_receipt(proof_hash: Field) -> bool {
        let found = self.storage.anchor_exists.at(proof_hash).read();
        self.emit(VerifyEvent { proof_hash, found });
        found
    }

    #[aztec(public)]
    #[view]
    fn get_receipt_count() -> u64 {
        self.storage.receipt_count.read()
    }
}
