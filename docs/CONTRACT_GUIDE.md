# CONTRACT GUIDE

## Roles
- **Owners (Admin Multisig):** maintain whitelist, membership, threshold, and pause via `msig-*` functions.
- **Members:** may create proposals and vote.

## Admin Flow
1. `msig-propose-*` to create an action (auto-confirms by proposer).
2. Other owners call `msig-confirm(id)`.
3. Any owner calls `msig-execute(id)` to apply the change.

### Actions
- `msig-propose-set-paused(bool)` → emergency pause toggle.
- `msig-propose-add/remove-owner(principal)`
- `msig-propose-set-threshold(uint)`
- `msig-propose-add/remove-member(principal)`
- `msig-propose-add/remove-whitelist(principal)`

## Member (Governance) Flow
1. Create proposal:
   - Text: `propose-text(description, duration)`
   - STX: `propose-transfer-stx(recipient, amount, description, duration)`
   - SIP-010: `propose-transfer-sip10(token, recipient, amount, description, duration)`
2. Vote: `vote(id, support)` (one vote per member)
3. Execute after deadline if passed: `execute(id)`

## Parameters
- `quorum-min` – minimum total votes (YES+NO).
- `pass-pct` – percentage YES required (0–100).
- `min-duration` – minimum blocks proposals must be open.

## Pause Behavior
- When `paused = true`, `execute(id)` reverts for transfer or text proposals. Admin `msig-*` remains available.

## Treasury
- Holds STX natively. To hold SIP-010 tokens, send tokens to the contract principal, then proposals can execute outbound transfers via token `transfer`.
- Transfers execute under `as-contract`, so the **treasury must hold the assets** before execution.

## Security Notes
- **Bootstrap must occur immediately after deploy.** Preferably in the same block.
- Only **whitelisted** recipients can be used in transfer proposals.
- Execution requires proposal deadline to pass *and* quorum + pass-pct to be met.
