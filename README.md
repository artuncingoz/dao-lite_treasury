# DAO-lite Treasury (Stacks)

A compact governance + treasury system for Stacks built in Clarity.

## Highlights
- Members vote on **text** or **treasury transfer** proposals.
- Admin operations (membership/whitelist/threshold/pause) are controlled by a **multisig** of owners.
- Outbound transfers are limited to a **recipient whitelist**.
- **Emergency pause** freezes treasury executions.

## Contracts
- `contracts/dao-lite.clar` – the main protocol contract.
- `contracts/traits/sip010-trait.clar` – SIP-010 trait for fungible tokens.

## Tests
- `tests/dao-lite_test.ts` – unit tests for core logic and edge cases.
- `tests/integration_test.ts` – end-to-end happy-path flows.

## Scripts
- `scripts/deploy-testnet.ts`, `scripts/deploy-mainnet.ts` – deploy code.
- `scripts/initialize-contracts.ts` – one-shot bootstrap + initial config.

## Quick Start
1. Install: `npm i`
2. Run tests: `npx clarinet test`
3. Deploy to Testnet: `ts-node scripts/deploy-testnet.ts`
4. Initialize (same block preferred): `ts-node scripts/initialize-contracts.ts`

See `/docs/DEPLOYMENT.md` and `/docs/CONTRACT_GUIDE.md` for details.
