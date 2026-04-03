// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage, StakeInfo} from "../storage/AppStorage.sol";
import {LibERC721} from "../libraries/LibERC721.sol";

// 1. Define the interface so the Diamond knows how to talk to RobotronToken
interface IRewardToken {
    function mint(address to, uint256 amount) external;
}

contract StakingFacet {
    AppStorage internal s;

    // 10RBNT/NFT/DAY
    uint256 public constant REWARD_RATE_PER_DAY = 10 ether;

    // --- Events ---
    event Staked(address indexed user, uint256 indexed tokenId, uint256 timestamp);
    event Unstaked(address indexed user, uint256 indexed tokenId, uint256 rewardAmount);
    event RewardsClaimed(address indexed user, uint256 indexed tokenId, uint256 rewardAmount);

    function stake(uint256 tokenId) external {
        require(LibERC721.ownerOf(tokenId) == msg.sender, "Staking: Caller does not own this NFT");

        LibERC721.transfer(msg.sender, address(this), tokenId);

        s.stakes[tokenId] = StakeInfo({staker: msg.sender, timestamp: block.timestamp, accumulatedRewards: 0});

        emit Staked(msg.sender, tokenId, block.timestamp);
    }

    function calculateRewards(uint256 tokenId) public view returns (uint256) {
        StakeInfo memory stakeInfo = s.stakes[tokenId];

        if (stakeInfo.staker == address(0)) return 0;

        uint256 timeStaked = block.timestamp - stakeInfo.timestamp;

        uint256 pendingRewards = (timeStaked * REWARD_RATE_PER_DAY) / 1 days;

        return stakeInfo.accumulatedRewards + pendingRewards;
    }

    function claimRewards(uint256 tokenId) public {
        StakeInfo storage stakeInfo = s.stakes[tokenId];
        require(stakeInfo.staker == msg.sender, "Staking: Not the staker");

        uint256 rewards = calculateRewards(tokenId);
        require(rewards > 0, "Staking: No rewards to claim");

        stakeInfo.timestamp = block.timestamp;
        stakeInfo.accumulatedRewards = 0;

        IRewardToken(s.rewardTokenAddress).mint(msg.sender, rewards);

        emit RewardsClaimed(msg.sender, tokenId, rewards);
    }

    function unstake(uint256 tokenId) external {
        StakeInfo storage stakeInfo = s.stakes[tokenId];
        require(stakeInfo.staker == msg.sender, "Staking: Not the staker");

        uint256 rewards = calculateRewards(tokenId);

        if (rewards > 0) {
            IRewardToken(s.rewardTokenAddress).mint(msg.sender, rewards);
            emit RewardsClaimed(msg.sender, tokenId, rewards);
        }

        delete s.stakes[tokenId];

        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit Unstaked(msg.sender, tokenId, rewards);
    }
}
