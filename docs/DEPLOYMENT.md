# Deployment

## Prereqs
- Node 18+, `npm i`
- Clarinet (`brew install clarinet` or per docs)
- `.env` with:

DEPLOYER_KEY=...
DEPLOYER_ADDRESS=ST...
OWNER1=ST...
OWNER2=ST...
INIT_MEMBER=ST...
NETWORK=testnet # or mainnet

## Test

npx clarinet test

## Deploy

### Testnet

ts-node scripts/deploy-testnet.ts

### Mainnet

ts-node scripts/deploy-mainnet.ts

## Initialize (one-shot)

Immediately after deployment, run

ts-node scripts/initialize-contracts.ts

This calls `bootstrap(owners, threshold, quorum, passPct, minDur)` and demonstrates a sample multisig action.

## Post-Deploy Checklist
- Add initial **members** and **whitelisted** recipients via multisig actions.
- Fund the treasury (STX and/or SIP-010) by sending to `SP... .dao-lite` contract principal.
- Optionally adjust quorum/passPct/minDuration through a future upgrade or dedicated admin action.
