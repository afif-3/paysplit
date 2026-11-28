# PaySplit — set-it-and-forget-it savings, powered by Reactive

**Track:** Reactive Omni Buildathon · *Set It and Forget It*
**Live loop:** Base Sepolia ⇄ Reactive Lasna (testnet)

PaySplit turns every deposit into an automatic savings plan. A user deposits
ETH into the PaySplit vault on Base Sepolia and — with **no keeper, no bot,
and no second transaction from the user** — a preset share of the deposit
(30% in the live demo) is swept to their savings address while the rest is
credited as spendable balance in the vault.

The automation is a genuine Reactive loop: the vault's `Deposited` event is
the trigger, a reactive contract on Reactive Lasna is the brain, and a
Reactive callback is the execution.

```
 Base Sepolia                     Reactive Lasna                  Base Sepolia
┌──────────────┐   Deposited    ┌──────────────────┐   callback   ┌──────────────┐
│ PaySplitVault│ ─────────────▶ │ PaySplitReactive │ ───────────▶ │ PaySplitVault│
│  deposit()   │   event        │  react()         │ executeSplit │  executeSplit│
└──────────────┘                └──────────────────┘              └──────────────┘
 user sends ONE tx              subscribed via the                 30% → savings
                                system contract                    70% → spendable
```

## Why this is "set it and forget it"

- **One rule, set once.** `setSplit(savings, bps)` stores the user's split
  rule on-chain (e.g. 30% to a cold wallet). It applies to every future
  deposit until changed.
- **One transaction per deposit.** The user only calls `deposit()`. The
  split executes itself seconds later via the Reactive callback.
- **No off-chain infrastructure.** No keeper network, no cron job, no
  server that can go down or be compromised. The Reactive Network itself
  watches the origin chain and delivers the callback.
- **Safety valves.** Deposits sit in `pending` until the callback lands;
  if the network were ever unavailable, a user can pull unsplit funds back
  with `withdrawPending()`. A late callback then splits only what is still
  pending — it can never double-spend a deposit.

## Contracts

| Contract | Chain | Role |
| --- | --- | --- |
| `PaySplitVault` (`src/PaySplitVault.sol`) | Base Sepolia (84532) | Holds deposits, stores split rules, executes splits on callback, serves withdrawals |
| `PaySplitReactive` (`src/PaySplitReactive.sol`) | Reactive Lasna (5318007) | Subscribes to the vault's `Deposited` events and requests the `executeSplit` callback |

Both contracts are built on the official
[`reactive-lib-omni`](https://github.com/Reactive-Network/reactive-lib-omni)
(`AbstractCallback` / `AbstractReactive`):

- The reactive contract subscribes in its constructor via the system
  contract (`0x8888888888888888888888888888888888888888`) and requests
  legacy-style callbacks with `requestCallbackV_1_0`, leaving the first
  payload argument as `address(0)` for the network to inject its address.
- The vault authenticates every callback with `onlyCallbackSender`, and
  the reactive contract only accepts `react()` calls from the system
  contract (`onlySystem`).
- The vault↔reactor address cycle (each needs the other's address at
  construction time) is solved with CREATE address prediction: both
  deployment nonces were read first, the vault's address was predicted,
  the reactor was deployed pointing at the prediction, and the vault was
  then deployed at exactly the predicted address.
- Billing follows the Reactive model: both contracts were funded with
  `depositTo()` (2 lREACT for the reactor via the system contract,
  0.005 ETH for the vault via the Base Sepolia callback proxy
  `0x476F44b11F5C942c58f4c8E3d0300E5710743585`). After the full live loop,
  both contracts' `debt()` read **0**.

## Live deployment (all testnet, all verifiable)

| Item | Value |
| --- | --- |
| PaySplitVault (Base Sepolia) | `0xf880f2C1F6c4629A029e2c60c8fa0f744cb93ff1` |
| PaySplitReactive (Lasna) | `0xdE4915f4D072bA20dB01A1A7F6f92c1D8c5a0433` |
| Demo user | `0xd2Ab0D39d137187C21D93F43652F298f2e645Cb9` |
| Split rule | 30% (3000 bps) → savings `0x589320b0617c5a51C9336762073E62832a103c22` |
| Demo deposit | 0.01 ETH |

**The full origin-event → callback loop, in three transactions:**

| # | Hop | Tx hash |
| --- | --- | --- |
| 1 | `deposit()` on Base Sepolia emits `Deposited` (block 64652590) | `0xab3cbfab18d4f424f607839940649f780d7654e0ac926652371a72e88ffb6b8d` |
| 2 | `react()` on Lasna emits `SplitRequested` (block 9440767) | `0x1824b119e9f020834aadc296bcf7c07bda197f0bce93daa074e0374c53afc9b3` |
| 3 | Callback delivers `executeSplit` on Base Sepolia (block 64652598) | `0x59c6acb5ceebb0338f536ded47ae0c11d832644276e5422eb70bcf952c830cf9` |

**Result, verified on-chain:** savings address balance +0.003 ETH exactly;
`spendable(user)` = 0.007 ETH; `pending(user)` = 0. The user then withdrew
the 0.007 ETH spendable balance in one ordinary `withdraw()`
(tx `0x8a1ff4e20f195fa24e562e3ab6b096c2c7b7dfcfd2bde0cd77ebb36df7b409b0`).
Deposit → split completed within ~8 Base Sepolia blocks of the deposit.

**Repeatability — second live run (2026-11-28, another 0.01 ETH deposit):**
`deposit()` `0x61240d72824336fa136286b3d702876d8538674a94f57451d448a19aa9925bb2` (block 64680460) →
`react()` `0xa3a1414a27c13857cbb52078b5f7dda6c574ccea8c61f53d5dfcb94ace44dd37` (Lasna block 9445905) →
callback `executeSplit` `0x103b6b6455b42f83102345488c330453cd3a2dbf76084f01e791768775a90ff0` (block 64680467).
Same verified result: savings +0.003 ETH exactly, `spendable` = 0.007 ETH,
`pending` = 0; the remainder was withdrawn again
(tx `0xc4c58969272e8e568366d8ca15f34ed88d2667a8d0e8908aea16c0d55952b0b4`).

**Demo video:** the DoraHacks submission links a 64-second video that
walks through this exact loop using the real deployment run's data —
the actual addresses, transaction hashes, and verified end state above
(the run was executed via CLI, so the video is a rendered walkthrough of
the real on-chain record rather than a screen capture; every figure in
it can be checked against the explorers).

Deployment transactions: vault
`0xf755d252ea49fbe865593811fab655ce4e16a8c7ec9bb7e94b3e3ff2d417368d`,
reactor `0x93b1c2fb6231b98a677f4b77ea454085ab76672704de695d14cdb24b329fbb62`.

Explorers: [Base Sepolia (Basescan)](https://sepolia.basescan.org) ·
[Lasna (Reactscan)](https://lasna.reactscan.net)

## Repository layout

```
src/
  PaySplitVault.sol      destination-chain vault (Base Sepolia)
  PaySplitReactive.sol   reactive contract (Lasna)
script/
  DeployVault.s.sol      forge script: vault (env RSC_ADDRESS)
  DeployReactive.s.sol   forge script: reactor (env VAULT_ADDRESS)
test/
  PaySplitVault.t.sol    vault accounting, split math, callback auth
  PaySplitReactive.t.sol subscription wiring, callback payload, react() guards
  MockSystemContract.sol test double etched at the system contract address
SUBMISSION.md            DoraHacks submission fields + full proof trail
```

## Build & test

Requires Foundry. The two Reactive libraries are git submodules.

```sh
git clone --recurse-submodules <this repo>
cd paysplit
forge build
forge test        # 14 tests, all passing
```

The reactor tests etch a mock at the system contract address and assert the
exact subscription criteria and the exact callback payload the reactor
requests — including the `address(0)` slot the network later replaces with
the reactor's own address.

## Reproducing the deployment

1. Get lREACT: call `request(address)` with 0.05 Sepolia ETH on the
   Reactive faucet contract `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434`
   (Ethereum Sepolia) → 5 lREACT on Lasna.
2. Read the deployer's Base Sepolia nonce and predict the vault address
   (`cast compute-address <deployer> --nonce <n>`).
3. Deploy the reactor on Lasna with `VAULT_ADDRESS` = the prediction;
   fund it via the system contract's `depositTo(address)`.
4. Deploy the vault on Base Sepolia with `RSC_ADDRESS` = the reactor;
   fund it via the callback proxy's `depositTo(address)`.
5. `setSplit(savings, 3000)`, then `deposit()` — and watch the split
   execute itself.

## Notes & limitations

- Testnet demo: amounts are small by design; the split logic is
  amount-agnostic.
- Callback fees are paid from a deployer-seeded reserve held as
  system/proxy credit via `depositTo()`; user accounting is tracked
  separately (`pending`/`spendable`), so fees can never consume user
  balances, and withdrawals are capped at credited balances.
- One subscription, one event type: the pattern generalizes to any
  event-driven rule (DCA buys, bill payments, allowance top-ups) without
  changing the architecture.

## License

MIT
