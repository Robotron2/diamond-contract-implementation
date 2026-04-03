// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {Diamond} from "../contracts/Diamond.sol";
import {RobotronToken} from "../contracts/RobotronToken.sol";
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {ERC721Facet} from "../contracts/facets/ERC721Facet.sol";
import {LendingFacet} from "../contracts/facets/LendingFacet.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";
import {DiamondInit} from "../contracts/upgradeInitializers/DiamondInit.sol";
import {DiamondUpgradeHelper} from "./helpers/DiamondUpgradeHelper.sol";

contract LendingFacetTest is Test, DiamondUpgradeHelper {
    Diamond diamond;
    RobotronToken rbnt;

    ERC721Facet nftEngine;
    LendingFacet lendingEngine;

    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    uint256 constant PRINCIPAL = 100 ether;
    uint256 constant REPAYMENT = 110 ether;
    uint256 constant DURATION = 7 days;

    function setUp() public {
        DiamondCutFacet cutFacet = new DiamondCutFacet();
        diamond = new Diamond(address(this), address(cutFacet));

        rbnt = new RobotronToken();
        rbnt.transferOwnership(address(diamond));

        ERC721Facet erc721Impl = new ERC721Facet();
        LendingFacet lendingImpl = new LendingFacet();
        DiamondInit diamondInit = new DiamondInit();

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](2);
        cuts[0] = buildAddCutByName(address(erc721Impl), "ERC721Facet");
        cuts[1] = buildAddCutByName(address(lendingImpl), "LendingFacet");

        address[] memory testAdmins = new address[](1);
        testAdmins[0] = address(this);

        bytes memory initPayload = abi.encodeWithSelector(DiamondInit.init.selector, address(rbnt), testAdmins, 1);

        executeDiamondCut(IDiamondCut(address(diamond)), cuts, address(diamondInit), initPayload);

        nftEngine = ERC721Facet(address(diamond));
        lendingEngine = LendingFacet(address(diamond));

        vm.startPrank(address(diamond));

        //  Alice NFT #1
        nftEngine.mint(alice, 1);

        //  Alice 50 RBNT --> Borrower
        rbnt.mint(alice, 50 ether);

        //  Bob 1000 RBNT -->Lender
        rbnt.mint(bob, 1000 ether);

        vm.stopPrank();
    }

    function testRequestLoan() public {
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        // Assert the Diamond escrowed the NFT
        assertEq(nftEngine.ownerOf(1), address(diamond));

        // ASserte loan terms
        assertEq(lendingEngine.getLoan(1).borrower, alice);
        assertEq(lendingEngine.getLoan(1).principalAmount, PRINCIPAL);
        assertEq(lendingEngine.getLoan(1).repaymentAmount, REPAYMENT);
        assertFalse(lendingEngine.getLoan(1).isActive);
    }

    function testCancelLoanRequest() public {
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        vm.prank(alice);
        lendingEngine.cancelLoanRequest(1);

        // Assert Alice got her NFT back
        assertEq(nftEngine.ownerOf(1), alice);

        // Assert the loan was wiped
        assertEq(lendingEngine.getLoan(1).borrower, address(0));
    }

    function testFundLoan() public {
        // Alice requests
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        // Bob approves and funds
        vm.startPrank(bob);
        rbnt.approve(address(diamond), PRINCIPAL);
        lendingEngine.fundLoan(1);
        vm.stopPrank();

        // Assert Bob's balance went down and Alice's went up (50 + 100 = 150)
        assertEq(rbnt.balanceOf(bob), 900 ether);
        assertEq(rbnt.balanceOf(alice), 150 ether);

        // Assert the loan is now active
        assertTrue(lendingEngine.getLoan(1).isActive);
        assertEq(lendingEngine.getLoan(1).lender, bob);
    }

    function testRepayLoanHappyPath() public {
        // Alice requests
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        // Bob funds
        vm.startPrank(bob);
        rbnt.approve(address(diamond), PRINCIPAL);
        lendingEngine.fundLoan(1);
        vm.stopPrank();

        // Fast-forward 3 days (within the 7-day duration)
        vm.warp(block.timestamp + 3 days);

        // Alice repays (She owes 110 RBNT)
        vm.startPrank(alice);
        rbnt.approve(address(diamond), REPAYMENT);
        lendingEngine.repayLoan(1);
        vm.stopPrank();

        // Assert Alice got the NFT back
        assertEq(nftEngine.ownerOf(1), alice);

        // Assert Bob got his principal + interest (900 + 110 = 1010)
        assertEq(rbnt.balanceOf(bob), 1010 ether);

        // Assert the loan is wiped
        assertFalse(lendingEngine.getLoan(1).isActive);
    }

    function testLiquidateLoanSadPath() public {
        // Alice requests
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        // Bob funds
        vm.startPrank(bob);
        rbnt.approve(address(diamond), PRINCIPAL);
        lendingEngine.fundLoan(1);
        vm.stopPrank();

        // Fast-forward 8 days
        vm.warp(block.timestamp + 8 days);

        // Bob liquidates
        vm.prank(bob);
        lendingEngine.liquidateLoan(1);

        // Assert Bob seized the NFT
        assertEq(nftEngine.ownerOf(1), bob);

        // Assert Alice gets to keep the borrowed money
        assertEq(rbnt.balanceOf(alice), 150 ether);

        // Assert the loan is wiped
        assertFalse(lendingEngine.getLoan(1).isActive);
    }

    function testCannotLiquidateBeforeDefault() public {
        // Alice requests
        vm.prank(alice);
        lendingEngine.requestLoan(1, PRINCIPAL, REPAYMENT, DURATION);

        // Bob funds
        vm.startPrank(bob);
        rbnt.approve(address(diamond), PRINCIPAL);
        lendingEngine.fundLoan(1);
        vm.stopPrank();

        // Fast-forward  5 days
        vm.warp(block.timestamp + 5 days);

        vm.prank(bob);
        vm.expectRevert("Lending: Loan is not past due yet");
        lendingEngine.liquidateLoan(1);
    }
}
