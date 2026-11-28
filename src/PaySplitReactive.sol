// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { AbstractReactive } from "reactive-lib-omni/base/AbstractReactive.sol";
import { ISystemContract } from "reactive-lib-omni/interfaces/ISystemContract.sol";

/**
 * @title PaySplitReactive
 * @notice Reactive contract (Reactive Lasna) for PaySplit.
 *
 * Subscribes in its constructor to `Deposited(address,uint256,uint256)`
 * events emitted by PaySplitVault on Base Sepolia. Every deposit triggers
 * `react()`, which requests a callback back to the vault carrying
 * `executeSplit(address,address,uint256)` — the first payload argument is
 * left as `address(0)` and is replaced by the Reactive Network with this
 * contract's address, which is how the vault authenticates the callback.
 */
contract PaySplitReactive is AbstractReactive {
    /// @notice Origin/destination chain: Base Sepolia.
    uint256 public constant BASE_SEPOLIA_CHAIN_ID = 84_532;
    /// @notice Gas limit granted to the callback transaction on Base Sepolia.
    uint64 public constant CALLBACK_GAS_LIMIT = 600_000;
    /// @notice topic0 of `Deposited(address,uint256,uint256)`.
    uint256 public constant DEPOSITED_TOPIC0 =
        uint256(keccak256("Deposited(address,uint256,uint256)"));

    /// @notice The PaySplitVault on Base Sepolia this contract watches and calls back.
    address public immutable vault;

    event SplitRequested(address indexed user, uint256 amount);

    /// @param vault_ Address of PaySplitVault on Base Sepolia.
    constructor(address vault_) {
        vault = vault_;
        SYSTEM.subscribe(
            BASE_SEPOLIA_CHAIN_ID,
            vault_,
            DEPOSITED_TOPIC0,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Entry point invoked by the Reactive system contract for every
    /// log matching the subscription.
    function react(LogRecord calldata log_) external onlySystem {
        // Defensive filtering: only act on deposits from our vault.
        if (log_.chainId != BASE_SEPOLIA_CHAIN_ID) return;
        if (log_.contractAddress != vault) return;
        if (log_.topic0 != DEPOSITED_TOPIC0) return;

        address user = address(uint160(log_.topic1));
        (uint256 amount,) = abi.decode(log_.data, (uint256, uint256));

        bytes memory payload = abi.encodeWithSignature(
            "executeSplit(address,address,uint256)", address(0), user, amount
        );

        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: BASE_SEPOLIA_CHAIN_ID,
                recipient: vault,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );

        emit SplitRequested(user, amount);
    }

    /// @notice Settle any outstanding debt with the system contract so the
    /// subscription stays active.
    function coverDebt() external {
        _coverDebt();
    }
}
