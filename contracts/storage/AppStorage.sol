// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

struct Listing {
    address seller;
    uint256 price;
    bool isActive;
}

struct StakeInfo {
    address staker;
    uint256 timestamp;
    uint256 accumulatedRewards;
}

struct Loan {
    address borrower;
    address lender;
    uint256 principalAmount;
    uint256 repaymentAmount;
    uint256 duration;
    uint256 startTime;
    bool isActive;
}

struct Transaction {
    address to;
    uint256 value;
    bytes data;
    bool executed;
    uint256 numConfirmations;
}

struct Multisig {
    mapping(address => bool) isSigner;
    uint256 requiredSignatures;

    uint256 transactionCount;
    mapping(uint256 => Transaction) transactions;

    mapping(uint256 => mapping(address => bool)) confirmations;
}

struct AppStorage {
    //ERC721 ( NFT)
    string nftName;
    string nftSymbol;
    uint256 nftTotalSupply;
    mapping(uint256 => address) nftOwners;
    mapping(address => uint256) nftBalances;
    mapping(uint256 => address) nftApprovals;
    mapping(address => mapping(address => bool)) nftOperatorApprovals;

    mapping(uint256 => Listing) listings;

    mapping(uint256 => StakeInfo) stakes;

    //Borrowing State
    mapping(uint256 => Loan) loans;

    //Governance State
    Multisig multisig;

    address rewardTokenAddress;
}
