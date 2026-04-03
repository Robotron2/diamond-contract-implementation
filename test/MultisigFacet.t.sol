// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {console} from "forge-std/console.sol";

import {Diamond} from "../contracts/Diamond.sol";
import {RobotronToken} from "../contracts/RobotronToken.sol";
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {MultisigFacet} from "../contracts/facets/MultisigFacet.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";
import {DiamondInit} from "../contracts/upgradeInitializers/DiamondInit.sol";
import {DiamondUpgradeHelper} from "./helpers/DiamondUpgradeHelper.sol";

contract MockTarget {
    bool public wasCalled;
    uint256 public savedValue;

    function mockFunction(uint256 _val) external {
        wasCalled = true;
        savedValue = _val;
    }
}

contract MultisigFacetTest is Test, DiamondUpgradeHelper {
    Diamond diamond;
    RobotronToken rbnt;
    MultisigFacet multisig;
    MockTarget mockTarget;

    address admin1 = address(0x111);
    address admin2 = address(0x222);
    address admin3 = address(0x333);
    address hacker = address(0xBAD);

    function setUp() public {
        DiamondCutFacet cutFacet = new DiamondCutFacet();
        diamond = new Diamond(address(this), address(cutFacet));

        rbnt = new RobotronToken();
        mockTarget = new MockTarget();

        MultisigFacet multisigImpl = new MultisigFacet();
        DiamondInit diamondInit = new DiamondInit();

        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](1);
        cuts[0] = buildAddCutByName(address(multisigImpl), "MultisigFacet");

        address[] memory signers = new address[](3);
        signers[0] = admin1;
        signers[1] = admin2;
        signers[2] = admin3;

        bytes memory initPayload = abi.encodeWithSelector(
            DiamondInit.init.selector,
            address(rbnt),
            signers,
            2 // Required Signatures
        );

        executeDiamondCut(IDiamondCut(address(diamond)), cuts, address(diamondInit), initPayload);

        multisig = MultisigFacet(address(diamond));
    }

    function testSubmitTransaction() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 42);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        assertEq(multisig.getTransaction(0).to, address(mockTarget));
        assertEq(multisig.getTransaction(0).value, 0);
        assertEq(multisig.getTransaction(0).data, payload);
        assertFalse(multisig.getTransaction(0).executed);
        assertEq(multisig.getTransaction(0).numConfirmations, 0);
    }

    function testConfirmTransaction() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 42);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(admin1);
        multisig.confirmTransaction(0);

        vm.prank(admin2);
        multisig.confirmTransaction(0);

        assertEq(multisig.getTransaction(0).numConfirmations, 2);
    }

    function testExecuteTransaction() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 99);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(admin1);
        multisig.confirmTransaction(0);

        vm.prank(admin2);
        multisig.confirmTransaction(0);

        vm.prank(admin3);
        multisig.executeTransaction(0);

        assertTrue(mockTarget.wasCalled());
        assertEq(mockTarget.savedValue(), 99);

        assertTrue(multisig.getTransaction(0).executed);
    }

    function testCannotExecuteWithoutEnoughSignatures() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 42);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(admin1);
        multisig.confirmTransaction(0);

        vm.prank(admin1);

        vm.expectRevert("Multisig: cannot execute yet");
        multisig.executeTransaction(0);
    }

    function testNonSignerCannotSubmitOrConfirm() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 42);

        vm.prank(hacker);

        vm.expectRevert("Multisig: caller is not a signer");
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(hacker);

        vm.expectRevert("Multisig: caller is not a signer");
        multisig.confirmTransaction(0);
    }

    function testCannotConfirmExecutedTransaction() public {
        bytes memory payload = abi.encodeWithSelector(MockTarget.mockFunction.selector, 42);

        vm.prank(admin1);
        multisig.submitTransaction(address(mockTarget), 0, payload);

        vm.prank(admin1);
        multisig.confirmTransaction(0);

        vm.prank(admin2);
        multisig.confirmTransaction(0);

        vm.prank(admin1);
        multisig.executeTransaction(0);

        vm.prank(admin3);

        vm.expectRevert("Multisig: tx already executed");
        multisig.confirmTransaction(0);
    }
}
