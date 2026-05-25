// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {CurrencyLibrary, Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";

import {EasyPosm} from "./utils/libraries/EasyPosm.sol";
import {BaseTest} from "./utils/BaseTest.sol";

import {PriorityHook} from "../src/PriorityHook.sol";

contract PriorityHookTest is BaseTest {
    using EasyPosm for IPositionManager;
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;
    using StateLibrary for IPoolManager;

    Currency currency0;
    Currency currency1;

    uint24 constant PRIORITY_FEE = 10_000; // 1%
    uint24 constant BASE_FEE = 500; // 0.05%

    PriorityHook hook;
    PoolKey poolKey;
    PoolId poolId;

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        hook = _deployHook(PRIORITY_FEE, BASE_FEE, 0x4444);
        poolKey = _initPoolWithLiquidity(hook);
        poolId = poolKey.toId();
    }

    function _deployHook(uint24 pf, uint24 bf, uint160 namespace) internal returns (PriorityHook) {
        address flags = address(uint160(Hooks.BEFORE_SWAP_FLAG) ^ (namespace << 144));
        bytes memory args = abi.encode(poolManager, pf, bf);
        deployCodeTo("PriorityHook.sol:PriorityHook", args, flags);
        return PriorityHook(flags);
    }

    function _initPoolWithLiquidity(PriorityHook h) internal returns (PoolKey memory key_) {
        key_ = PoolKey(currency0, currency1, LPFeeLibrary.DYNAMIC_FEE_FLAG, 60, IHooks(h));
        poolManager.initialize(key_, Constants.SQRT_PRICE_1_1);

        int24 tickLower = TickMath.minUsableTick(60);
        int24 tickUpper = TickMath.maxUsableTick(60);
        uint128 liq = 100e18;
        (uint256 a0, uint256 a1) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(tickLower),
            TickMath.getSqrtPriceAtTick(tickUpper),
            liq
        );
        positionManager.mint(
            key_, tickLower, tickUpper, liq, a0 + 1, a1 + 1, address(this), block.timestamp, Constants.ZERO_BYTES
        );
    }

    function _swap(PoolKey memory key, uint256 amountIn) internal returns (BalanceDelta) {
        return swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: key,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });
    }

    /// First swap in a block is a priority capture, emits PrioritySwap with priorityFee.
    function test_firstSwapInBlock_isPriorityCapture() public {
        assertEq(hook.priorityCaptures(poolId), 0);

        // check poolId topic + data (feeApplied, blockNumber); ignore the sender topic
        vm.expectEmit(true, false, false, true, address(hook));
        emit PriorityHook.PrioritySwap(poolId, address(0), PRIORITY_FEE, block.number);
        _swap(poolKey, 1e18);

        assertEq(hook.priorityCaptures(poolId), 1);
        assertEq(hook.lastSwapBlock(poolId), block.number);
    }

    /// A second swap in the same block does not create a new priority capture.
    function test_secondSwapSameBlock_noNewCapture() public {
        _swap(poolKey, 1e18);
        assertEq(hook.priorityCaptures(poolId), 1);
        _swap(poolKey, 1e18); // same block
        assertEq(hook.priorityCaptures(poolId), 1);
    }

    /// A new block re-arms the priority slot.
    function test_newBlock_reArmsPriority() public {
        _swap(poolKey, 1e18);
        assertEq(hook.priorityCaptures(poolId), 1);
        vm.roll(block.number + 1);
        _swap(poolKey, 1e18);
        assertEq(hook.priorityCaptures(poolId), 2);
    }

    /// Proves the fee override is real: a pool with a higher fee yields less output for the same input.
    function test_higherFee_reducesOutput() public {
        PriorityHook lowHook = _deployHook(BASE_FEE, BASE_FEE, 0x5555);
        PoolKey memory lowKey = _initPoolWithLiquidity(lowHook);

        uint256 amountIn = 1e18;
        BalanceDelta dHigh = _swap(poolKey, amountIn); // first swap, 1%
        BalanceDelta dLow = _swap(lowKey, amountIn); // first swap, 0.05%

        // zeroForOne exact-in: amount1 is the (positive) output. Lower fee => more output.
        assertGt(int256(dLow.amount1()), int256(dHigh.amount1()));
    }

    /// Owner-gated, bounded fee tuning.
    function test_setFees_ownerAndBounds() public {
        vm.prank(address(0xBEEF));
        vm.expectRevert(PriorityHook.NotOwner.selector);
        hook.setFees(2000, 100);

        vm.expectRevert(PriorityHook.InvalidFees.selector);
        hook.setFees(60_000, 100); // exceeds MAX_PRIORITY_FEE

        hook.setFees(20_000, 1000);
        assertEq(hook.priorityFee(), 20_000);
        assertEq(hook.baseFee(), 1000);
    }
}
