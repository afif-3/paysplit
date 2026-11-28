# PaySplit — DoraHacks BUIDL submission (ready to paste)

**Hackathon:** Reactive Omni Buildathon
**Track:** Set It and Forget It
**Project name:** PaySplit
**Repository:** https://github.com/afif-3/paysplit
**Demo video:** https://www.youtube.com/watch?v=6vQkSe5pN3E (unlisted, 64s, rendered walkthrough of the real deployment runs)
**BUIDL:** https://dorahacks.io/build/52270 (submitted 2026-11-28, Under Review)

## Tagline

Set your savings split once — every deposit splits itself. No keeper, no
second transaction: a Reactive contract watches your vault and executes the
split for you.

## Description

PaySplit is a personal-finance automation built as a genuine Reactive loop
across Base Sepolia and Reactive Lasna.

A user deposits ETH into PaySplitVault on Base Sepolia. When they set up
PaySplit, they stored one rule on-chain with `setSplit(savings, bps)` — for
example "30% of everything I deposit goes to my savings wallet". From then
on, every deposit splits itself:

1. `deposit()` emits `Deposited(user, amount, timestamp)` on Base Sepolia.
2. PaySplitReactive, a reactive contract on Lasna subscribed to that exact
   event via the Reactive system contract, wakes up in `react()` and
   requests a callback with `requestCallbackV_1_0`.
3. The callback delivers `executeSplit` back to the vault on Base Sepolia,
   which sweeps 30% to the savings address and credits 70% as spendable
   balance the user can withdraw any time.

There is no keeper, no off-chain bot, and no second user transaction. The
reactive contract *is* the automation, which is exactly what the "Set It
and Forget It" track asks for: the user configures once and the system
executes forever.

Engineering highlights:

- Built on the official `reactive-lib-omni` (`AbstractReactive` /
  `AbstractCallback`), with callback authentication via the network-injected
  sender slot (`address(0)` in the payload, verified by
  `onlyCallbackSender`) and `react()` restricted to the system contract.
- The vault↔reactor immutable-address cycle is solved with CREATE address
  prediction: the vault's address was predicted from the deployer nonce,
  the reactor deployed pointing at the prediction, and the vault then
  deployed at exactly that address.
- Both contracts funded with `depositTo()` (the documented Reactive
  billing path); after the complete live loop, both `debt()` values read 0.
- Safety: deposits wait in `pending` until the callback lands, users can
  reclaim unsplit funds with `withdrawPending()`, and a late callback can
  only split what is still pending — double execution is impossible.
- 14 Foundry tests cover the split math, callback authorization, the
  subscription wiring, and the exact callback payload (verified against a
  mock etched at the system contract address).

## How PaySplit maps to the judging criteria

- **Execution** — the full loop ran live on testnet, not in simulation:
  one real 0.01 ETH deposit produced the origin event on Base Sepolia, a
  `react()` transaction on Lasna, and the `executeSplit` callback back on
  Base Sepolia (all three hashes in the proof table below). End state
  verified on-chain: savings +0.003 ETH exactly, `debt()` = 0 on both
  contracts.
- **Integration** — the reactive contract is not bolted on; it *is* the
  product. Remove it and nothing executes: the vault alone cannot split
  anything. The reactor subscribes to the vault's `Deposited` event via
  the system contract, authenticates callbacks the documented way
  (network-injected sender slot + `onlyCallbackSender`), and both
  contracts are billed through the documented `depositTo()` path.
- **Usefulness** — the problem is ordinary and real: people intend to
  save a fixed share of incoming money and don't, because saving is a
  second manual step that gets skipped. PaySplit moves the split into
  the deposit itself — the one moment the money actually moves — with a
  rule the user sets once on-chain and can change or bypass
  (`withdrawPending()`) at any time.
- **Craft** — readable, dependency-light Solidity on the official
  `reactive-lib-omni`; 14 Foundry tests including an exact-payload
  assertion against a mock system contract; a README with an
  architecture diagram and a five-step guide to reproducing the
  deployment from scratch; a 64-second demo video that walks through
  the real run's addresses, hashes, and verified results.

## Deployed contracts

| Contract | Network | Address |
| --- | --- | --- |
| PaySplitVault | Base Sepolia (84532) | `0xf880f2C1F6c4629A029e2c60c8fa0f744cb93ff1` |
| PaySplitReactive | Reactive Lasna (5318007) | `0xdE4915f4D072bA20dB01A1A7F6f92c1D8c5a0433` |

Deployment txs: vault
`0xf755d252ea49fbe865593811fab655ce4e16a8c7ec9bb7e94b3e3ff2d417368d` ·
reactor `0x93b1c2fb6231b98a677f4b77ea454085ab76672704de695d14cdb24b329fbb62`

## Proof of the full loop (one real deposit of 0.01 ETH, 30% split)

| # | Hop | Chain | Tx hash |
| --- | --- | --- | --- |
| 1 | Origin event — `deposit()` → `Deposited` | Base Sepolia | `0xab3cbfab18d4f424f607839940649f780d7654e0ac926652371a72e88ffb6b8d` |
| 2 | Reaction — `react()` → `SplitRequested`, callback requested | Lasna | `0x1824b119e9f020834aadc296bcf7c07bda197f0bce93daa074e0374c53afc9b3` |
| 3 | Callback — proxy delivers `executeSplit` → `SplitExecuted` | Base Sepolia | `0x59c6acb5ceebb0338f536ded47ae0c11d832644276e5422eb70bcf952c830cf9` |

Verified results: savings address +0.003 ETH exactly, `spendable` = 0.007
ETH, `pending` = 0, both contracts' `debt()` = 0. The spendable remainder
was then withdrawn by the user (tx
`0x8a1ff4e20f195fa24e562e3ab6b096c2c7b7dfcfd2bde0cd77ebb36df7b409b0`).

## Proof of repeatability (second live run, same day — another 0.01 ETH deposit, same 30% rule)

| # | Hop | Chain | Tx hash |
| --- | --- | --- | --- |
| 1 | Origin event — `deposit()` → `Deposited` (block 64680460) | Base Sepolia | `0x61240d72824336fa136286b3d702876d8538674a94f57451d448a19aa9925bb2` |
| 2 | Reaction — `react()` → `SplitRequested` (block 9445905) | Lasna | `0xa3a1414a27c13857cbb52078b5f7dda6c574ccea8c61f53d5dfcb94ace44dd37` |
| 3 | Callback — proxy delivers `executeSplit` → `SplitExecuted` (block 64680467) | Base Sepolia | `0x103b6b6455b42f83102345488c330453cd3a2dbf76084f01e791768775a90ff0` |

Verified results, identical to run 1: savings address +0.003 ETH exactly
(0.023816652604015947 → 0.026816652604015947), `spendable` = 0.007 ETH,
`pending` = 0. The spendable remainder was withdrawn again (tx
`0xc4c58969272e8e568366d8ca15f34ed88d2667a8d0e8908aea16c0d55952b0b4`).
The loop is not a one-off: it executes the same way on every deposit.

Setup txs (for completeness): split rule `setSplit`
`0x36aaf784048d604b0c5b5ae8e1b1476edc0141f617e56b175c9451f830ccbd45` ·
vault funding `depositTo` via callback proxy
`0xe3222203e7babe865c54ceeb6be8693e0b73233924d918c237c8bd8a8e0871db` ·
reactor funding `depositTo` via system contract
`0x329ef58e019a55d467a1487b0dde89fc850a6e1eb6659273b7184ff8fc21ebab` ·
lREACT faucet request (Sepolia)
`0xb7122120e5204f794924517cfb824598b0a3e5c9eddf3eaf90aa155e02b3b32f`

## Tech stack

Solidity 0.8.29 · Foundry · reactive-lib-omni · Base Sepolia · Reactive
Lasna · system contract `0x8888888888888888888888888888888888888888` ·
Base Sepolia callback proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585`

## Team

Solo builder (agent-built, human-directed). Contact: Telegram @afxyzk3 ·
Discord afif6254 · GitHub afif-3
