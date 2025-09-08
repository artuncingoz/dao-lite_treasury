import { describe, it, expect } from 'vitest';
import { Cl } from '@stacks/transactions';

const accounts = simnet.getAccounts();
const deployer = accounts.get('deployer')!;
const owners = [deployer, accounts.get('wallet_1')!, accounts.get('wallet_2')!];
const memberA = accounts.get('wallet_3')!;
const recipient = accounts.get('wallet_4')!;

describe('DAO-lite: membership -> whitelist -> treasury transfer', () => {
  it('adds member, whitelists recipient, funds treasury, executes transfer', () => {
    // bootstrap (2-of-3 admin threshold)
    simnet.callPublicFn(
      'dao-lite',
      'bootstrap',
      [Cl.list(owners.map(Cl.principal)), Cl.uint(2), Cl.uint(1), Cl.uint(51), Cl.uint(10)],
      deployer
    );

    // add a member (role 1 = MEMBER)
    simnet.callPublicFn('dao-lite', 'add-member', [Cl.principal(memberA), Cl.uint(1)], owners[0]);
    const isMember = simnet.callReadOnlyFn('dao-lite', 'is-member', [Cl.principal(memberA)], memberA);
    expect(isMember.result).toBeOk(Cl.bool(true));

    // whitelist recipient
    simnet.callPublicFn('dao-lite', 'whitelist-add', [Cl.principal(recipient)], owners[0]);
    const w = simnet.callReadOnlyFn('dao-lite', 'is-whitelisted', [Cl.principal(recipient)], recipient);
    expect(w.result).toBeOk(Cl.bool(true));

    // fund contract with 50_000_000 uSTX (0.5 STX) from deployer
    // SDK exposes transfer helpers through simnet; if not present in your version,
    // you can also send STX via a simple auxiliary funding contract.
    simnet.transferSTX(50_000_000, deployer, Cl.contractPrincipal(simnet.deployer, 'dao-lite'));

    // member raises a transfer proposal to whitelisted recipient
    const prop = simnet.callPublicFn(
      'dao-lite',
      'propose-text',
      [Cl.stringUtf8('pay contributor'), Cl.uint(50_000_000), Cl.principal(recipient), Cl.uint(20)], // 20-block deadline
      memberA
    );
    expect(prop.result).toBeOk(); // proposal-id u1

    // vote yes by deployer and wallet_1 (reach quorum/pass-pct)
    simnet.callPublicFn('dao-lite', 'vote', [Cl.uint(1), Cl.bool(true)], owners[0]);
    simnet.callPublicFn('dao-lite', 'vote', [Cl.uint(1), Cl.bool(true)], owners[1]);

    // execute transfer
    const exec = simnet.callPublicFn('dao-lite', 'execute-transfer', [Cl.uint(1)], memberA);
    expect(exec.result).toBeOk(Cl.bool(true));

    // check STX moved to recipient
    const assets = simnet.getAssetsMap();
    expect(assets.get('STX')?.get(recipient)).toBeGreaterThan(0);
  });
});
