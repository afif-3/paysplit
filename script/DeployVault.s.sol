// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { console } from "forge-std/console.sol";
import { PaySplitVault } from "../src/PaySplitVault.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";

/// @notice Deploys PaySplitVault to Base Sepolia.
/// Env: RSC_ADDRESS — the PaySplitReactive address on Reactive Lasna.
contract DeployVault is Script {
    /// @notice Reactive callback proxy on Base Sepolia.
    address internal constant CALLBACK_PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;

    function run() external {
        address rsc = vm.envAddress("RSC_ADDRESS");
        vm.startBroadcast();
        PaySplitVault vault = new PaySplitVault(IPayable(payable(CALLBACK_PROXY)), rsc);
        vm.stopBroadcast();
        console.log("PaySplitVault deployed:", address(vault));
        console.log("Callback sender (RSC):", rsc);
    }
}
