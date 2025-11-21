// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {SecurityRegisterMapping} from "../src/SecurityRegisterMapping.sol";

contract SecurityRegisterMappingTest is Test {
    SecurityRegisterMapping public securityRegister;

    uint256 private nrOfCalls = 0;

    function setUp() public {
        securityRegister = new SecurityRegisterMapping();
    }

    function test_depositWithinRangeMapping(uint256 amount, uint256 waitTime) public {
        amount = bound(amount, 1, 999 ether); // Ensure amount is within range
        waitTime = bound(waitTime, 0, 2 days - 1); // Ensure waitTime is within range
        // Simulate a deposit
        address user = address(0x123);
        // uint256 time = block.timestamp;

        // Call the deposit function
        vm.prank(user);
        securityRegister.registerDeposit(amount);

        // Check the user's deposit checkpoints
        SecurityRegisterMapping.DepositCheckpoints[] memory checkpoints =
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

    function test_depositOutsideRangeMapping(uint256 amount) public {
        amount = bound(amount, 1001 ether, 5000 ether); // Ensure amount is outside range
        // Simulate a deposit
        address user = address(0x123);
        uint256 time = block.timestamp;
        // Call the deposit function
        vm.startPrank(user);
        vm.expectRevert("Deposit amount exceeds max deposit");
        securityRegister.registerDeposit(amount);
        vm.stopPrank();

        securityRegister.increaseTrustPoints(user, 101);

        vm.prank(user);
        securityRegister.registerDeposit(amount);
        // Check the user's deposit checkpoints
        SecurityRegisterMapping.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user);
        assertEq(checkpoints[0].depositAmount, amount);
        assertEq(checkpoints[0].depositTime, time);
    }

    function test_unregisterDepositMapping(uint256 withdrawAmount) public {
        address user = address(0x123);
        uint256 amount = 100 ether;
        withdrawAmount = bound(withdrawAmount, 1, amount - 1);

        test_depositWithinRangeMapping(amount, 0);

        // Withdraw part of the deposit
        vm.prank(user);
        securityRegister.unregisterDeposit(withdrawAmount);

        // Check the user's deposit checkpoints after withdrawal
        SecurityRegisterMapping.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user);
        assertEq(checkpoints[0].depositAmount, amount - withdrawAmount);
    }

    function test_multipleDepositsAndWithdrawalsMapping() public {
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
        assertEq(securityRegister.getLiquidFunds(user), nrOfIterations * 10 ** 18 - (nrOfIterations * 8 * 10 ** 17));
        assertEq(securityRegister.getUserDepositCheckpoints(user).length, 2000);
    }
}
