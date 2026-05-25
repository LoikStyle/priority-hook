// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager, SwapParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";

/// @title PriorityHook — Block Priority Auction Hook
/// @notice The first swap in each block captures a "priority slot" and pays a fee premium.
///         Because v4 LP fees accrue to liquidity providers, that premium is redistributed
///         to LPs — recapturing the MEV value (arbitrage, liquidations, sandwich first-mover
///         advantage) that would otherwise leak out to searchers and validators via priority
///         gas auctions. Subsequent swaps in the same block pay only the base fee.
/// @dev    The pool MUST be initialized as a dynamic-fee pool (fee == LPFeeLibrary.DYNAMIC_FEE_FLAG)
///         so the fee returned from `_beforeSwap` takes effect.
contract PriorityHook is BaseHook {
    using PoolIdLibrary for PoolKey;

    /// @notice Hard cap on the priority fee, in pips (1e6 == 100%). 50_000 == 5%.
    uint24 public constant MAX_PRIORITY_FEE = 50_000;

    /// @notice Fee charged to the first swap in a block (the auctioned priority slot).
    uint24 public priorityFee;
    /// @notice Fee charged to every subsequent swap in the same block.
    uint24 public baseFee;
    /// @notice Owner allowed to tune fee parameters (bounded by MAX_PRIORITY_FEE).
    address public owner;

    /// @notice Last block in which a swap occurred, per pool.
    mapping(PoolId => uint256) public lastSwapBlock;
    /// @notice Count of priority swaps (≈ blocks in which MEV value was recaptured for LPs), per pool.
    mapping(PoolId => uint256) public priorityCaptures;

    event PrioritySwap(PoolId indexed poolId, address indexed sender, uint24 feeApplied, uint256 blockNumber);
    event FeesUpdated(uint24 priorityFee, uint24 baseFee);

    error NotOwner();
    error InvalidFees();

    /// @param _poolManager v4 PoolManager
    /// @param _priorityFee fee for the first swap in a block, in pips (e.g. 10_000 == 1%)
    /// @param _baseFee     fee for subsequent swaps, in pips (e.g. 500 == 0.05%)
    constructor(IPoolManager _poolManager, uint24 _priorityFee, uint24 _baseFee) BaseHook(_poolManager) {
        if (_priorityFee > MAX_PRIORITY_FEE || _baseFee > _priorityFee) revert InvalidFees();
        priorityFee = _priorityFee;
        baseFee = _baseFee;
        owner = msg.sender;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: false,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    /// @dev Prices the block's priority slot: first swap pays `priorityFee`, the rest pay `baseFee`.
    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata, bytes calldata)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        PoolId poolId = key.toId();
        uint24 feeApplied;

        if (block.number > lastSwapBlock[poolId]) {
            // First swap in a new block: auction the priority slot.
            lastSwapBlock[poolId] = block.number;
            unchecked {
                priorityCaptures[poolId] += 1;
            }
            feeApplied = priorityFee;
            emit PrioritySwap(poolId, sender, feeApplied, block.number);
        } else {
            // Same-block follower: only the base fee.
            feeApplied = baseFee;
        }

        // Override the LP fee for this swap. The premium accrues to LPs via v4's native fee path.
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, feeApplied | LPFeeLibrary.OVERRIDE_FEE_FLAG);
    }

    /// @notice Tune fee parameters. Bounded by MAX_PRIORITY_FEE; priorityFee must be >= baseFee.
    function setFees(uint24 _priorityFee, uint24 _baseFee) external {
        if (msg.sender != owner) revert NotOwner();
        if (_priorityFee > MAX_PRIORITY_FEE || _baseFee > _priorityFee) revert InvalidFees();
        priorityFee = _priorityFee;
        baseFee = _baseFee;
        emit FeesUpdated(_priorityFee, _baseFee);
    }
}
