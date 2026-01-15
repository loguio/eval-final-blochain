// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Script} from "forge-std/Script.sol";
import {SimpleVotingSystem} from "../src/SimpleVotingSystem.sol";

contract DeployVotingSystem is Script {
    function run() external returns (SimpleVotingSystem voting) {
        uint256 pk = vm.envUint("SEPOLIA_PRIVATE_KEY");
        address founder = vm.envOr("FOUNDER_ADDRESS", address(0));
        address withdrawer = vm.envOr("WITHDRAWER_ADDRESS", address(0));

        vm.startBroadcast(pk);
        voting = new SimpleVotingSystem();

        if (founder != address(0)) {
            voting.grantRole(voting.FOUNDER_ROLE(), founder);
        }
        if (withdrawer != address(0)) {
            voting.grantRole(voting.WITHDRAWER_ROLE(), withdrawer);
        }

        vm.stopBroadcast();
    }
}