// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { AbstractCallback } from "reactive-lib-omni/base/AbstractCallback.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";

/**
 * @title PaySplitVault
 * @notice Destination-chain (Base Sepolia) vault for PaySplit.
 *
 * A user deposits ETH and emits `Deposited`. A reactive contract on Reactive
 * Lasna watches for that event and calls back into `executeSplit`, which
 * automatically sweeps a preset percentage of the deposit to the user's
 * savings address and credits the rest as spendable balance in the vault.
 * No keeper, no second user transaction: "set it and forget it" savings.
 *
 * Callback fees owed to the Reactive callback proxy are paid out of the
 * vault's own balance via `pay()` (see AbstractPayer). The deployer seeds a
 * small fee reserve; user accounting (`pending`/`spendable`) is tracked
 * separately from the raw balance, and withdrawals are limited to credited
 * balances, so the fee reserve is never user-withdrawable.
 */
contract PaySplitVault is AbstractCallback {
    /// @notice A user's preset split rule.
    struct SplitConfig {
        address savings;
        uint16 bps; // share of each deposit swept to `savings`, in basis points (3000 = 30%)
        bool configured;
    }

    /// @notice Deposited funds waiting for the reactive callback to split them.
    mapping(address => uint256) public pending;
    /// @notice Split remainder credited to the user, withdrawable at any time.
    mapping(address => uint256) public spendable;
    /// @notice Per-user split rules.
    mapping(address => SplitConfig) public splits;

    event Deposited(address indexed user, uint256 amount, uint256 timestamp);
    event SplitSet(address indexed user, address savings, uint16 bps);
    event SplitExecuted(address indexed user, uint256 amount, uint256 toSavings, uint256 toSpendable);
    event Withdrawn(address indexed user, uint256 amount);
    event PendingWithdrawn(address indexed user, uint256 amount);

    error ZeroAmount();
    error InvalidBps(uint16 bps);
    error InvalidSavings();
    error NothingToWithdraw();

    /// @param callbackProxy_ Base Sepolia Reactive callback proxy.
    /// @param callbackSender_ The PaySplit reactive contract on Lasna allowed to call back.
    constructor(IPayable callbackProxy_, address callbackSender_) AbstractCallback(callbackProxy_, callbackSender_) {}

    /// @notice Set (or update) the caller's split rule. Applies to future deposits.
    /// @param savings_ Address that receives the savings share of every deposit.
    /// @param bps_ Share in basis points, 0..10000 (3000 = 30%).
    function setSplit(address savings_, uint16 bps_) external {
        if (bps_ > 10_000) revert InvalidBps(bps_);
        if (bps_ > 0 && savings_ == address(0)) revert InvalidSavings();
        splits[msg.sender] = SplitConfig({ savings: savings_, bps: bps_, configured: true });
        emit SplitSet(msg.sender, savings_, bps_);
    }

    /// @notice Deposit ETH. The split itself is executed by the reactive callback.
    function deposit() external payable {
        if (msg.value == 0) revert ZeroAmount();
        pending[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value, block.timestamp);
    }

    /**
     * @notice Execute the split for one deposit. Called by the Reactive callback
     * proxy as instructed by the reactive contract on Lasna.
     * @param rvm_ Address injected by the Reactive Network as the first payload
     * argument: the reactive contract that requested this callback. Verified
     * against the immutable expected sender by `onlyCallbackSender`.
     * @param user_ The depositor.
     * @param amount_ The deposit amount taken from the `Deposited` event.
     */
    function executeSplit(address rvm_, address user_, uint256 amount_) external onlyCallbackSender(rvm_) {
        uint256 available = pending[user_];
        uint256 amount = amount_ < available ? amount_ : available;
        if (amount == 0) {
            emit SplitExecuted(user_, 0, 0, 0);
            return;
        }
        pending[user_] = available - amount;

        SplitConfig memory cfg = splits[user_];
        uint256 toSavings = cfg.configured ? (amount * cfg.bps) / 10_000 : 0;
        uint256 toSpendable = amount - toSavings;

        spendable[user_] += toSpendable;
        if (toSavings > 0) {
            (bool success,) = payable(cfg.savings).call{ value: toSavings }("");
            if (!success) revert TransferFailed();
        }
        emit SplitExecuted(user_, amount, toSavings, toSpendable);
    }

    /// @notice Withdraw the caller's spendable (post-split) balance.
    function withdraw() external {
        uint256 amount = spendable[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        spendable[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{ value: amount }("");
        if (!success) revert TransferFailed();
        emit Withdrawn(msg.sender, amount);
    }

    /// @notice Safety valve: pull back deposits that have not been split yet
    /// (e.g. if the Reactive Network is unavailable). A later callback for the
    /// same deposit then splits only what is still pending.
    function withdrawPending() external {
        uint256 amount = pending[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        pending[msg.sender] = 0;
        (bool success,) = payable(msg.sender).call{ value: amount }("");
        if (!success) revert TransferFailed();
        emit PendingWithdrawn(msg.sender, amount);
    }

    /// @notice Settle any outstanding callback-fee debt with the callback proxy.
    function coverDebt() external {
        _coverDebt();
    }
}
