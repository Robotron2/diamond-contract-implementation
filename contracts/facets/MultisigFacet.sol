// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage, Transaction} from "../storage/AppStorage.sol";
import {LibAppStorage} from "../libraries/LibAppStorage.sol";

contract MultisigFacet {
    AppStorage internal s;

    // --- Events ---
    event SubmitTransaction(
        address indexed owner, uint256 indexed txIndex, address indexed to, uint256 value, bytes data
    );
    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);
    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);
    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);

    // --- Modifiers ---
    modifier onlySigner() {
        require(s.multisig.isSigner[msg.sender], "Multisig: caller is not a signer");
        _;
    }

    modifier txExists(uint256 _txIndex) {
        require(_txIndex < s.multisig.transactionCount, "Multisig: tx does not exist");
        _;
    }

    modifier notExecuted(uint256 _txIndex) {
        require(!s.multisig.transactions[_txIndex].executed, "Multisig: tx already executed");
        _;
    }

    modifier notConfirmed(uint256 _txIndex) {
        require(!s.multisig.confirmations[_txIndex][msg.sender], "Multisig: tx already confirmed");
        _;
    }

    // Submit a new transaction (like a diamondCut) for approval
    function submitTransaction(address _to, uint256 _value, bytes memory _data) external onlySigner returns (uint256) {
        uint256 txIndex = s.multisig.transactionCount;

        s.multisig.transactions[txIndex] =
            Transaction({to: _to, value: _value, data: _data, executed: false, numConfirmations: 0});

        s.multisig.transactionCount += 1;

        emit SubmitTransaction(msg.sender, txIndex, _to, _value, _data);
        return txIndex;
    }

    // Signers call this to approve a pending transaction
    function confirmTransaction(uint256 _txIndex)
        external
        onlySigner
        txExists(_txIndex)
        notExecuted(_txIndex)
        notConfirmed(_txIndex)
    {
        Transaction storage txn = s.multisig.transactions[_txIndex];

        txn.numConfirmations += 1;
        s.multisig.confirmations[_txIndex][msg.sender] = true;

        emit ConfirmTransaction(msg.sender, _txIndex);
    }

    // Execute txn
    function executeTransaction(uint256 _txIndex) external onlySigner txExists(_txIndex) notExecuted(_txIndex) {
        Transaction storage txn = s.multisig.transactions[_txIndex];

        require(txn.numConfirmations >= s.multisig.requiredSignatures, "Multisig: cannot execute yet");

        // Mark as executed BEFORE the call to prevent Reentrancy attacks
        txn.executed = true;

        (bool success, bytes memory returnData) = txn.to.call{value: txn.value}(txn.data);

        if (!success) {
            if (returnData.length > 0) {
                assembly {
                    let returndata_size := mload(returnData)
                    revert(add(32, returnData), returndata_size)
                }
            } else {
                revert("Multisig: tx execution failed");
            }
        }

        emit ExecuteTransaction(msg.sender, _txIndex);
    }

    // --- Helper Views ---
    function getTransaction(uint256 _txIndex) external view returns (Transaction memory) {
        return s.multisig.transactions[_txIndex];
    }
}
