// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script } from "forge-std/Script.sol";
import { console } from "forge-std/console.sol";
import { PaySplitReactive } from "../src/PaySplitReactive.sol";

/// @notice Deploys PaySplitReactive to Reactive Lasna.
/// Env: VAULT_ADDRESS — the (predicted) PaySplitVault address on Base Sepolia.
contract DeployReactive is Script {
    function run() external {
        address vault = vm.envAddress("VAULT_ADDRESS");
        vm.startBroadcast();
        PaySplitReactive rsc = new PaySplitReactive(vault);
        vm.stopBroadcast();
        console.log("PaySplitReactive deployed:", address(rsc));
        console.log("Watching vault:", vault);
    }
}
