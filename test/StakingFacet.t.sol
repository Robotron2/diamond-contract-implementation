// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {Diamond} from "../contracts/Diamond.sol";
import {RobotronToken} from "../contracts/RobotronToken.sol";
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {ERC721Facet} from "../contracts/facets/ERC721Facet.sol";
import {StakingFacet} from "../contracts/facets/StakingFacet.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";

import {DiamondInit} from "../contracts/upgradeInitializers/DiamondInit.sol";
import {DiamondUpgradeHelper} from "./helpers/DiamondUpgradeHelper.sol";

contract StakingFacetTest is Test, DiamondUpgradeHelper {
    Diamond diamond;
    RobotronToken rbnt;

    ERC721Facet nftEngine;
    StakingFacet stakingEngine;

    address alice = address(0xA11CE);

    function setUp() public {
        DiamondCutFacet cutFacet = new DiamondCutFacet();
        diamond = new Diamond(address(this), address(cutFacet));

        rbnt = new RobotronToken();
        rbnt.transferOwnership(address(diamond));

        ERC721Facet erc721Impl = new ERC721Facet();
        StakingFacet stakingImpl = new StakingFacet();

        DiamondInit diamondInit = new DiamondInit();

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](2);
        cuts[0] = buildAddCutByName(address(erc721Impl), "ERC721Facet");
        cuts[1] = buildAddCutByName(address(stakingImpl), "StakingFacet");

        address[] memory testAdmins = new address[](1);
        testAdmins[0] = address(this);

        bytes memory initPayload = abi.encodeWithSelector(
            DiamondInit.init.selector,
            address(rbnt), // _rewardToken
            testAdmins, // _signers
            1 // _requiredSignatures
        );

        // Inlude init contract and Payload into the cut
        executeDiamondCut(IDiamondCut(address(diamond)), cuts, address(diamondInit), initPayload);

        nftEngine = ERC721Facet(address(diamond));
        stakingEngine = StakingFacet(address(diamond));

        //Prank as diamond since it owns itself
        vm.prank(address(diamond));
        nftEngine.mint(alice, 1);
    }

    function testStakeNFT() public {
        assertEq(nftEngine.ownerOf(1), alice);

        vm.prank(alice);
        stakingEngine.stake(1);

        assertEq(nftEngine.ownerOf(1), address(diamond));

        assertEq(nftEngine.balanceOf(alice), 0);
        assertEq(nftEngine.balanceOf(address(diamond)), 1);
    }

    function testCannotStakeUnownedNFT() public {
        address bob = address(0xB0B);

        vm.prank(bob);
        vm.expectRevert("Staking: Caller does not own this NFT");
        stakingEngine.stake(1);
    }

    function testCalculateAndClaimRewards() public {
        vm.prank(alice);
        stakingEngine.stake(1);

        vm.warp(block.timestamp + 1 days);

        uint256 expectedReward = 10 ether;
        uint256 pendingRewards = stakingEngine.calculateRewards(1);
        assertEq(pendingRewards, expectedReward);

        vm.prank(alice);
        stakingEngine.claimRewards(1);

        // Check balances directly on the rbnt token
        assertEq(rbnt.balanceOf(alice), expectedReward);
        assertEq(stakingEngine.calculateRewards(1), 0);
    }

    function testUnstakeReturnsNFTAndRewards() public {
        vm.prank(alice);
        stakingEngine.stake(1);

        vm.warp(block.timestamp + 2.5 days);

        vm.prank(alice);
        stakingEngine.unstake(1);

        assertEq(nftEngine.ownerOf(1), alice);

        // Check balances directly on the rbnt token
        assertEq(rbnt.balanceOf(alice), 25 ether);
        assertEq(stakingEngine.calculateRewards(1), 0);
    }

    function testCannotClaimOrUnstakeSomeoneElsesNFT() public {
        address bob = address(0xB0B);

        vm.prank(alice);
        stakingEngine.stake(1);

        vm.warp(block.timestamp + 1 days);

        vm.prank(bob);
        vm.expectRevert("Staking: Not the staker");
        stakingEngine.claimRewards(1);

        vm.prank(bob);
        vm.expectRevert("Staking: Not the staker");
        stakingEngine.unstake(1);
    }
}
