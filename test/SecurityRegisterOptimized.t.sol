// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {SecurityRegisterOptimized} from "../src/SecurityRegisterOptimized.sol";

contract SecurityRegisterOptimizedTest is Test {
    SecurityRegisterOptimized public securityRegister;

    uint256 private nrOfCalls = 0;
    address tokenAddr = address(makeAddr("USDC"));

    function setUp() public {
        securityRegister = new SecurityRegisterOptimized();
    }

    function test_depositWithinRangeOptimized(uint256 amount, uint256 waitTime) public {
        amount = bound(amount, 1, 999 ether); // Ensure amount is within range
        waitTime = bound(waitTime, 0, 2 days - 1); // Ensure waitTime is within range
        // Simulate a deposit
        address user = address(0x123);
        // uint256 time = block.timestamp;

        // Call the deposit function
        vm.prank(user);
        securityRegister.registerDeposit(uint208(amount), tokenAddr);

        // Check the user's deposit checkpoints
        SecurityRegisterOptimized.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user, tokenAddr);
        assertEq(checkpoints[0].depositAmount, amount);
        // assertEq(checkpoints[0].depositTime, time);

        uint256 liquidFunds = securityRegister.getLiquidFunds(user, tokenAddr);
        assertEq(liquidFunds, 0);
        console.log("Timestamp: ", block.timestamp);
        vm.warp(block.timestamp + waitTime);
        vm.roll(1);
        liquidFunds = securityRegister.getLiquidFunds(user, tokenAddr);
        assertEq(liquidFunds, 0);

        vm.warp(block.timestamp + 2 days);
        vm.roll(1);
        liquidFunds = securityRegister.getLiquidFunds(user, tokenAddr);
        assertEq(liquidFunds, amount);
    }

    function test_depositOutsideRangeOptimized(uint256 amount) public {
        amount = bound(amount, 1001 ether, 5000 ether); // Ensure amount is outside range
        // Simulate a deposit
        address user = address(0x123);
        uint256 time = block.timestamp;
        // Call the deposit function
        vm.startPrank(user);
        vm.expectRevert("Deposit amount exceeds max deposit");
        securityRegister.registerDeposit(uint208(amount), tokenAddr);
        vm.stopPrank();

        securityRegister.increaseTrustPoints(user, 101);

        vm.prank(user);
        securityRegister.registerDeposit(uint208(amount), tokenAddr);
        // Check the user's deposit checkpoints
        SecurityRegisterOptimized.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user, tokenAddr);
        assertEq(checkpoints[0].depositAmount, amount);
        assertEq(checkpoints[0].depositTime, time);
    }

    function test_unregisterDepositOptimized(uint256 withdrawAmount) public {
        address user = address(0x123);
        uint256 amount = 100 ether;
        withdrawAmount = bound(withdrawAmount, 1, amount - 1);

        test_depositWithinRangeOptimized(amount, 0);

        // Withdraw part of the deposit
        vm.prank(user);
        securityRegister.unregisterDeposit(uint208(withdrawAmount), tokenAddr);

        // Check the user's deposit checkpoints after withdrawal
        SecurityRegisterOptimized.DepositCheckpoints[] memory checkpoints =
            securityRegister.getUserDepositCheckpoints(user, tokenAddr);
        assertEq(checkpoints[0].depositAmount, amount - withdrawAmount);
    }

    function test_multipleDepositsAndWithdrawalsOptimized() public {
        address user = address(0x123);
        vm.startPrank(user);

        uint256 nrOfIterations = 9999;

        for (uint256 i = 0; i < nrOfIterations; i++) {
            console.log("test deposit ", i);
            securityRegister.registerDeposit(1 ether, tokenAddr);
        }
        for (uint256 i = 0; i < nrOfIterations; i++) {
            console.log("test withdraw ", i);
            securityRegister.unregisterDeposit(0.8 ether, tokenAddr);
        }
        vm.stopPrank();
        vm.warp(block.timestamp + 2 days);
        vm.roll(1);
        assertEq(
            securityRegister.getLiquidFunds(user, tokenAddr),
            nrOfIterations * 10 ** 18 - (nrOfIterations * 8 * 10 ** 17)
        );
        assertEq(securityRegister.getUserDepositCheckpoints(user, tokenAddr).length, 2000);
    }
}
