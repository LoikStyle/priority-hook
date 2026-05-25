# Hook the Future — Submission Package (PriorityHook)

## Project one-liner
PriorityHook auctions the "first swap in each block" on a Uniswap v4 pool and redistributes
that recaptured MEV value to LPs via the native dynamic-fee path.

## Deployed proof (X Layer testnet, chainId 1952)
- **PriorityHook:** `0x8805B5872f92ced5012D8284B1Ee38876fCe4080`
- **PoolManager:** `0x86fcf01804379CB24F04f34CD6E5331E70204CAa`
- **Pool Id:** `0x0fd553a83887320335f69c1642f32269e8dd199b232542b01cfdc2ab2ab08986`
- **priorityCaptures (on-chain):** 4 · **PrioritySwap events:** visible on explorer
- Explorer: https://www.okx.com/web3/explorer/xlayer-test/address/0x8805B5872f92ced5012D8284B1Ee38876fCe4080

## Required: X (Twitter) post — must @mention all three
**@XLayerOfficial @Uniswap @flapdotsh**

**Final tweet text (copy-paste):**
```
🪝 PriorityHook — a @Uniswap v4 hook on @XLayerOfficial that auctions the FIRST swap in every block and pays the recaptured MEV back to LPs.

Built for Hook the Future with @flapdotsh. Deeper liquidity, fairer markets.

Live on X Layer testnet 👇
https://www.okx.com/web3/explorer/xlayer-test/address/0x8805B5872f92ced5012D8284B1Ee38876fCe4080

#BuildX #UniswapV4 #XLayer
```
(Keep posting updates during the event window.)

## Required: Google Form (by 2026-05-28 23:59 UTC)
Form: https://docs.google.com/forms/d/e/1FAIpQLSdH_ZfkA7qREpVciUrTVBy9zZHssvBgbvATVzkt0Sog_usq2Q/viewform

Answers to have ready:
- **Project name:** PriorityHook
- **Track:** Hook (Hook the Future)
- **Description:** auctions the first swap in each block and redistributes the recaptured MEV to LPs via Uniswap v4 dynamic fees — an MEV-recapture primitive as a v4 hook.
- **Hook contract (X Layer):** `0x8805B5872f92ced5012D8284B1Ee38876fCe4080`
- **PoolManager / Pool Id:** `0x86fcf01804379CB24F04f34CD6E5331E70204CAa` / `0x0fd553a83887320335f69c1642f32269e8dd199b232542b01cfdc2ab2ab08986`
- **Explorer:** https://www.okx.com/web3/explorer/xlayer-test
- **X (Twitter) handle:** ⟵ your account (the tweet above)
- **Repo link:** ⟵ optional, can push to GitHub on request
- **Demo video (1–3 min, scored bonus):** ⟵ optional, script below

## Demo video script (1–3 min)
1. **Hook (15s):** "MEV from being first in a block leaks to searchers/validators. PriorityHook gives it back to LPs."
2. **Mechanism (30s):** dynamic-fee pool; first swap in a block pays 1% priority premium, followers pay 0.05%; premium accrues to LPs. Show `beforeSwap`.
3. **Proof — tests (30s):** `forge test -vv` → 5 passing, incl. "higher fee ⇒ less output".
4. **Proof — on-chain (45s):** open the Hook on X Layer testnet explorer; show `priorityCaptures = 4` and the `PrioritySwap` events.
5. **Close (15s):** "Recaptured MEV → deeper, stickier liquidity on X Layer."

## Status checklist
- [x] Hook implemented + 5 tests passing
- [x] Deployed to X Layer testnet + on-chain verified (priorityCaptures = 4)
- [ ] Tweet posted tagging @XLayerOfficial @Uniswap @flapdotsh
- [ ] Google Form submitted
- [ ] Demo video (optional)
