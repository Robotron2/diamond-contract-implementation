// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "forge-std/console.sol";

// Core
import {Diamond} from "../contracts/Diamond.sol";
import {RobotronToken} from "../contracts/RobotronToken.sol";
import {DiamondInit} from "../contracts/upgradeInitializers/DiamondInit.sol";
import {IDiamondCut} from "../contracts/interfaces/IDiamondCut.sol";

// Facets
import {DiamondCutFacet} from "../contracts/facets/DiamondCutFacet.sol";
import {DiamondLoupeFacet} from "../contracts/facets/DiamondLoupeFacet.sol";
import {OwnershipFacet} from "../contracts/facets/OwnershipFacet.sol";
import {ERC721Facet} from "../contracts/facets/ERC721Facet.sol";
import {StakingFacet} from "../contracts/facets/StakingFacet.sol";
import {MarketplaceFacet} from "../contracts/facets/MarketplaceFacet.sol";
import {LendingFacet} from "../contracts/facets/LendingFacet.sol";
import {SvgFacet} from "../contracts/facets/SvgFacet.sol";
import {MultisigFacet} from "../contracts/facets/MultisigFacet.sol";

// Helper
import {DiamondUpgradeHelper} from "../test/helpers/DiamondUpgradeHelper.sol";

contract DeployEcosystem is Script, DiamondUpgradeHelper {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployerAddress = vm.addr(deployerPrivateKey);

        console.log("Starting deployment with account:", deployerAddress);

        vm.startBroadcast(deployerPrivateKey);

        //Deploy Core Diamond Proxy
        DiamondCutFacet dCutFacet = new DiamondCutFacet();
        Diamond diamond = new Diamond(deployerAddress, address(dCutFacet));

        // Deploy External Token give tothe Diamond
        RobotronToken rbnt = new RobotronToken();
        rbnt.transferOwnership(address(diamond));

        //Deploy all  Facets
        DiamondLoupeFacet loupe = new DiamondLoupeFacet();
        OwnershipFacet ownership = new OwnershipFacet();
        ERC721Facet erc721 = new ERC721Facet();
        StakingFacet staking = new StakingFacet();
        MarketplaceFacet marketplace = new MarketplaceFacet();
        LendingFacet lending = new LendingFacet();
        SvgFacet svg = new SvgFacet();
        MultisigFacet multisig = new MultisigFacet();

        // Cuts array
        IDiamondCut.FacetCut[] memory cuts = new IDiamondCut.FacetCut[](8);
        cuts[0] = buildAddCutByName(address(loupe), "DiamondLoupeFacet");
        cuts[1] = buildAddCutByName(address(ownership), "OwnershipFacet");
        cuts[2] = buildAddCutByName(address(erc721), "ERC721Facet");
        cuts[3] = buildAddCutByName(address(staking), "StakingFacet");
        cuts[4] = buildAddCutByName(address(marketplace), "MarketplaceFacet");
        cuts[5] = buildAddCutByName(address(lending), "LendingFacet");
        cuts[6] = buildAddCutByName(address(svg), "SvgFacet");
        cuts[7] = buildAddCutByName(address(multisig), "MultisigFacet");

        // Deploy the Genesis Initializer
        DiamondInit diamondInit = new DiamondInit();

        // Signers addresses
        address[] memory signers = new address[](1);
        signers[0] = deployerAddress;

        bytes memory initPayload = abi.encodeWithSelector(
            DiamondInit.init.selector,
            address(rbnt),
            signers,
            1 // Required signatures
        );

        IDiamondCut(address(diamond)).diamondCut(cuts, address(diamondInit), initPayload);

        vm.stopBroadcast();

        console.log("\n=== DEPLOYMENT SUCCESS ===");
        console.log("Diamond Proxy Address :", address(diamond));
        console.log("RobotronToken Address :", address(rbnt));
        console.log("==========================\n");
    }
}
