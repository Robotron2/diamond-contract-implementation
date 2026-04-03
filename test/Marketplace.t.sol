// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {Diamond} from "../contracts/Diamond.sol";
import {RobotronToken} from "../contracts/RobotronToken.sol";
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {ERC721Facet} from "../contracts/facets/ERC721Facet.sol";
import {MarketplaceFacet} from "../contracts/facets/MarketplaceFacet.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";
import {DiamondInit} from "../contracts/upgradeInitializers/DiamondInit.sol";
import {DiamondUpgradeHelper} from "./helpers/DiamondUpgradeHelper.sol";

error ERC20InsufficientAllowance(address spender, uint256 allowance, uint256 needed);

contract MarketplaceFacetTest is Test, DiamondUpgradeHelper {
    Diamond diamond;
    RobotronToken rbnt;

    ERC721Facet nftEngine;
    MarketplaceFacet marketplace;

    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    uint256 constant LISTING_PRICE = 50 ether;

    function setUp() public {
        DiamondCutFacet cutFacet = new DiamondCutFacet();
        diamond = new Diamond(address(this), address(cutFacet));

        rbnt = new RobotronToken();
        rbnt.transferOwnership(address(diamond));

        ERC721Facet erc721Impl = new ERC721Facet();
        MarketplaceFacet marketplaceImpl = new MarketplaceFacet();
        DiamondInit diamondInit = new DiamondInit();

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](2);
        cuts[0] = buildAddCutByName(address(erc721Impl), "ERC721Facet");
        cuts[1] = buildAddCutByName(address(marketplaceImpl), "MarketplaceFacet");

        address[] memory testAdmins = new address[](1);
        testAdmins[0] = address(this);

        bytes memory initPayload = abi.encodeWithSelector(DiamondInit.init.selector, address(rbnt), testAdmins, 1);

        executeDiamondCut(IDiamondCut(address(diamond)), cuts, address(diamondInit), initPayload);

        nftEngine = ERC721Facet(address(diamond));
        marketplace = MarketplaceFacet(address(diamond));

        // Give Alice NFT
        vm.prank(address(diamond));
        nftEngine.mint(alice, 1);

        //Give Bob some RobotronTokens so he can shop
        // Since the Diamond owns the token, we prank as the Diamond to mint
        vm.prank(address(diamond));
        rbnt.mint(bob, 1000 ether);
    }

    function testListItem() public {
        vm.prank(alice);
        marketplace.listItem(1, LISTING_PRICE);

        // Verify the Diamond escrowed the NFT
        assertEq(nftEngine.ownerOf(1), address(diamond));

        assertEq(marketplace.getListing(1).seller, alice);
        assertEq(marketplace.getListing(1).price, LISTING_PRICE);
        assertTrue(marketplace.getListing(1).isActive);
    }

    function testCancelListing() public {
        // Alice lists the item
        vm.prank(alice);
        marketplace.listItem(1, LISTING_PRICE);

        // Alice cancels the item
        vm.prank(alice);
        marketplace.cancelListing(1);

        assertEq(nftEngine.ownerOf(1), alice);

        assertFalse(marketplace.getListing(1).isActive);
    }

    function testBuyItem() public {
        // Alice lists the item
        vm.prank(alice);
        marketplace.listItem(1, LISTING_PRICE);

        // Bob approves the Diamond to spend his RobotronTokens
        vm.prank(bob);
        rbnt.approve(address(diamond), LISTING_PRICE);

        // Bob buys the item
        vm.prank(bob);
        marketplace.buyItem(1);

        // Bob should now own the NFT
        assertEq(nftEngine.ownerOf(1), bob);

        // Alice should have received the tokens
        assertEq(rbnt.balanceOf(alice), LISTING_PRICE);

        // Bob's token balance should have decreased
        assertEq(rbnt.balanceOf(bob), 1000 ether - LISTING_PRICE);

        // The listing should be deactivated/deleted
        assertFalse(marketplace.getListing(1).isActive);
    }

    function testCannotBuyWithoutApproval() public {
        vm.prank(alice);
        marketplace.listItem(1, LISTING_PRICE);

        vm.prank(bob);

        vm.expectRevert(abi.encodeWithSelector(ERC20InsufficientAllowance.selector, address(diamond), 0, LISTING_PRICE));
        marketplace.buyItem(1);
    }
}
