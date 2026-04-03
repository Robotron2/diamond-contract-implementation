// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage, Listing} from "../storage/AppStorage.sol";
import {LibERC721} from "../libraries/LibERC721.sol";

interface IERC20 {
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
}

contract MarketplaceFacet {
    AppStorage internal s;

    event ItemListed(address indexed seller, uint256 indexed tokenId, uint256 price);
    event ItemCanceled(address indexed seller, uint256 indexed tokenId);
    event ItemSold(address indexed buyer, address indexed seller, uint256 indexed tokenId, uint256 price);

    // List an NFT for sale.
    function listItem(uint256 tokenId, uint256 price) external {
        require(price > 0, "Marketplace: Price must be greater than zero");
        require(LibERC721.ownerOf(tokenId) == msg.sender, "Marketplace: Not the owner");
        require(!s.listings[tokenId].isActive, "Marketplace: Already listed");

        LibERC721.transfer(msg.sender, address(this), tokenId);

        s.listings[tokenId] = Listing({seller: msg.sender, price: price, isActive: true});

        emit ItemListed(msg.sender, tokenId, price);
    }

    //Cancel a listing and return the NFT to the seller.
    function cancelListing(uint256 tokenId) external {
        Listing memory listing = s.listings[tokenId];
        require(listing.seller == msg.sender, "Marketplace: Not the seller");

        delete s.listings[tokenId];

        //Return the NFT from the vault
        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit ItemCanceled(msg.sender, tokenId);
    }

    // Buy an NFT wit RBNT
    function buyItem(uint256 tokenId) external {
        Listing memory listing = s.listings[tokenId];
        require(listing.seller != msg.sender, "Marketplace: Cannot buy your own item");
        require(s.listings[tokenId].isActive, "Marketplace: Not for sale");

        delete s.listings[tokenId];

        //Token Move Buyer must approve rbnt spending
        bool success = IERC20(s.rewardTokenAddress).transferFrom(msg.sender, listing.seller, listing.price);
        require(success, "Marketplace: Token transfer failed");

        //NFT move transfer the NFT from the vault directly to the buyer
        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit ItemSold(msg.sender, listing.seller, tokenId, listing.price);
    }

    function getListing(uint256 tokenId) external view returns (Listing memory) {
        return s.listings[tokenId];
    }
}
