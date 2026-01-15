// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {AccessControl} from "openzeppelin-contracts/contracts/access/AccessControl.sol";
import {VotingNFT} from "./VotingNFT.sol";

contract SimpleVotingSystem is AccessControl {

    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");
    bytes32 public constant FOUNDER_ROLE = keccak256("FOUNDER_ROLE");
    bytes32 public constant WITHDRAWER_ROLE = keccak256("WITHDRAWER_ROLE");

    enum WorkflowStatus {
        REGISTER_CANDIDATES,
        FOUND_CANDIDATES,
        VOTE,
        COMPLETED
    }

    WorkflowStatus public workflowStatus;
    uint256 public votePhaseSetAt;

    struct Candidate {
        uint256 id;
        string name;
        address payable wallet;
        uint256 voteCount;
        uint256 fundsReceived;
    }

    mapping(uint256 => Candidate) public candidates;
    uint256[] private _candidateIds;

    mapping(address => bool) public voters;

    VotingNFT public immutable voteNFT;

    uint256 public winnerCandidateId;
    bool public winnerDesignated;

    event CandidateRegistered(uint256 indexed candidateId, string name, address indexed wallet);
    event WorkflowStatusChanged(WorkflowStatus indexed previousStatus, WorkflowStatus indexed newStatus, uint256 timestamp);
    event VoteCast(address indexed voter, uint256 indexed candidateId, uint256 nftTokenId);
    event CandidateFunded(uint256 indexed candidateId, address indexed founder, uint256 amount);
    event WinnerDesignated(uint256 indexed candidateId, uint256 voteCount);
    event Withdrawn(address indexed withdrawer, address indexed to, uint256 amount);

    error InvalidCandidateId();
    error EmptyCandidateName();
    error ZeroAddress();
    error InvalidWorkflowStatus();
    error VoteNotOpenYet();
    error AlreadyVoted();
    error AlreadyHasVoteNFT();
    error ZeroValue();
    error WinnerAlreadyDesignated();

    modifier onlyStatus(WorkflowStatus requiredStatus) {
        if (workflowStatus != requiredStatus) revert InvalidWorkflowStatus();
        _;
    }

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ADMIN_ROLE, msg.sender);

        workflowStatus = WorkflowStatus.REGISTER_CANDIDATES;

        voteNFT = new VotingNFT(address(this));
    }

    function addCandidate(string memory name, address payable candidateWallet)
        external
        onlyRole(ADMIN_ROLE)
        onlyStatus(WorkflowStatus.REGISTER_CANDIDATES)
    {
        if (bytes(name).length == 0) revert EmptyCandidateName();
        if (candidateWallet == address(0)) revert ZeroAddress();

        uint256 candidateId = _candidateIds.length + 1;
        candidates[candidateId] = Candidate({
            id: candidateId,
            name: name,
            wallet: candidateWallet,
            voteCount: 0,
            fundsReceived: 0
        });
        _candidateIds.push(candidateId);
        emit CandidateRegistered(candidateId, name, candidateWallet);
    }

    function getCandidatesCount() external view returns (uint256) {
        return _candidateIds.length;
    }

    function getCandidate(uint256 candidateId) external view returns (Candidate memory) {
        if (!_isValidCandidateId(candidateId)) revert InvalidCandidateId();
        return candidates[candidateId];
    }

    function getTotalVotes(uint256 candidateId) external view returns (uint256) {
        if (!_isValidCandidateId(candidateId)) revert InvalidCandidateId();
        return candidates[candidateId].voteCount;
    }

    function setWorkflowStatus(WorkflowStatus newStatus) external onlyRole(ADMIN_ROLE) {
        WorkflowStatus previous = workflowStatus;

        if (uint256(newStatus) != uint256(previous) + 1) revert InvalidWorkflowStatus();

        workflowStatus = newStatus;
        uint256 ts = block.timestamp;

        if (newStatus == WorkflowStatus.VOTE) {
            votePhaseSetAt = ts;
        }

        emit WorkflowStatusChanged(previous, newStatus, ts);
    }

    function fundCandidate(uint256 candidateId)
        external
        payable
        onlyRole(FOUNDER_ROLE)
        onlyStatus(WorkflowStatus.FOUND_CANDIDATES)
    {
        if (!_isValidCandidateId(candidateId)) revert InvalidCandidateId();
        if (msg.value == 0) revert ZeroValue();

        Candidate storage c = candidates[candidateId];
        c.fundsReceived += msg.value;

        (bool ok,) = c.wallet.call{value: msg.value}("");
        require(ok, "Fund transfer failed");

        emit CandidateFunded(candidateId, msg.sender, msg.value);
    }

    function vote(uint256 candidateId) external onlyStatus(WorkflowStatus.VOTE) {
        if (!_isValidCandidateId(candidateId)) revert InvalidCandidateId();

        if (block.timestamp < votePhaseSetAt + 1 hours) revert VoteNotOpenYet();

        if (voters[msg.sender]) revert AlreadyVoted();
        if (voteNFT.balanceOf(msg.sender) > 0) revert AlreadyHasVoteNFT();

        voters[msg.sender] = true;
        candidates[candidateId].voteCount += 1;

        uint256 tokenId = voteNFT.mint(msg.sender);
        emit VoteCast(msg.sender, candidateId, tokenId);
    }

    function designateWinner() external onlyRole(ADMIN_ROLE) onlyStatus(WorkflowStatus.COMPLETED) {
        if (winnerDesignated) revert WinnerAlreadyDesignated();
        if (_candidateIds.length == 0) revert InvalidCandidateId();

        uint256 bestId = _candidateIds[0];
        uint256 bestVotes = candidates[bestId].voteCount;

        for (uint256 i = 1; i < _candidateIds.length; i++) {
            uint256 id = _candidateIds[i];
            uint256 v = candidates[id].voteCount;
            if (v > bestVotes) {
                bestVotes = v;
                bestId = id;
            }
        }

        winnerCandidateId = bestId;
        winnerDesignated = true;
        emit WinnerDesignated(bestId, bestVotes);
    }

    function withdraw(address payable to, uint256 amount)
        external
        onlyRole(WITHDRAWER_ROLE)
        onlyStatus(WorkflowStatus.COMPLETED)
    {
        if (to == address(0)) revert ZeroAddress();
        uint256 bal = address(this).balance;
        uint256 toSend = (amount == 0) ? bal : amount;
        require(toSend <= bal, "Insufficient balance");

        (bool ok,) = to.call{value: toSend}("");
        require(ok, "Withdraw failed");
        emit Withdrawn(msg.sender, to, toSend);
    }

    function _isValidCandidateId(uint256 candidateId) internal view returns (bool) {
        return candidateId > 0 && candidateId <= _candidateIds.length;
    }

    receive() external payable {}
}
