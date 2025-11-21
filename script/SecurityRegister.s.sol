// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script, console} from "forge-std/Script.sol";
import {SecurityRegister} from "../src/SecurityRegister.sol";

contract SecurityRegisterScript is Script {
    SecurityRegister public securityRegister;

    function setUp() public {}

    function run() public {
        vm.startBroadcast();

        securityRegister = new SecurityRegister();

        vm.stopBroadcast();
    }
}
