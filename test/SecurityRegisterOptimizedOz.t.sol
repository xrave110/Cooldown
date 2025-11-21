// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {SecurityRegisterOptimizedOz} from "../src/SecurityRegisterOptimizedOz.sol";

contract SecurityRegisterOptimizedOzTest is Test {
    SecurityRegisterOptimizedOz public securityRegister;

    uint256 private nrOfCalls = 0;

    function setUp() public {
        securityRegister = new SecurityRegisterOptimizedOz();
    }

    function test_depositWithinRangeOz(uint256 amount, uint256 waitTime) public {
        amount = bound(amount, 1, 999 ether); // Ensure amount is within range
        waitTime = bound(waitTime, 0, 2 days - 1); // Ensure waitTime is within range
        // Simulate a deposit
        address user = address(0x123);
        // uint256 time = block.timestamp;

        // Call the deposit function
        vm.prank(user);
        securityRegister.registerDeposit(uint208(amount));

        // Check the user's deposit checkpoints
        SecurityRegisterOptimizedOz.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user);
        assertEq(checkpoints[0].depositAmount, amount);
        // assertEq(checkpoints[0].depositTime, time);

        uint256 liquidFunds = securityRegister.getLiquidFunds(user);
        assertEq(liquidFunds, 0);
        console.log("Timestamp: ", block.timestamp);
        vm.warp(block.timestamp + waitTime);
        vm.roll(1);
        liquidFunds = securityRegister.getLiquidFunds(user);
        assertEq(liquidFunds, 0);

        vm.warp(block.timestamp + 2 days);
        vm.roll(1);
        liquidFunds = securityRegister.getLiquidFunds(user);
        assertEq(liquidFunds, amount);
    }

    function test_depositOutsideRangeOz(uint256 amount) public {
        amount = bound(amount, 1001 ether, 5000 ether); // Ensure amount is outside range
        // Simulate a deposit
        address user = address(0x123);
        uint256 time = block.timestamp;
        // Call the deposit function
        vm.startPrank(user);
        vm.expectRevert("Deposit amount exceeds max deposit");
        securityRegister.registerDeposit(uint208(amount));
        vm.stopPrank();

        securityRegister.increaseTrustPoints(user, 101);

        vm.prank(user);
        securityRegister.registerDeposit(uint208(amount));
        // Check the user's deposit checkpoints
        SecurityRegisterOptimizedOz.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user);
        assertEq(checkpoints[0].depositAmount, amount);
        assertEq(checkpoints[0].depositTime, time);
    }

    function test_unregisterDepositOz(uint256 withdrawAmount) public {
        address user = address(0x123);
        uint256 amount = 100 ether;
        withdrawAmount = bound(withdrawAmount, 1, amount - 1);

        test_depositWithinRangeOz(amount, 0);

        // Withdraw part of the deposit
        vm.prank(user);
        securityRegister.unregisterDeposit(uint208(withdrawAmount));

        // Check the user's deposit checkpoints after withdrawal
        SecurityRegisterOptimizedOz.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user);
        assertEq(checkpoints[0].depositAmount, amount - withdrawAmount);
    }

    function test_multipleDepositsAndWithdrawalsOz() public {
        address user = address(0x123);
        vm.startPrank(user);

        uint256 nrOfIterations = 9999;

        for (uint256 i = 0; i < nrOfIterations; i++) {
            console.log("test deposit ", i);
            securityRegister.registerDeposit(1 ether);
        }
        for (uint256 i = 0; i < nrOfIterations; i++) {
            console.log("test withdraw ", i);
            securityRegister.unregisterDeposit(0.8 ether);
        }
        vm.stopPrank();
        vm.warp(block.timestamp + 2 days);
        vm.roll(1);
        console.log("nrOfIterations * 10 ** 18: ", nrOfIterations * 10 ** 18);
        console.log("(nrOfIterations * (8 * (10 ** 17))): ", (nrOfIterations * (8 * (10 ** 17))));
        console.log("diff: ", nrOfIterations * 10 ** 18 - (nrOfIterations * (8 * (10 ** 17))));
        console.log("liquidFunds: ", securityRegister.getLiquidFunds(user));
        assertEq(securityRegister.getLiquidFunds(user), nrOfIterations * 10 ** 18 - (nrOfIterations * (8 * (10 ** 17))));
        assertEq(securityRegister.getUserDepositCheckpoints(user).length, 2000);
    }
}
