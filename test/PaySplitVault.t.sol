// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { PaySplitVault } from "../src/PaySplitVault.sol";
import { IPayable } from "reactive-lib-omni/interfaces/IPayable.sol";
import { AbstractCallback } from "reactive-lib-omni/base/AbstractCallback.sol";

contract PaySplitVaultTest is Test {
    PaySplitVault vault;
    address payable proxy = payable(address(0x476F));
    address rsc = address(0xCA11);
    address user = address(0xA11CE);
    address savings = address(0x5AFE);
    address stranger = address(0xBAD);

    function setUp() public {
        vault = new PaySplitVault(IPayable(proxy), rsc);
        vm.deal(user, 10 ether);
        vm.deal(address(vault), 0.1 ether); // fee reserve, deployer-seeded in production
    }

    function test_depositTracksPendingAndEmits() public {
        vm.expectEmit(true, false, false, true);
        emit PaySplitVault.Deposited(user, 1 ether, block.timestamp);
        vm.prank(user);
        vault.deposit{ value: 1 ether }();
        assertEq(vault.pending(user), 1 ether);
    }

    function test_depositZeroReverts() public {
        vm.prank(user);
        vm.expectRevert(PaySplitVault.ZeroAmount.selector);
        vault.deposit{ value: 0 }();
    }

    function test_setSplitValidation() public {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(PaySplitVault.InvalidBps.selector, 10_001));
        vault.setSplit(savings, 10_001);

        vm.prank(user);
        vm.expectRevert(PaySplitVault.InvalidSavings.selector);
        vault.setSplit(address(0), 3_000);
    }

    function test_executeSplitThirtyPercent() public {
        vm.prank(user);
        vault.setSplit(savings, 3_000);
        vm.prank(user);
        vault.deposit{ value: 0.01 ether }();

        uint256 savingsBefore = savings.balance;
        vm.expectEmit(true, false, false, true);
        emit PaySplitVault.SplitExecuted(user, 0.01 ether, 0.003 ether, 0.007 ether);
        vault.executeSplit(rsc, user, 0.01 ether);

        assertEq(savings.balance - savingsBefore, 0.003 ether, "savings swept 30%");
        assertEq(vault.spendable(user), 0.007 ether, "70% spendable");
        assertEq(vault.pending(user), 0, "pending cleared");
    }

    function test_executeSplitWithoutConfigCreditsAllSpendable() public {
        vm.prank(user);
        vault.deposit{ value: 1 ether }();
        vault.executeSplit(rsc, user, 1 ether);
        assertEq(vault.spendable(user), 1 ether);
        assertEq(savings.balance, 0);
    }

    function test_executeSplitRejectsWrongSender() public {
        vm.prank(user);
        vault.deposit{ value: 1 ether }();
        vm.expectRevert(
            abi.encodeWithSelector(AbstractCallback.CallbackNotAuthorized.selector, stranger, rsc)
        );
        vault.executeSplit(stranger, user, 1 ether);
    }

    function test_executeSplitCapsAtPending() public {
        vm.prank(user);
        vault.setSplit(savings, 3_000);
        vm.prank(user);
        vault.deposit{ value: 0.4 ether }();
        vault.executeSplit(rsc, user, 1 ether); // event amount above pending
        assertEq(vault.pending(user), 0);
        assertEq(vault.spendable(user), 0.28 ether);
        assertEq(savings.balance, 0.12 ether);
    }

    function test_withdrawSpendable() public {
        vm.prank(user);
        vault.deposit{ value: 1 ether }();
        vault.executeSplit(rsc, user, 1 ether);
        uint256 before = user.balance;
        vm.prank(user);
        vault.withdraw();
        assertEq(user.balance - before, 1 ether);
        assertEq(vault.spendable(user), 0);
    }

    function test_withdrawPendingSafetyValve() public {
        vm.prank(user);
        vault.deposit{ value: 0.5 ether }();
        uint256 before = user.balance;
        vm.prank(user);
        vault.withdrawPending();
        assertEq(user.balance - before, 0.5 ether);
        // A late callback for the same deposit now splits nothing.
        vault.executeSplit(rsc, user, 0.5 ether);
        assertEq(vault.spendable(user), 0);
    }
}
