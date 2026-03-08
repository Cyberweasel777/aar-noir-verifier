use aztec::macros::events::event;

#[event]
pub struct AnchorEvent {
    pub proof_hash: Field,
    pub timestamp: u64,
    pub anchor_id: Field,
}

#[event]
pub struct VerifyEvent {
    pub proof_hash: Field,
    pub found: bool,
}
