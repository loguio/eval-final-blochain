// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {SimpleVotingSystem} from "../src/SimpleVotingSystem.sol";
import {VotingNFT} from "../src/VotingNFT.sol";

contract VotingSystemTest is Test {
    SimpleVotingSystem public voting;
    VotingNFT public nft;

    address public admin = address(0xAD);
    address public founder = address(0xF0);
    address public withdrawer = address(0x111);
    address public voter = address(0xDE);
    address public candidateWallet = address(0xCA);

    function setUp() public {
        vm.startPrank(admin);
        voting = new SimpleVotingSystem();
        
        voting.grantRole(voting.FOUNDER_ROLE(), founder);
        voting.grantRole(voting.WITHDRAWER_ROLE(), withdrawer);
        
        nft = VotingNFT(address(voting.voteNFT()));
        vm.stopPrank();
    }

    function test_WorkflowProgression() public {
        vm.startPrank(admin);
        
        voting.addCandidate("Alice", payable(candidateWallet));
        
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.FOUND_CANDIDATES);
        assertEq(uint(voting.workflowStatus()), 1);

        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.VOTE);
        assertEq(voting.votePhaseSetAt(), block.timestamp);
        
        vm.stopPrank();
    }

    function test_VoteTimeLock() public {
        vm.prank(admin);
        voting.addCandidate("Alice", payable(candidateWallet));
        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.FOUND_CANDIDATES);
        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.VOTE);

        vm.prank(voter);
        vm.expectRevert(SimpleVotingSystem.VoteNotOpenYet.selector);
        voting.vote(1);

        vm.warp(block.timestamp + 1 hours + 1 seconds);

        vm.prank(voter);
        voting.vote(1);
        assertEq(nft.balanceOf(voter), 1);
    }

    function test_Funding() public {
        vm.prank(admin);
        voting.addCandidate("Alice", payable(candidateWallet));
        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.FOUND_CANDIDATES);

        vm.deal(founder, 10 ether);
        vm.prank(founder);
        voting.fundCandidate{value: 1 ether}(1);

        SimpleVotingSystem.Candidate memory c = voting.getCandidate(1);
        assertEq(c.fundsReceived, 1 ether);
        assertEq(candidateWallet.balance, 1 ether);
    }

    function test_WithdrawByWithdrawer() public {
        vm.deal(address(voting), 5 ether);

        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.FOUND_CANDIDATES);
        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.VOTE);
        vm.prank(admin);
        voting.setWorkflowStatus(SimpleVotingSystem.WorkflowStatus.COMPLETED);

        uint256 initialBal = withdrawer.balance;
        vm.prank(withdrawer);
        voting.withdraw(payable(withdrawer), 0); 

        assertEq(withdrawer.balance, initialBal + 5 ether);
    }
}