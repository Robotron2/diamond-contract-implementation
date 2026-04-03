// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AppStorage} from "../storage/AppStorage.sol";

library LibAppStorage {
    function diamondStorage() internal pure returns (AppStorage storage s) {
        assembly {
            s.slot := 0
        }
    }
}
