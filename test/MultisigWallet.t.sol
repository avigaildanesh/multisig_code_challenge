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

    /*//////////////////////////////////////////////////////////////
                          USER STORY TESTS
    //////////////////////////////////////////////////////////////*/

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a group of business partners, we want to      │
    │  create a shared wallet that requires 2 out of 3 signatures    │
    │  to prevent any single person from spending company funds"     │
    │                                                                 │
    │  SCENARIO: Company founders create multisig wallet             │
    │  GIVEN: 3 business partners (Alice, Bob, Charlie)              │
    │  WHEN: They deploy a multisig requiring 2 confirmations        │
    │  THEN: All partners should be owners & 2 sigs required         │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_BusinessPartnersCreateSharedWallet() public {
        // GIVEN: Three business partners
        address alice = address(0xA11CE);
        address bob = address(0xB0B);
        address charlie = address(0xC4A411);
        
        address[] memory partners = new address[](3);
        partners[0] = alice;
        partners[1] = bob;
        partners[2] = charlie;
        
        // WHEN: They create a multisig wallet requiring 2 confirmations
        MultisigWallet businessWallet = new MultisigWallet(partners, 2);
        
        // THEN: All partners should be owners
        assertTrue(businessWallet.isOwner(alice));
        assertTrue(businessWallet.isOwner(bob));
        assertTrue(businessWallet.isOwner(charlie));
        
        // AND: 2 confirmations should be required
        assertEq(businessWallet.numConfirmationsRequired(), 2);
        
        // AND: Should have 3 owners total
        assertEq(businessWallet.getOwners().length, 3);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a company treasurer, I want to propose         │
    │  paying our contractor 5 ETH for completed work so other        │
    │  executives can review and approve the payment"                 │
    │                                                                 │
    │  SCENARIO: Treasurer proposes contractor payment               │
    │  GIVEN: Funded multisig wallet with 3 owners                   │
    │  WHEN: Treasurer submits payment proposal                      │
    │  THEN: Transaction should be created and awaiting approval     │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_TreasurerProposesContractorPayment() public {
        // GIVEN: Company wallet with funds
        address treasurer = owner1;
        address contractor = address(0xC0FFEE);
        uint256 paymentAmount = 5 ether;
        
        // Initial state: wallet has funds, no transactions
        assertEq(address(wallet).balance, INITIAL_BALANCE);
        assertEq(wallet.getTransactionCount(), 0);
        
        // WHEN: Treasurer proposes contractor payment
        vm.prank(treasurer);
        wallet.submitTransaction(contractor, paymentAmount, "");
        
        // THEN: Transaction should be created
        assertEq(wallet.getTransactionCount(), 1);
        
        // AND: Transaction details should be correct
        (address to, uint256 value, bytes memory data, bool executed, uint256 confirmations) = 
            wallet.getTransaction(0);
        assertEq(to, contractor);
        assertEq(value, paymentAmount);
        assertEq(data.length, 0);
        assertFalse(executed);
        assertEq(confirmations, 0);
        
        // AND: Contractor should not have received payment yet
        assertEq(contractor.balance, 0);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a CEO, I want to approve the contractor        │
    │  payment that our treasurer proposed, so we can move forward    │
    │  with getting the required second signature"                    │
    │                                                                 │
    │  SCENARIO: CEO approves treasurer's payment proposal           │
    │  GIVEN: Treasurer has submitted contractor payment             │
    │  WHEN: CEO confirms the transaction                            │
    │  THEN: Transaction should have 1 confirmation but not execute  │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_CEOApprovesContractorPayment() public {
        // GIVEN: Treasurer has proposed contractor payment
        address treasurer = owner1;
        address ceo = owner2;
        address contractor = address(0xC0FFEE);
        
        vm.prank(treasurer);
        wallet.submitTransaction(contractor, 5 ether, "");
        
        // WHEN: CEO confirms the transaction
        vm.prank(ceo);
        wallet.confirmTransaction(0);
        
        // THEN: Transaction should have 1 confirmation
        (, , , bool executed, uint256 confirmations) = wallet.getTransaction(0);
        assertEq(confirmations, 1);
        assertFalse(executed);
        
        // AND: CEO should be marked as having confirmed
        assertTrue(wallet.isConfirmed(0, ceo));
        
        // AND: Payment should not have executed yet (need 2 confirmations)
        assertEq(contractor.balance, 0);
        assertEq(address(wallet).balance, INITIAL_BALANCE);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a CTO, I want to provide the final approval    │
    │  for the contractor payment so the funds are automatically      │
    │  sent and we can close this payment request"                    │
    │                                                                 │
    │  SCENARIO: CTO provides final approval for payment             │
    │  GIVEN: Payment has 1 confirmation from CEO                    │
    │  WHEN: CTO confirms the transaction                            │
    │  THEN: Payment should execute automatically                    │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_CTOProvidesFinalApprovalForPayment() public {
        // GIVEN: Treasurer proposed and CEO approved contractor payment
        address treasurer = owner1;
        address ceo = owner2;
        address cto = owner3;
        address contractor = address(0xC0FFEE);
        uint256 paymentAmount = 5 ether;
        
        vm.prank(treasurer);
        wallet.submitTransaction(contractor, paymentAmount, "");
        
        vm.prank(ceo);
        wallet.confirmTransaction(0);
        
        // WHEN: CTO provides final confirmation
        vm.prank(cto);
        wallet.confirmTransaction(0);
        
        // THEN: Now anyone can execute the transaction
        vm.prank(treasurer);
        wallet.executeTransaction(0);
        
        // AND: Payment should be completed
        assertEq(contractor.balance, paymentAmount);
        assertEq(address(wallet).balance, INITIAL_BALANCE - paymentAmount);
        
        // AND: Transaction should be marked as executed
        (, , , bool executed, uint256 confirmations) = wallet.getTransaction(0);
        assertTrue(executed);
        assertEq(confirmations, 2);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a CEO, I want to change my mind and revoke     │
    │  my approval for a payment that hasn't been executed yet,       │
    │  because I just learned about budget concerns"                  │
    │                                                                 │
    │  SCENARIO: CEO revokes approval before execution               │
    │  GIVEN: CEO has confirmed a transaction                        │
    │  WHEN: CEO revokes their confirmation                          │
    │  THEN: Transaction should lose the confirmation                │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_CEORevokesApprovalDueToBudgetConcerns() public {
        // GIVEN: Treasurer proposed payment and CEO initially approved
        address treasurer = owner1;
        address ceo = owner2;
        address vendor = address(0xDEAD04);
        
        vm.prank(treasurer);
        wallet.submitTransaction(vendor, 3 ether, "");
        
        vm.prank(ceo);
        wallet.confirmTransaction(0);
        
        // Verify CEO's initial approval
        assertTrue(wallet.isConfirmed(0, ceo));
        (, , , , uint256 initialConfirmations) = wallet.getTransaction(0);
        assertEq(initialConfirmations, 1);
        
        // WHEN: CEO revokes approval due to budget concerns
        vm.prank(ceo);
        wallet.revokeConfirmation(0);
        
        // THEN: CEO should no longer be confirmed
        assertFalse(wallet.isConfirmed(0, ceo));
        
        // AND: Confirmation count should decrease
        (, , , , uint256 finalConfirmations) = wallet.getTransaction(0);
        assertEq(finalConfirmations, 0);
        
        // AND: Transaction should not be executable
        vm.prank(treasurer);
        vm.expectRevert("cannot execute tx");
        wallet.executeTransaction(0);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a finance manager, I want to see all pending   │
    │  transactions that need my review, so I can efficiently         │
    │  manage our company's approval workflow"                        │
    │                                                                 │
    │  SCENARIO: Finance manager reviews pending transactions        │
    │  GIVEN: Multiple transactions in various states                │
    │  WHEN: Manager checks transaction statuses                     │
    │  THEN: Should see accurate pending vs executed states          │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_FinanceManagerReviewsPendingTransactions() public {
        // GIVEN: Multiple transactions in various states
        address financeManager = owner1;
        address ceo = owner2;
        address supplier1 = address(0x5EEEDA4);
        address supplier2 = address(0x5EEEDA5);
        address supplier3 = address(0x5EEEDA6);
        
        // Create multiple transactions
        vm.prank(financeManager);
        wallet.submitTransaction(supplier1, 1 ether, ""); // Transaction 0
        
        vm.prank(financeManager);
        wallet.submitTransaction(supplier2, 2 ether, ""); // Transaction 1
        
        vm.prank(financeManager);
        wallet.submitTransaction(supplier3, 3 ether, ""); // Transaction 2
        
        // Approve and execute one transaction
        vm.prank(financeManager);
        wallet.confirmTransaction(0);
        vm.prank(ceo);
        wallet.confirmTransaction(0);
        vm.prank(financeManager);
        wallet.executeTransaction(0);
        
        // Partially approve another
        vm.prank(ceo);
        wallet.confirmTransaction(1);
        
        // WHEN: Finance manager reviews all transactions
        assertEq(wallet.getTransactionCount(), 3);
        
        // THEN: Should see correct states
        // Transaction 0: Executed
        (, , , bool executed0, uint256 confirmations0) = wallet.getTransaction(0);
        assertTrue(executed0);
        assertEq(confirmations0, 2);
        
        // Transaction 1: Pending with 1 confirmation
        (, , , bool executed1, uint256 confirmations1) = wallet.getTransaction(1);
        assertFalse(executed1);
        assertEq(confirmations1, 1);
        
        // Transaction 2: Pending with 0 confirmations
        (, , , bool executed2, uint256 confirmations2) = wallet.getTransaction(2);
        assertFalse(executed2);
        assertEq(confirmations2, 0);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a company accountant, I want to see which      │
    │  specific owners have approved each transaction, so I can       │
    │  maintain proper audit trails for compliance"                   │
    │                                                                 │
    │  SCENARIO: Accountant audits transaction approvals             │
    │  GIVEN: Transaction with multiple confirmations                │
    │  WHEN: Accountant checks who confirmed                         │
    │  THEN: Should see individual owner confirmation status         │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_AccountantAuditsTransactionApprovals() public {
        // GIVEN: Transaction with approvals from specific owners
        address accountant = owner1;
        address cfo = owner2;
        address ceo = owner3;
        address auditFirm = address(0xAED17);
        
        vm.prank(accountant);
        wallet.submitTransaction(auditFirm, 10 ether, "");
        
        // CFO approves
        vm.prank(cfo);
        wallet.confirmTransaction(0);
        
        // CEO approves
        vm.prank(ceo);
        wallet.confirmTransaction(0);
        
        // WHEN: Accountant audits who approved the transaction
        // THEN: Should see individual confirmation statuses
        assertTrue(wallet.isConfirmed(0, cfo));
        assertTrue(wallet.isConfirmed(0, ceo));
        assertFalse(wallet.isConfirmed(0, accountant)); // Accountant only submitted, didn't confirm
        
        // AND: Should see total confirmation count
        (, , , , uint256 totalConfirmations) = wallet.getTransaction(0);
        assertEq(totalConfirmations, 2);
        
        // AND: Should be able to get owner list for cross-reference
        address[] memory allOwners = wallet.getOwners();
        assertEq(allOwners.length, 3);
        assertEq(allOwners[0], accountant);
        assertEq(allOwners[1], cfo);
        assertEq(allOwners[2], ceo);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a business development manager, I want to      │
    │  interact with our token vendor's smart contract to purchase    │
    │  tokens for our company, not just send plain ETH"               │
    │                                                                 │
    │  SCENARIO: Company purchases tokens via smart contract         │
    │  GIVEN: Multisig wallet with ETH and target contract           │
    │  WHEN: Owners approve contract interaction                     │
    │  THEN: Should successfully call external contract function     │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_CompanyPurchasesTokensViaSmartContract() public {
        // GIVEN: Deploy a mock token vendor contract
        MockTokenVendor vendor = new MockTokenVendor();
        
        address bizdev = owner1;
        address cfo = owner2;
        uint256 tokenAmount = 1000;
        uint256 cost = 2 ether;
        
        // Prepare contract call data
        bytes memory purchaseData = abi.encodeWithSignature(
            "purchaseTokens(uint256)", 
            tokenAmount
        );
        
        // WHEN: Business development manager proposes token purchase
        vm.prank(bizdev);
        wallet.submitTransaction(address(vendor), cost, purchaseData);
        
        // AND: CFO approves the purchase
        vm.prank(cfo);
        wallet.confirmTransaction(0);
        
        // AND: Another owner provides final approval
        vm.prank(owner3);
        wallet.confirmTransaction(0);
        
        // AND: Transaction is executed
        vm.prank(bizdev);
        wallet.executeTransaction(0);
        
        // THEN: Contract should have been called successfully
        assertEq(vendor.tokensPurchased(), tokenAmount);
        assertEq(vendor.lastPurchaser(), address(wallet));
        assertEq(address(vendor).balance, cost);
        assertEq(address(wallet).balance, INITIAL_BALANCE - cost);
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a company receiving client payments, I want    │
    │  our multisig wallet to accept ETH deposits from clients, so    │
    │  we can securely collect payments that require multi-party      │
    │  approval for spending"                                         │
    │                                                                 │
    │  SCENARIO: Client sends payment to company multisig            │
    │  GIVEN: Empty multisig wallet                                  │
    │  WHEN: Client sends ETH to wallet                              │
    │  THEN: Wallet should receive and hold the funds                │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_ClientSendsPaymentToCompanyMultisig() public {
        // GIVEN: Create a new empty multisig for testing deposits
        MultisigWallet companyWallet = new MultisigWallet(owners, REQUIRED_CONFIRMATIONS);
        address client = address(0xC11E47);
        uint256 paymentAmount = 5 ether;
        
        // Give client some ETH
        vm.deal(client, paymentAmount);
        
        // Initial state: wallet should be empty
        assertEq(address(companyWallet).balance, 0);
        assertEq(client.balance, paymentAmount);
        
        // WHEN: Client sends payment to company multisig wallet
        vm.prank(client);
        (bool success,) = address(companyWallet).call{value: paymentAmount}("");
        assertTrue(success);
        
        // THEN: Wallet should receive the funds
        assertEq(address(companyWallet).balance, paymentAmount);
        assertEq(client.balance, 0);
        
        // AND: Funds should be secure (require multisig to spend)
        assertEq(companyWallet.getTransactionCount(), 0); // No pending transactions
        assertEq(companyWallet.numConfirmationsRequired(), 2); // Still requires 2 confirmations
    }

    /*
    ┌─────────────────────────────────────────────────────────────────┐
    │  USER STORY: "As a project manager, I want to execute multiple  │
    │  vendor payments in a batch to efficiently handle our monthly   │
    │  payment run without creating separate transactions for each"    │
    │                                                                 │
    │  SCENARIO: Project manager handles monthly vendor payments     │
    │  GIVEN: Multiple vendor payments needed                        │
    │  WHEN: Batch payment transaction is approved and executed      │
    │  THEN: All vendors should receive correct payments             │
    └─────────────────────────────────────────────────────────────────┘
    */
    function testUserStory_ProjectManagerExecutesBatchVendorPayments() public {
        // GIVEN: Deploy a batch payment helper contract
        BatchPaymentHelper batchHelper = new BatchPaymentHelper();
        
        address projectManager = owner1;
        address financeHead = owner2;
        
        // Vendor addresses and payment amounts
        address vendor1 = address(0xDEAD01);
        address vendor2 = address(0xDEAD02);
        address vendor3 = address(0xDEAD03);
        
        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 1 ether;
        amounts[1] = 2 ether;
        amounts[2] = 1.5 ether;
        
        address[] memory vendors = new address[](3);
        vendors[0] = vendor1;
        vendors[1] = vendor2;
        vendors[2] = vendor3;
        
        uint256 totalAmount = amounts[0] + amounts[1] + amounts[2]; // 4.5 ETH
        
        // Prepare batch payment call data
        bytes memory batchData = abi.encodeWithSignature(
            "batchPayments(address[],uint256[])",
            vendors,
            amounts
        );
        
        // WHEN: Project manager proposes batch payment
        vm.prank(projectManager);
        wallet.submitTransaction(address(batchHelper), totalAmount, batchData);
        
        // AND: Finance head approves
        vm.prank(financeHead);
        wallet.confirmTransaction(0);
        
        // AND: Second approval
        vm.prank(owner3);
        wallet.confirmTransaction(0);
        
        // AND: Batch payment is executed
        vm.prank(projectManager);
        wallet.executeTransaction(0);
        
        // THEN: All vendors should receive correct payments
        assertEq(vendor1.balance, amounts[0]);
        assertEq(vendor2.balance, amounts[1]);
        assertEq(vendor3.balance, amounts[2]);
        
        // AND: Wallet balance should be reduced by total amount
        assertEq(address(wallet).balance, INITIAL_BALANCE - totalAmount);
    }
}

/**
 * @title MockTokenVendor
 * @notice Helper contract that simulates a token vendor for testing
 */
contract MockTokenVendor {
    uint256 public tokensPurchased;
    address public lastPurchaser;
    
    function purchaseTokens(uint256 amount) external payable {
        require(msg.value >= amount * 0.002 ether, "Insufficient payment");
        tokensPurchased = amount;
        lastPurchaser = msg.sender;
    }
}

/**
 * @title BatchPaymentHelper
 * @notice Helper contract that enables batch payments for testing
 */
contract BatchPaymentHelper {
    function batchPayments(address[] calldata recipients, uint256[] calldata amounts) external payable {
        require(recipients.length == amounts.length, "Array length mismatch");
        
        uint256 totalRequired = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            totalRequired += amounts[i];
        }
        require(msg.value >= totalRequired, "Insufficient ETH sent");
        
        for (uint256 i = 0; i < recipients.length; i++) {
            (bool success,) = recipients[i].call{value: amounts[i]}("");
            require(success, "Payment failed");
        }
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
