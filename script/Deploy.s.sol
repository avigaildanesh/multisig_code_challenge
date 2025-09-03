// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {MultisigWallet} from "../src/MultisigWallet.sol";

/**
 * @title Deploy
 * @notice Deployment script for the MultisigWallet contract
 */
contract Deploy is Script {
    function run() external {
        // Use environment variable or default for testing
        uint256 deployerPrivateKey;
        try vm.envUint("PRIVATE_KEY") returns (uint256 key) {
            deployerPrivateKey = key;
        } catch {
            // Default Anvil private key for testing
            deployerPrivateKey = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;
        }
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Example owners for deployment
        address[] memory owners = new address[](3);
        owners[0] = 0x1234567890123456789012345678901234567890; // Replace with actual addresses
        owners[1] = 0x2234567890123456789012345678901234567890; // Replace with actual addresses  
        owners[2] = 0x3234567890123456789012345678901234567890; // Replace with actual addresses
        
        uint256 requiredConfirmations = 2;
        
        MultisigWallet wallet = new MultisigWallet(owners, requiredConfirmations);
        
        console.log("MultisigWallet deployed to:", address(wallet));
        console.log("Owners:", owners.length);
        console.log("Required confirmations:", requiredConfirmations);
        
        vm.stopBroadcast();
    }
}
