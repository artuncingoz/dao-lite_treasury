import { describe, it, expect } from 'vitest';
import { Cl } from '@stacks/transactions';

// simnet is provided by vitest-environment-clarinet
const accounts = simnet.getAccounts();
const deployer = accounts.get('deployer')!;
const w1 = accounts.get('wallet_1')!;
const w2 = accounts.get('wallet_2')!;

describe('DAO-lite: bootstrap + multisig pause', () => {
  it('bootstraps and pauses via multisig proposal', () => {
    // owners: deployer, w1, w2 | admin-threshold=2 | quorum=1 | pass-pct=51 | min-duration=10
    const boot = simnet.callPublicFn(
      'dao-lite',
      'bootstrap',
      [
        Cl.list([Cl.principal(deployer), Cl.principal(w1), Cl.principal(w2)]),
        Cl.uint(2),
        Cl.uint(1),
        Cl.uint(51),
        Cl.uint(10)
      ],
      deployer
    );
    expect(boot.result).toBeOk(Cl.uint(3)); // returns owner count

    // propose pause
    const p = simnet.callPublicFn('dao-lite', 'msig-propose-set-paused', [Cl.bool(true)], w1);
    expect(p.result).toBeOk(Cl.uint(1)); // proposal-id = 1

    // confirm by second owner
    const c = simnet.callPublicFn('dao-lite', 'msig-confirm', [Cl.uint(1)], w2);
    expect(c.result).toBeOk(Cl.uint(2));

    // execute
    const e = simnet.callPublicFn('dao-lite', 'msig-execute', [Cl.uint(1)], w1);
    expect(e.result).toBeOk(Cl.bool(true));

    // verify data-var updated
    const paused = simnet.getDataVar('dao-lite', 'paused');
    expect(paused).toStrictEqual(Cl.bool(true));
  });
});
