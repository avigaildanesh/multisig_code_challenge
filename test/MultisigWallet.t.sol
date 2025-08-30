// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {MultisigWallet} from "../src/MultisigWallet.sol";

/**
 * @title MultisigWalletTest
 * @notice Comprehensive test suite for the MultisigWallet contract
 */
contract MultisigWalletTest is Test {
    MultisigWallet public wallet;
    
    address[] public owners;
    address public owner1 = address(0x1);
    address public owner2 = address(0x2);
    address public owner3 = address(0x3);
    address public nonOwner = address(0x4);
    address public recipient = address(0x5);
    
    uint256 public constant REQUIRED_CONFIRMATIONS = 2;
    uint256 public constant INITIAL_BALANCE = 10 ether;

    event SubmitTransaction(
        address indexed owner,
        uint256 indexed txIndex,
        address indexed to,
        uint256 value,
        bytes data
    );
    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);
    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);
    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);

    function setUp() public {
        owners.push(owner1);
        owners.push(owner2);
        owners.push(owner3);
        
        wallet = new MultisigWallet(owners, REQUIRED_CONFIRMATIONS);
        
        // Fund the wallet
        vm.deal(address(wallet), INITIAL_BALANCE);
    }

    /*//////////////////////////////////////////////////////////////
                           CONSTRUCTOR TESTS
    //////////////////////////////////////////////////////////////*/

    function testConstructorSuccess() public {
        assertEq(wallet.getOwners().length, 3);
        assertEq(wallet.numConfirmationsRequired(), REQUIRED_CONFIRMATIONS);
        assertTrue(wallet.isOwner(owner1));
        assertTrue(wallet.isOwner(owner2));
        assertTrue(wallet.isOwner(owner3));
        assertFalse(wallet.isOwner(nonOwner));
    }

    function testConstructorFailsWithNoOwners() public {
        address[] memory emptyOwners = new address[](0);
        
        vm.expectRevert("owners required");
        new MultisigWallet(emptyOwners, 1);
    }

    function testConstructorFailsWithZeroConfirmations() public {
        vm.expectRevert("invalid number of required confirmations");
        new MultisigWallet(owners, 0);
    }

    function testConstructorFailsWithTooManyConfirmations() public {
        vm.expectRevert("invalid number of required confirmations");
        new MultisigWallet(owners, 4);
    }

    function testConstructorFailsWithZeroAddress() public {
        address[] memory invalidOwners = new address[](2);
        invalidOwners[0] = owner1;
        invalidOwners[1] = address(0);
        
        vm.expectRevert("invalid owner");
        new MultisigWallet(invalidOwners, 1);
    }

    function testConstructorFailsWithDuplicateOwners() public {
        address[] memory duplicateOwners = new address[](2);
        duplicateOwners[0] = owner1;
        duplicateOwners[1] = owner1;
        
        vm.expectRevert("owner not unique");
        new MultisigWallet(duplicateOwners, 1);
    }

    /*//////////////////////////////////////////////////////////////
                         SUBMIT TRANSACTION TESTS
    //////////////////////////////////////////////////////////////*/

    function testSubmitTransaction() public {
        vm.prank(owner1);
        
        vm.expectEmit(true, true, true, true);
        emit SubmitTransaction(owner1, 0, recipient, 1 ether, "");
        
        wallet.submitTransaction(recipient, 1 ether, "");
        
        assertEq(wallet.getTransactionCount(), 1);
        
        (address to, uint256 value, bytes memory data, bool executed, uint256 numConfirmations) = 
            wallet.getTransaction(0);
        
        assertEq(to, recipient);
        assertEq(value, 1 ether);
        assertEq(data, "");
        assertFalse(executed);
        assertEq(numConfirmations, 0);
    }

    function testSubmitTransactionFailsForNonOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        wallet.submitTransaction(recipient, 1 ether, "");
    }

    function testSubmitTransactionWithData() public {
        bytes memory data = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100);
        
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 0, data);
        
        (,, bytes memory storedData,,) = wallet.getTransaction(0);
        assertEq(storedData, data);
    }

    /*//////////////////////////////////////////////////////////////
                        CONFIRM TRANSACTION TESTS
    //////////////////////////////////////////////////////////////*/

    function testConfirmTransaction() public {
        // Submit transaction
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        // Confirm transaction
        vm.prank(owner2);
        
        vm.expectEmit(true, true, false, false);
        emit ConfirmTransaction(owner2, 0);
        
        wallet.confirmTransaction(0);
        
        assertTrue(wallet.isConfirmed(0, owner2));
        
        (,,,, uint256 numConfirmations) = wallet.getTransaction(0);
        assertEq(numConfirmations, 1);
    }

    function testConfirmTransactionFailsForNonOwner() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        wallet.confirmTransaction(0);
    }

    function testConfirmTransactionFailsForNonExistentTx() public {
        vm.prank(owner1);
        vm.expectRevert("tx does not exist");
        wallet.confirmTransaction(0);
    }

    function testConfirmTransactionFailsForAlreadyConfirmed() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner1);
        vm.expectRevert("tx already confirmed");
        wallet.confirmTransaction(0);
    }

    function testConfirmTransactionFailsForExecutedTx() public {
        // Submit and confirm transaction enough times to execute
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        vm.prank(owner1);
        wallet.executeTransaction(0);
        
        vm.prank(owner3);
        vm.expectRevert("tx already executed");
        wallet.confirmTransaction(0);
    }

    /*//////////////////////////////////////////////////////////////
                         EXECUTE TRANSACTION TESTS
    //////////////////////////////////////////////////////////////*/

    function testExecuteTransaction() public {
        uint256 initialRecipientBalance = recipient.balance;
        uint256 initialWalletBalance = address(wallet).balance;
        
        // Submit transaction
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        // Get required confirmations
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        // Execute transaction
        vm.prank(owner3);
        
        vm.expectEmit(true, true, false, false);
        emit ExecuteTransaction(owner3, 0);
        
        wallet.executeTransaction(0);
        
        // Check transaction is marked as executed
        (,,, bool executed,) = wallet.getTransaction(0);
        assertTrue(executed);
        
        // Check balances
        assertEq(recipient.balance, initialRecipientBalance + 1 ether);
        assertEq(address(wallet).balance, initialWalletBalance - 1 ether);
    }

    function testExecuteTransactionFailsWithInsufficientConfirmations() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        vm.expectRevert("cannot execute tx");
        wallet.executeTransaction(0);
    }

    function testExecuteTransactionFailsForNonOwner() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        wallet.executeTransaction(0);
    }

    function testExecuteTransactionFailsForNonExistentTx() public {
        vm.prank(owner1);
        vm.expectRevert("tx does not exist");
        wallet.executeTransaction(0);
    }

    function testExecuteTransactionFailsForAlreadyExecuted() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        vm.prank(owner1);
        wallet.executeTransaction(0);
        
        vm.prank(owner2);
        vm.expectRevert("tx already executed");
        wallet.executeTransaction(0);
    }

    function testExecuteTransactionFailsWhenCallFails() public {
        // Create a contract that will reject ETH
        RejectEther rejectContract = new RejectEther();
        
        vm.prank(owner1);
        wallet.submitTransaction(address(rejectContract), 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        vm.prank(owner1);
        vm.expectRevert("tx failed");
        wallet.executeTransaction(0);
    }

    /*//////////////////////////////////////////////////////////////
                        REVOKE CONFIRMATION TESTS
    //////////////////////////////////////////////////////////////*/

    function testRevokeConfirmation() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        assertTrue(wallet.isConfirmed(0, owner1));
        
        vm.prank(owner1);
        
        vm.expectEmit(true, true, false, false);
        emit RevokeConfirmation(owner1, 0);
        
        wallet.revokeConfirmation(0);
        
        assertFalse(wallet.isConfirmed(0, owner1));
        
        (,,,, uint256 numConfirmations) = wallet.getTransaction(0);
        assertEq(numConfirmations, 0);
    }

    function testRevokeConfirmationFailsForNonOwner() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        wallet.revokeConfirmation(0);
    }

    function testRevokeConfirmationFailsForNonExistentTx() public {
        vm.prank(owner1);
        vm.expectRevert("tx does not exist");
        wallet.revokeConfirmation(0);
    }

    function testRevokeConfirmationFailsForNotConfirmed() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        vm.expectRevert("tx not confirmed");
        wallet.revokeConfirmation(0);
    }

    function testRevokeConfirmationFailsForExecutedTx() public {
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        vm.prank(owner1);
        wallet.executeTransaction(0);
        
        vm.prank(owner1);
        vm.expectRevert("tx already executed");
        wallet.revokeConfirmation(0);
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTION TESTS
    //////////////////////////////////////////////////////////////*/

    function testGetOwners() public {
        address[] memory walletOwners = wallet.getOwners();
        assertEq(walletOwners.length, 3);
        assertEq(walletOwners[0], owner1);
        assertEq(walletOwners[1], owner2);
        assertEq(walletOwners[2], owner3);
    }

    function testGetTransactionCount() public {
        assertEq(wallet.getTransactionCount(), 0);
        
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        assertEq(wallet.getTransactionCount(), 1);
        
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 2 ether, "");
        
        assertEq(wallet.getTransactionCount(), 2);
    }

    function testGetTransaction() public {
        bytes memory data = "test data";
        
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, data);
        
        (address to, uint256 value, bytes memory returnedData, bool executed, uint256 numConfirmations) = 
            wallet.getTransaction(0);
        
        assertEq(to, recipient);
        assertEq(value, 1 ether);
        assertEq(returnedData, data);
        assertFalse(executed);
        assertEq(numConfirmations, 0);
    }

    /*//////////////////////////////////////////////////////////////
                              EDGE CASES
    //////////////////////////////////////////////////////////////*/

    function testReceiveEther() public {
        uint256 initialBalance = address(wallet).balance;
        
        (bool success,) = address(wallet).call{value: 1 ether}("");
        assertTrue(success);
        
        assertEq(address(wallet).balance, initialBalance + 1 ether);
    }

    function testMultipleTransactions() public {
        // Submit multiple transactions
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 1 ether, "");
        
        vm.prank(owner2);
        wallet.submitTransaction(recipient, 2 ether, "");
        
        assertEq(wallet.getTransactionCount(), 2);
        
        // Confirm first transaction
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        // Execute first transaction
        vm.prank(owner1);
        wallet.executeTransaction(0);
        
        (,,, bool executed1,) = wallet.getTransaction(0);
        (,,, bool executed2,) = wallet.getTransaction(1);
        
        assertTrue(executed1);
        assertFalse(executed2);
    }

    function testWorkflowWithThreeOwnersTwoRequired() public {
        uint256 initialBalance = recipient.balance;
        
        // Owner 1 submits transaction
        vm.prank(owner1);
        wallet.submitTransaction(recipient, 3 ether, "");
        
        // Owner 1 confirms (1/2 confirmations)
        vm.prank(owner1);
        wallet.confirmTransaction(0);
        
        // Try to execute - should fail
        vm.prank(owner1);
        vm.expectRevert("cannot execute tx");
        wallet.executeTransaction(0);
        
        // Owner 2 confirms (2/2 confirmations)
        vm.prank(owner2);
        wallet.confirmTransaction(0);
        
        // Now execution should succeed
        vm.prank(owner3);
        wallet.executeTransaction(0);
        
        assertEq(recipient.balance, initialBalance + 3 ether);
    }

    function testFuzzSubmitTransaction(address to, uint256 value, bytes memory data) public {
        vm.assume(to != address(0));
        vm.assume(value <= address(wallet).balance);
        
        vm.prank(owner1);
        wallet.submitTransaction(to, value, data);
        
        assertEq(wallet.getTransactionCount(), 1);
        
        (address storedTo, uint256 storedValue, bytes memory storedData,,) = wallet.getTransaction(0);
        assertEq(storedTo, to);
        assertEq(storedValue, value);
        assertEq(storedData, data);
    }
}

/**
 * @title RejectEther
 * @notice Helper contract that rejects ETH transfers for testing
 */
contract RejectEther {
    receive() external payable {
        revert("ETH not accepted");
    }
}
