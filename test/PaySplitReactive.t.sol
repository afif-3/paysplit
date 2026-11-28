// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { PaySplitReactive } from "../src/PaySplitReactive.sol";
import { MockSystemContract } from "./MockSystemContract.sol";
import { IReactive } from "reactive-lib-omni/interfaces/IReactive.sol";
import { AbstractPayer } from "reactive-lib-omni/base/AbstractPayer.sol";

contract PaySplitReactiveTest is Test {
    address constant SYSTEM_ADDR = 0x8888888888888888888888888888888888888888;
    uint256 constant IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    MockSystemContract mock;
    PaySplitReactive rsc;
    address vault = address(0x1001);
    address user = address(0xA11CE);

    function setUp() public {
        mock = new MockSystemContract();
        vm.etch(SYSTEM_ADDR, address(mock).code);
        mock = MockSystemContract(payable(SYSTEM_ADDR));
        rsc = new PaySplitReactive(vault);
    }

    function test_constructorSubscribesToVaultDeposits() public view {
        (
            uint256 chainId,
            address contractAddress,
            uint256 topic0,
            uint256 topic1,
            uint256 topic2,
            uint256 topic3,
            bool exists
        ) = mock.lastSubscription();
        assertEq(chainId, 84_532);
        assertEq(contractAddress, vault);
        assertEq(topic0, uint256(keccak256("Deposited(address,uint256,uint256)")));
        assertEq(topic1, IGNORE);
        assertEq(topic2, IGNORE);
        assertEq(topic3, IGNORE);
        assertTrue(exists);
        assertEq(mock.subscriptionCount(), 1);
    }

    function _depositLog(address from, uint256 amount) internal view returns (IReactive.LogRecord memory) {
        return IReactive.LogRecord({
            chainId: 84_532,
            contractAddress: from,
            topic0: uint256(keccak256("Deposited(address,uint256,uint256)")),
            topic1: uint256(uint160(user)),
            topic2: 0,
            topic3: 0,
            data: abi.encode(amount, uint256(1_700_000_000)),
            blockNumber: 1,
            opCode: 0,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
    }

    function test_reactRequestsCallbackWithInjectedSenderSlot() public {
        vm.prank(SYSTEM_ADDR);
        rsc.react(_depositLog(vault, 0.01 ether));

        assertEq(mock.callbackCount(), 1);
        (uint256 chainId, address recipient, uint64 gasLimit, bytes memory payload) = mock.lastCallback();
        assertEq(chainId, 84_532);
        assertEq(recipient, vault);
        assertEq(gasLimit, 600_000);

        // Payload: executeSplit(address,address,uint256), tightly packed as
        // selector(4) + 3 words, with the first argument left as address(0)
        // for the network to inject the RSC id.
        assertEq(payload.length, 100);
        bytes4 selector;
        address slot;
        address gotUser;
        uint256 gotAmount;
        assembly {
            selector := mload(add(payload, 32))
            slot := mload(add(add(payload, 32), 4))
            gotUser := mload(add(add(payload, 32), 36))
            gotAmount := mload(add(add(payload, 32), 68))
        }
        assertEq(selector, bytes4(keccak256("executeSplit(address,address,uint256)")));
        assertEq(slot, address(0));
        assertEq(gotUser, user);
        assertEq(gotAmount, 0.01 ether);
    }

    function test_reactRejectsNonSystemCaller() public {
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, address(this), SYSTEM_ADDR));
        rsc.react(_depositLog(vault, 1 ether));
    }

    function test_reactIgnoresForeignContract() public {
        vm.prank(SYSTEM_ADDR);
        rsc.react(_depositLog(address(0x2002), 1 ether));
        assertEq(mock.callbackCount(), 0);
    }

    function test_reactIgnoresWrongChain() public {
        IReactive.LogRecord memory log = _depositLog(vault, 1 ether);
        log.chainId = 11155111;
        vm.prank(SYSTEM_ADDR);
        rsc.react(log);
        assertEq(mock.callbackCount(), 0);
    }
}
