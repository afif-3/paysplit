// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "reactive-lib-omni/interfaces/ISystemContract.sol";

/**
 * @title MockSystemContract
 * @notice Test double etched at the Reactive system contract address
 * (0x8888...8888). Records subscriptions and callback requests so tests can
 * assert exactly what a reactive contract asked the network to do.
 */
contract MockSystemContract {
    struct Subscription {
        uint256 chainId;
        address contractAddress;
        uint256 topic0;
        uint256 topic1;
        uint256 topic2;
        uint256 topic3;
        bool exists;
    }

    Subscription public lastSubscription;
    uint256 public subscriptionCount;

    ISystemContract.CallbackConfiguration_V_1_0 public lastCallback;
    uint256 public callbackCount;

    function subscribe(
        uint256 chainId_,
        address contract_,
        uint256 topic0_,
        uint256 topic1_,
        uint256 topic2_,
        uint256 topic3_
    ) external {
        lastSubscription = Subscription(chainId_, contract_, topic0_, topic1_, topic2_, topic3_, true);
        subscriptionCount++;
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory config_) external {
        lastCallback = config_;
        callbackCount++;
    }

    function requestCallback(ISystemContract.CallbackVersion, bytes memory) external {}

    function debt(address) external pure returns (uint256) {
        return 0;
    }

    receive() external payable {}
}
