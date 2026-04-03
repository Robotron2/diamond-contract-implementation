// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage, Loan} from "../storage/AppStorage.sol";
import {LibERC721} from "../libraries/LibERC721.sol";

interface IERC20 {
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
}

contract LendingFacet {
    AppStorage internal s;

    // --- Events ---
    event LoanRequested(
        address indexed borrower, uint256 indexed tokenId, uint256 principal, uint256 repayment, uint256 duration
    );
    event LoanCanceled(address indexed borrower, uint256 indexed tokenId);
    event LoanFunded(address indexed lender, address indexed borrower, uint256 indexed tokenId, uint256 principal);
    event LoanRepaid(address indexed borrower, address indexed lender, uint256 indexed tokenId, uint256 repayment);
    event LoanLiquidated(address indexed lender, address indexed borrower, uint256 indexed tokenId);

    // Llook for who to borrow from
    function requestLoan(uint256 tokenId, uint256 principal, uint256 repayment, uint256 duration) external {
        require(principal > 0, "Lending: Principal must be > 0");
        require(repayment > principal, "Lending: Repayment must include interest");
        require(duration > 0, "Lending: Duration must be > 0");
        require(LibERC721.ownerOf(tokenId) == msg.sender, "Lending: Not the owner");
        require(s.loans[tokenId].borrower == address(0), "Lending: Loan already requested/active");

        // Escrow the NFT into the Diamond
        LibERC721.transfer(msg.sender, address(this), tokenId);

        // Create the Loan Request
        s.loans[tokenId] = Loan({
            borrower: msg.sender,
            lender: address(0),
            principalAmount: principal,
            repaymentAmount: repayment,
            duration: duration,
            startTime: 0,
            isActive: false
        });

        emit LoanRequested(msg.sender, tokenId, principal, repayment, duration);
    }

    // Cancel loan
    function cancelLoanRequest(uint256 tokenId) external {
        Loan memory loan = s.loans[tokenId];
        require(loan.borrower == msg.sender, "Lending: Not the borrower");
        require(!loan.isActive, "Lending: Loan is already active");

        delete s.loans[tokenId];

        // 2. Return the NFT
        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit LoanCanceled(msg.sender, tokenId);
    }

    // Funding
    function fundLoan(uint256 tokenId) external {
        Loan storage loan = s.loans[tokenId];
        require(loan.borrower != address(0), "Lending: Loan does not exist");
        require(!loan.isActive, "Lending: Loan already funded");
        require(loan.borrower != msg.sender, "Lending: Cannot fund your own loan");

        // Update State
        loan.lender = msg.sender;
        loan.startTime = block.timestamp;
        loan.isActive = true;

        // Move the Currency
        // Lender must have called RBNT.approve(address(diamond), principalAmount)
        bool success = IERC20(s.rewardTokenAddress).transferFrom(msg.sender, loan.borrower, loan.principalAmount);
        require(success, "Lending: Token transfer failed");

        emit LoanFunded(msg.sender, loan.borrower, tokenId, loan.principalAmount);
    }

    // Repayment
    function repayLoan(uint256 tokenId) external {
        Loan memory loan = s.loans[tokenId];
        require(loan.isActive, "Lending: Loan is not active");
        require(loan.borrower == msg.sender, "Lending: Not the borrower");

        //Cannot pay overdue loan
        require(block.timestamp <= loan.startTime + loan.duration, "Lending: Loan is past due");

        delete s.loans[tokenId];

        // Move Currency: Borrower -> Lender
        // Borrower must have called RBNT.approve(address(diamond), repaymentAmount)
        bool success = IERC20(s.rewardTokenAddress).transferFrom(msg.sender, loan.lender, loan.repaymentAmount);
        require(success, "Lending: Repayment transfer failed");

        // Return the NFT to the Borrower
        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit LoanRepaid(msg.sender, loan.lender, tokenId, loan.repaymentAmount);
    }

    // Liquidation
    function liquidateLoan(uint256 tokenId) external {
        Loan memory loan = s.loans[tokenId];
        require(loan.isActive, "Lending: Loan is not active");
        require(loan.lender == msg.sender, "Lending: Not the lender");

        // time has passed fr?
        require(block.timestamp > loan.startTime + loan.duration, "Lending: Loan is not past due yet");

        delete s.loans[tokenId];

        // Transfer the escrowed NFT to the Lender
        LibERC721.transfer(address(this), msg.sender, tokenId);

        emit LoanLiquidated(msg.sender, loan.borrower, tokenId);
    }

    function getLoan(uint256 tokenId) external view returns (Loan memory) {
        return s.loans[tokenId];
    }
}
