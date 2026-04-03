// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage} from "../storage/AppStorage.sol";
import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {LibERC721} from "../libraries/LibERC721.sol";
import {LibDiamond} from "../libraries/LibDiamond.sol";

import {IERC721} from "@openzeppelin/token/ERC721/IERC721.sol";
import {IERC721Metadata} from "@openzeppelin/token/ERC721/extensions/IERC721Metadata.sol";
import {IERC165} from "@openzeppelin/utils/introspection/IERC165.sol";

contract ERC721Facet is IERC721 {
    AppStorage internal appStorage;

    function name() external view returns (string memory) {
        return appStorage.nftName;
    }

    function symbol() external view returns (string memory) {
        return appStorage.nftSymbol;
    }

    function totalSupply() external view returns (uint256) {
        return appStorage.nftTotalSupply;
    }

    function balanceOf(address owner) external view override returns (uint256) {
        require(owner != address(0), "ERC721: balance query for the zero address");
        return appStorage.nftBalances[owner];
    }

    function ownerOf(uint256 tokenId) public view override returns (address) {
        return LibERC721.ownerOf(tokenId);
    }

    function getApproved(uint256 tokenId) public view override returns (address) {
        require(appStorage.nftOwners[tokenId] != address(0), "ERC721: approved query for nonexistent token");
        return appStorage.nftApprovals[tokenId];
    }

    function isApprovedForAll(address owner, address operator) public view override returns (bool) {
        return appStorage.nftOperatorApprovals[owner][operator];
    }

    modifier onlyOwner() {
        LibDiamond.enforceIsContractOwner();
        _;
    }

    function mint(address to, uint256 tokenId) external onlyOwner {
        LibERC721.mint(to, tokenId);
    }

    function transferFrom(address from, address to, uint256 tokenId) public override {
        LibERC721.transferFrom(msg.sender, from, to, tokenId);
    }

    function safeTransferFrom(address from, address to, uint256 tokenId) external override {
        safeTransferFrom(from, to, tokenId, "");
    }

    function safeTransferFrom(address from, address to, uint256 tokenId, bytes memory data) public override {
        LibERC721.transferFrom(msg.sender, from, to, tokenId);

        require(
            LibERC721.checkOnERC721Received(msg.sender, from, to, tokenId, data),
            "ERC721: transfer to non ERC721Receiver implementer"
        );
    }

    function approve(address to, uint256 tokenId) external override {
        address owner = LibERC721.ownerOf(tokenId);
        require(to != owner, "ERC721: approval to current owner");
        require(
            msg.sender == owner || isApprovedForAll(owner, msg.sender),
            "ERC721: approve caller is not owner nor approved for all"
        );

        LibERC721.approve(to, tokenId);
    }

    function setApprovalForAll(address operator, bool approved) external override {
        require(operator != msg.sender, "ERC721: approve to caller");
        appStorage.nftOperatorApprovals[msg.sender][operator] = approved;
        emit ApprovalForAll(msg.sender, operator, approved);
    }

    // --- ERC165 ---

    function supportsInterface(bytes4 interfaceId) public view override returns (bool) {
        return interfaceId == type(IERC721).interfaceId || interfaceId == type(IERC721Metadata).interfaceId
            || interfaceId == type(IERC165).interfaceId;
    }
}
