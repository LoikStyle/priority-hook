# PriorityHook — Block Priority Auction Hook for Uniswap v4

> **Build X / Hook the Future Hackathon** · X Layer × Uniswap × Flap
> Recapture the MEV value of the "first swap in a block" — and pay it back to LPs.

## The problem

In every block, the **first swap** is special: arbitrage, liquidations, and sandwich
first-mover advantage are all won by *being first*. Today that value is captured by searchers
and validators through **priority gas auctions (PGA)** — it leaks **out** of the protocol. Yet
it is the LPs' liquidity that creates the opportunity in the first place.

## The idea

**PriorityHook turns the pool itself into the auctioneer.** Whoever takes the block's first
swap pays a **priority premium**; that premium accrues to **LPs** through Uniswap v4's native
dynamic-fee path. MEV value that used to leak out is **recaptured and redistributed to the
people who provide the liquidity**.

- **First swap in a block** → pays `priorityFee` (**1%**), the auctioned priority slot.
- **Same-block followers** → pay only `baseFee` (**0.05%**).
- The premium is a normal v4 LP fee, so it flows to LPs with **no extra transfer logic**.
- An on-chain counter `priorityCaptures` makes "MEV recaptured for LPs" publicly verifiable.

On X Layer (low-cost, high-throughput L2) this makes LPing more attractive → deeper liquidity
→ a self-reinforcing flywheel.

## How it works (v4 mechanics)

The pool is initialized as a **dynamic-fee pool** (`LPFeeLibrary.DYNAMIC_FEE_FLAG`). The hook
implements `beforeSwap`, compares `block.number` to the pool's `lastSwapBlock`, and returns the
appropriate fee with `LPFeeLibrary.OVERRIDE_FEE_FLAG`. The hook holds no funds; its only state
is per-pool `lastSwapBlock` and `priorityCaptures`.

```solidity
// beforeSwap
if (block.number > lastSwapBlock[pool]) {   // first swap this block
    lastSwapBlock[pool] = block.number;
    priorityCaptures[pool] += 1;
    fee = priorityFee;                       // auctioned priority slot
} else {
    fee = baseFee;                           // same-block follower
}
return fee | OVERRIDE_FEE_FLAG;              // accrues to LPs natively
```

## Live deployment — X Layer testnet (chainId 1952)

Explorer: https://www.okx.com/web3/explorer/xlayer-test · all swaps emit `PrioritySwap` events.
On-chain `priorityCaptures` = **4** (1 deploy demo swap + 3 cross-block demo swaps).

| Contract | Address |
|---|---|
| **PriorityHook** | [`0x8805B5872f92ced5012D8284B1Ee38876fCe4080`](https://www.okx.com/web3/explorer/xlayer-test/address/0x8805B5872f92ced5012D8284B1Ee38876fCe4080) |
| PoolManager | [`0x86fcf01804379CB24F04f34CD6E5331E70204CAa`](https://www.okx.com/web3/explorer/xlayer-test/address/0x86fcf01804379CB24F04f34CD6E5331E70204CAa) |
| PoolSwapTest (router) | [`0x361c29Eb076bd94b967320EB0BF9f3afE1785d1F`](https://www.okx.com/web3/explorer/xlayer-test/address/0x361c29Eb076bd94b967320EB0BF9f3afE1785d1F) |
| PoolModifyLiquidityTest | [`0x25C09B5510b518D31FfA09FcE5d3C00A62e9BE21`](https://www.okx.com/web3/explorer/xlayer-test/address/0x25C09B5510b518D31FfA09FcE5d3C00A62e9BE21) |
| Currency0 (PTKA) | `0x08e8E83E926704EDB69ACEc932FFa71c5A091691` |
| Currency1 (PTKB) | `0xDa264fB05CEfA7D34C5B4e441FE2FF0d7bA702A4` |
| Pool Id | `0x0fd553a83887320335f69c1642f32269e8dd199b232542b01cfdc2ab2ab08986` |

Fees: `priorityFee` = 10000 (1%), `baseFee` = 500 (0.05%), `MAX_PRIORITY_FEE` = 50000 (5%).

## Build, test & deploy

```bash
forge test -vv                  # 5 passing tests (priority logic + fee-override proof)

# deploy full stack + demo swap to X Layer testnet (PRIVATE_KEY in .env)
forge script script/DeployTestnet.s.sol:DeployTestnet \
  --rpc-url https://testrpc.xlayer.tech/terigon --broadcast --slow

# fire more cross-block demo swaps
forge script script/DemoSwaps.s.sol:DemoSwaps \
  --rpc-url https://testrpc.xlayer.tech/terigon --broadcast --slow
```

## Tests

`test/PriorityHook.t.sol` — 5 passing:
- first swap in a block is a priority capture (emits `PrioritySwap` with `priorityFee`)
- a second same-block swap creates no new capture
- a new block re-arms the priority slot
- **higher fee ⇒ less output** (proves the dynamic-fee override is real)
- owner-gated, bounded fee tuning

## Judging alignment

- **Innovation** — prices & auctions the block priority slot at the pool level; an
  MEV-recapture primitive expressed purely as a v4 hook (not a port of an existing protocol).
- **Market value** — higher, sustainable LP yield → deeper liquidity on X Layer.
- **Completeness** — deployed, on-chain verifiable, behaviour triggered by real swaps, fully tested.

## Layout

```
src/PriorityHook.sol                 # the hook
test/PriorityHook.t.sol              # 5 tests
script/DeployTestnet.s.sol           # full-stack testnet deploy + demo swap
script/DemoSwaps.s.sol               # extra cross-block demo swaps
docs/superpowers/specs/              # design doc
```

License: MIT
