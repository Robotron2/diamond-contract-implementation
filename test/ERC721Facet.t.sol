// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {Diamond} from "../contracts/Diamond.sol";
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {SvgFacet} from "../contracts/facets/SvgFacet.sol";
import {ERC721Facet} from "../contracts/facets/ERC721Facet.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";

import {DiamondUpgradeHelper} from "../test/helpers/DiamondUpgradeHelper.sol";

contract DiamondTest is Test, DiamondUpgradeHelper {
    Diamond diamond;
    ERC721Facet erc721;

    function setUp() public {
        DiamondCutFacet cutFacet = new DiamondCutFacet();
        diamond = new Diamond(address(this), address(cutFacet));

        ERC721Facet facet = new ERC721Facet();
        SvgFacet svgFacet = new SvgFacet();

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](2);

        // 3. Build cuts for BOTH facets
        cuts[0] = buildAddCutByName(address(facet), "ERC721Facet");
        cuts[1] = buildAddCutByName(address(svgFacet), "SvgFacet");

        // Execute the cut using the helper's wrapper
        executeDiamondCut(IDiamondCut(address(diamond)), cuts, address(0), "");

        erc721 = ERC721Facet(address(diamond));
    }

    function testMint() public {
        erc721.mint(address(this), 1);

        assertEq(erc721.ownerOf(1), address(this));
        assertEq(erc721.balanceOf(address(this)), 1);
    }

    // User A can approve User B, and User B can successfully move the token on User A's behalf.
    function testApproveAndTransferFrom() public {
        address alice = address(1);
        address bob = address(2);

        // Mint token 1 to Alice
        erc721.mint(alice, 1);

        // Alice approves Bob to manage token 1
        vm.prank(alice);
        erc721.approve(bob, 1);

        // Verify Bob is now the approved address
        assertEq(erc721.getApproved(1), bob);

        // Bob transfers token 1 from Alice to himself
        vm.prank(bob);
        erc721.transferFrom(alice, bob, 1);

        assertEq(erc721.ownerOf(1), bob);
        assertEq(erc721.balanceOf(alice), 0);
        assertEq(erc721.balanceOf(bob), 1);
    }

    function testTransferClearsApproval() public {
        address alice = address(1);
        address bob = address(2);
        address charlie = address(3);

        erc721.mint(alice, 1);

        // Alice approves Bob
        vm.prank(alice);
        erc721.approve(bob, 1);

        // Alice decides to transfer to Charlie instead
        vm.prank(alice);
        erc721.transferFrom(alice, charlie, 1);

        assertEq(erc721.getApproved(1), address(0));
    }

    function testSetApprovalForAll() public {
        address alice = address(1);
        address marketplace = address(2);
        address buyer = address(3);

        erc721.mint(alice, 1);
        erc721.mint(alice, 2);

        // Alice grants blanket approval to the marketplace
        vm.prank(alice);
        erc721.setApprovalForAll(marketplace, true);

        // Verify state
        assertTrue(erc721.isApprovedForAll(alice, marketplace));

        // Marketplace transfers token 1 to a buyer
        vm.prank(marketplace);
        erc721.transferFrom(alice, buyer, 1);

        // Verify the buyer got it
        assertEq(erc721.ownerOf(1), buyer);
    }

    function testTransferFromRevertsIfNotApproved() public {
        address alice = address(1);
        address thief = address(2);

        erc721.mint(alice, 1);

        // Thief attempts to steal Alice's token without approval
        vm.prank(thief);

        vm.expectRevert("ERC721: caller is not token owner nor approved");
        erc721.transferFrom(alice, thief, 1);
    }

    function testMintAndGenerateSVG() public {
        address alice = address(1);

        erc721.mint(alice, 1);

        // Verify ownership
        assertEq(erc721.ownerOf(1), alice);

        string memory generatedURI = SvgFacet(address(diamond)).tokenURI(1);

        console.log("=== GENERATED ON-CHAIN NFT ===");
        console.log(generatedURI);
        console.log("==============================");

        assertTrue(bytes(generatedURI).length > 0);
    }
}
