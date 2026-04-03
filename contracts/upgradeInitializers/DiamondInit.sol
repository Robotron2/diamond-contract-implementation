// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/******************************************************************************\
* Author: Nick Mudge <nick@perfectabstractions.com> (https://twitter.com/mudgen)
* EIP-2535 Diamonds: https://eips.ethereum.org/EIPS/eip-2535
*
* Implementation of a diamond.
/******************************************************************************/

import {LibDiamond} from "../libraries/LibDiamond.sol";
import {IDiamondLoupe} from "../interfaces/IDiamondLoupe.sol";
import {IDiamondCut} from "../interfaces/IDiamondCut.sol";
import {IERC173} from "../interfaces/IERC173.sol";
import {IERC165} from "../interfaces/IERC165.sol";
import {AppStorage} from "../storage/AppStorage.sol";

// It is exapected that this contract is customized if you want to deploy your diamond
// with data from a deployment script. Use the init function to initialize state variables
// of your diamond. Add parameters to the init funciton if you need to.

contract DiamondInit {
    AppStorage internal s;

    function init(address _rewardToken, address[] memory _signers, uint256 _requiredSignatures) external {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        ds.supportedInterfaces[type(IERC165).interfaceId] = true;
        ds.supportedInterfaces[type(IDiamondCut).interfaceId] = true;
        ds.supportedInterfaces[type(IDiamondLoupe).interfaceId] = true;
        ds.supportedInterfaces[type(IERC173).interfaceId] = true;

        // ---  Staking/Marketplace Setup ---
        require(_rewardToken != address(0), "DiamondInit: zero address token");
        s.rewardTokenAddress = _rewardToken;

        // ---  Multisig Governance Setup ---
        require(_signers.length > 0, "DiamondInit: signers required");
        require(
            _requiredSignatures > 0 && _requiredSignatures <= _signers.length,
            "DiamondInit: invalid required signatures"
        );
        require(s.multisig.requiredSignatures == 0, "DiamondInit: already initialized");

        for (uint256 i = 0; i < _signers.length; i++) {
            address signer = _signers[i];
            require(signer != address(0), "DiamondInit: invalid signer");
            require(!s.multisig.isSigner[signer], "DiamondInit: duplicate signer");

            s.multisig.isSigner[signer] = true;
        }

        s.multisig.requiredSignatures = _requiredSignatures;

        // Transfer ownership to the Diamond itself to enforce Multisig - Locking
        LibDiamond.setContractOwner(address(this));
    }
}

