# Security Considerations & Checklist

- [ ] **Bootstrap race**: run `bootstrap` **immediately** after deploy (ideally same block). Limit RPC exposure until then.
- [ ] **Admin multisig**: threshold ≥ 2 recommended; distribute owner keys.
- [ ] **Pause**: validate that `execute` is blocked when paused.
- [ ] **Whitelist**: verify only whitelisted principals receive transfers.
- [ ] **Quorum/Pass%**: set to appropriate values for your org size.
- [ ] **Treasury funding**: never leave large balances during testing.
- [ ] **SIP-010 compatibility**: confirm target token adheres to `transfer(amount, sender, recipient, memo)` signature.
- [ ] **Edge cases**: double-voting blocked; deadline checks; idempotent execution.
- [ ] **Recovery**: ensure owners can add/remove owners via multisig.
- [ ] **Monitoring**: index events and alert on admin actions & proposals.

## Known Limitations
- No early execution (must wait until deadline passes).
- One-person-one-vote; no delegation or weight.
- No upgradeability pattern is included; deploy new contract for upgrades.
