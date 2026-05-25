// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console} from "forge-std/Script.sol";

import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";
import {SwapParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

import {PriorityHook} from "../src/PriorityHook.sol";

/// @notice Fires several swaps (one per block, via --slow) against the deployed pool so the
///         priority-capture counter and PrioritySwap events accumulate on-chain for the demo.
contract DemoSwaps is Script {
    using PoolIdLibrary for PoolKey;

    PoolSwapTest constant SWAP_ROUTER = PoolSwapTest(0x361c29Eb076bd94b967320EB0BF9f3afE1785d1F);
    PriorityHook constant HOOK = PriorityHook(0x8805B5872f92ced5012D8284B1Ee38876fCe4080);
    address constant CURRENCY0 = 0x08e8E83E926704EDB69ACEc932FFa71c5A091691;
    address constant CURRENCY1 = 0xDa264fB05CEfA7D34C5B4e441FE2FF0d7bA702A4;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        PoolKey memory key = PoolKey({
            currency0: Currency.wrap(CURRENCY0),
            currency1: Currency.wrap(CURRENCY1),
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: 60,
            hooks: IHooks(address(HOOK))
        });

        vm.startBroadcast(pk);
        for (uint256 i = 0; i < 3; i++) {
            bool zeroForOne = i % 2 == 0;
            SWAP_ROUTER.swap(
                key,
                SwapParams({
                    zeroForOne: zeroForOne,
                    amountSpecified: -5e17,
                    sqrtPriceLimitX96: zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1
                }),
                PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
                ""
            );
        }
        vm.stopBroadcast();

        console.log("priorityCaptures now:", HOOK.priorityCaptures(key.toId()));
    }
}
