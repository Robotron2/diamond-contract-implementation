// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {LibAppStorage} from "./LibAppStorage.sol";
import {AppStorage} from "../storage/AppStorage.sol";
import {IERC721} from "@openzeppelin/token/ERC721/IERC721.sol";
import {IERC721Receiver} from "@openzeppelin/token/ERC721/IERC721Receiver.sol";

library LibERC721 {
    function ownerOf(uint256 tokenId) internal view returns (address) {
        AppStorage storage s = LibAppStorage.diamondStorage();
        address owner = s.nftOwners[tokenId];
        require(owner != address(0), "ERC721: invalid token ID");
        return owner;
    }

    function mint(address to, uint256 tokenId) internal {
        require(to != address(0), "ERC721: mint to the zero address");
        AppStorage storage s = LibAppStorage.diamondStorage();
        require(s.nftOwners[tokenId] == address(0), "ERC721: token already minted");

        s.nftBalances[to] += 1;
        s.nftOwners[tokenId] = to;
        s.nftTotalSupply += 1;

        emit IERC721.Transfer(address(0), to, tokenId);
    }

    function transfer(address from, address to, uint256 tokenId) internal {
        require(to != address(0), "ERC721: transfer to the zero address");
        AppStorage storage s = LibAppStorage.diamondStorage();
        require(ownerOf(tokenId) == from, "ERC721: transfer from incorrect owner");

        delete s.nftApprovals[tokenId];

        s.nftBalances[from] -= 1;
        s.nftBalances[to] += 1;
        s.nftOwners[tokenId] = to;

        emit IERC721.Transfer(from, to, tokenId);
    }

    function transferFrom(address spender, address from, address to, uint256 tokenId) internal {
        AppStorage storage s = LibAppStorage.diamondStorage();
        bool isApprovedOrOwner =
            (spender == from || s.nftApprovals[tokenId] == spender || s.nftOperatorApprovals[from][spender]);
        require(isApprovedOrOwner, "ERC721: caller is not token owner nor approved");

        transfer(from, to, tokenId);
    }

    function approve(address to, uint256 tokenId) internal {
        AppStorage storage s = LibAppStorage.diamondStorage();
        s.nftApprovals[tokenId] = to;
        emit IERC721.Approval(ownerOf(tokenId), to, tokenId);
    }

    function checkOnERC721Received(address spender, address from, address to, uint256 tokenId, bytes memory data)
        internal
        returns (bool)
    {
        if (to.code.length > 0) {
            try IERC721Receiver(to).onERC721Received(spender, from, tokenId, data) returns (bytes4 retval) {
                return retval == IERC721Receiver.onERC721Received.selector;
            } catch (bytes memory reason) {
                if (reason.length == 0) {
                    revert("ERC721: transfer to non ERC721Receiver implementer");
                } else {
                    assembly {
                        revert(add(32, reason), mload(reason))
                    }
                }
            }
        } else {
            return true;
        }
    }
}
