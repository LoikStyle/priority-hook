// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console} from "forge-std/Script.sol";

import {V4PoolManagerDeployer} from "hookmate/artifacts/V4PoolManager.sol";
import {PoolModifyLiquidityTest} from "@uniswap/v4-core/src/test/PoolModifyLiquidityTest.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";

import {IPoolManager, SwapParams, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {LPFeeLibrary} from "@uniswap/v4-core/src/libraries/LPFeeLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";

import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {PriorityHook} from "../src/PriorityHook.sol";

/// @notice Deploys the full v4 stack + PriorityHook on X Layer testnet, seeds a dynamic-fee pool,
///         and fires a demo swap so the priority-capture behaviour is verifiable on-chain.
contract DeployTestnet is Script {
    using PoolIdLibrary for PoolKey;

    uint24 constant PRIORITY_FEE = 10_000; // 1% — the auctioned priority slot
    uint24 constant BASE_FEE = 500; // 0.05% — same-block followers
    int24 constant TICK_SPACING = 60;

    // state vars keep run()'s stack small
    IPoolManager manager;
    PriorityHook hook;
    PoolSwapTest swapRouter;
    PoolModifyLiquidityTest lpRouter;
    Currency currency0;
    Currency currency1;
    PoolKey poolKey;

    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);

        vm.startBroadcast(pk);
        _deployCore(deployer);
        _deployTokens(deployer);
        _deployHookAndPool();
        _addLiquidityAndSwap();
        vm.stopBroadcast();

        _report(deployer);
    }

    function _deployCore(address deployer) internal {
        manager = IPoolManager(V4PoolManagerDeployer.deploy(deployer));
        lpRouter = new PoolModifyLiquidityTest(manager);
        swapRouter = new PoolSwapTest(manager);
    }

    function _deployTokens(address deployer) internal {
        MockERC20 a = new MockERC20("Priority Token A", "PTKA", 18);
        MockERC20 b = new MockERC20("Priority Token B", "PTKB", 18);
        a.mint(deployer, 10_000_000 ether);
        b.mint(deployer, 10_000_000 ether);
        (currency0, currency1) = address(a) < address(b)
            ? (Currency.wrap(address(a)), Currency.wrap(address(b)))
            : (Currency.wrap(address(b)), Currency.wrap(address(a)));
    }

    function _deployHookAndPool() internal {
        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG);
        bytes memory args = abi.encode(manager, PRIORITY_FEE, BASE_FEE);
        (address hookAddr, bytes32 salt) =
            HookMiner.find(CREATE2_FACTORY, flags, type(PriorityHook).creationCode, args);
        hook = new PriorityHook{salt: salt}(manager, PRIORITY_FEE, BASE_FEE);
        require(address(hook) == hookAddr, "hook addr mismatch");

        poolKey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: LPFeeLibrary.DYNAMIC_FEE_FLAG,
            tickSpacing: TICK_SPACING,
            hooks: IHooks(address(hook))
        });
        manager.initialize(poolKey, Constants.SQRT_PRICE_1_1);
    }

    function _addLiquidityAndSwap() internal {
        MockERC20(Currency.unwrap(currency0)).approve(address(lpRouter), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(lpRouter), type(uint256).max);
        lpRouter.modifyLiquidity(
            poolKey,
            ModifyLiquidityParams({
                tickLower: TickMath.minUsableTick(TICK_SPACING),
                tickUpper: TickMath.maxUsableTick(TICK_SPACING),
                liquidityDelta: 100e18,
                salt: 0
            }),
            ""
        );

        MockERC20(Currency.unwrap(currency0)).approve(address(swapRouter), type(uint256).max);
        MockERC20(Currency.unwrap(currency1)).approve(address(swapRouter), type(uint256).max);
        swapRouter.swap(
            poolKey,
            SwapParams({zeroForOne: true, amountSpecified: -1e18, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1}),
            PoolSwapTest.TestSettings({takeClaims: false, settleUsingBurn: false}),
            ""
        );
    }

    function _report(address deployer) internal view {
        console.log("=== PriorityHook deployment (X Layer testnet, chainId 1952) ===");
        console.log("Deployer:               ", deployer);
        console.log("PoolManager:            ", address(manager));
        console.log("PriorityHook:           ", address(hook));
        console.log("PoolSwapTest:           ", address(swapRouter));
        console.log("PoolModifyLiquidityTest:", address(lpRouter));
        console.log("Currency0:              ", Currency.unwrap(currency0));
        console.log("Currency1:              ", Currency.unwrap(currency1));
        console.log("priorityCaptures:       ", hook.priorityCaptures(poolKey.toId()));
        console.logBytes32(PoolId.unwrap(poolKey.toId()));
    }
}
