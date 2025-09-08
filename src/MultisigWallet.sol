// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title MultisigWallet
 * @notice A multi-signature wallet contract that requires multiple owners to confirm transactions
 * @dev Implements a secure multi-signature wallet with configurable confirmation requirements
 */
contract MultisigWallet {
    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when a new transaction is submitted
     * @param owner The owner who submitted the transaction
     * @param txIndex The index of the submitted transaction
     * @param to The destination address of the transaction
     * @param value The amount of ETH to send
     * @param data The data payload of the transaction
     */
    event SubmitTransaction(
        address indexed owner,
        uint256 indexed txIndex,
        address indexed to,
        uint256 value,
        bytes data
    );

    /**
     * @notice Emitted when an owner confirms a transaction
     * @param owner The owner who confirmed the transaction
     * @param txIndex The index of the confirmed transaction
     */
    event ConfirmTransaction(address indexed owner, uint256 indexed txIndex);

    /**
     * @notice Emitted when an owner revokes their confirmation
     * @param owner The owner who revoked their confirmation
     * @param txIndex The index of the transaction
     */
    event RevokeConfirmation(address indexed owner, uint256 indexed txIndex);

    /**
     * @notice Emitted when a transaction is executed
     * @param owner The owner who executed the transaction
     * @param txIndex The index of the executed transaction
     */
    event ExecuteTransaction(address indexed owner, uint256 indexed txIndex);

    /*//////////////////////////////////////////////////////////////
                                STRUCTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Represents a transaction in the multisig wallet
     * @param to The destination address
     * @param value The amount of ETH to send
     * @param data The data payload
     * @param executed Whether the transaction has been executed
     * @param numConfirmations The number of confirmations received
     */
    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 numConfirmations;
    }

    /*//////////////////////////////////////////////////////////////
                            STATE VARIABLES
    //////////////////////////////////////////////////////////////*/

    /// @notice Array of wallet owners
    address[] public owners;
    /// @notice Mapping to check if an address is an owner
    mapping(address => bool) public isOwner;
    /// @notice Number of confirmations required to execute a transaction
    uint256 public numConfirmationsRequired;

    /// @notice Array of all transactions
    Transaction[] public transactions;
    /// @notice Mapping from tx index => owner => bool (has confirmed)
    mapping(uint256 => mapping(address => bool)) public isConfirmed;
    mapping(address => uint256) public lastActionTime;
    /*//////////////////////////////////////////////////////////////
                               MODIFIERS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Ensures only owners can call the function
     */
    modifier onlyOwner() {
        require(isOwner[msg.sender], "not owner");
        _;
    }

    modifier twoHoursPassed() {
        require(
            block.timestamp >= lastActionTime[msg.sender] + 2 hours,
            "Please wait for 2 hours"
        );
        _;
    }


    /**
     * @notice Ensures the transaction exists
     * @param _txIndex The transaction index to check
     */
    modifier txExists(uint256 _txIndex) {
        require(_txIndex < transactions.length, "tx does not exist");
        _;
    }

    /**
     * @notice Ensures the transaction has not been executed
     * @param _txIndex The transaction index to check
     */
    modifier notExecuted(uint256 _txIndex) {
        require(!transactions[_txIndex].executed, "tx already executed");
        _;
    }

    /**
     * @notice Ensures the transaction has not been confirmed by the caller
     * @param _txIndex The transaction index to check
     */
    modifier notConfirmed(uint256 _txIndex) {
        require(!isConfirmed[_txIndex][msg.sender], "tx already confirmed");
        _;
    }

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Initialize the multisig wallet with owners and required confirmations
     * @param _owners Array of owner addresses
     * @param _numConfirmationsRequired Number of confirmations required to execute a transaction
     */
    constructor(address[] memory _owners, uint256 _numConfirmationsRequired) {
        require(_owners.length > 0, "owners required");
        require(
            _numConfirmationsRequired > 0 &&
                _numConfirmationsRequired <= _owners.length,
            "invalid number of required confirmations"
        );

        for (uint256 i = 0; i < _owners.length; i++) {
            address owner = _owners[i];

            require(owner != address(0), "invalid owner");
            require(!isOwner[owner], "owner not unique");

            isOwner[owner] = true;
            owners.push(owner);
        }

        numConfirmationsRequired = _numConfirmationsRequired;
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Allow the contract to receive ETH
     */
    receive() external payable {
        // Contract can receive ETH
    }

    /**
     * @notice Submit a new transaction for confirmation
     * @param _to The destination address
     * @param _value The amount of ETH to send
     * @param _data The data payload
     */
    function submitTransaction(
        address _to,
        uint256 _value,
        bytes memory _data
    ) public onlyOwner {
        uint256 txIndex = transactions.length;

        transactions.push(
            Transaction({
                to: _to,
                value: _value,
                data: _data,
                executed: false,
                numConfirmations: 0
            })
        );

        emit SubmitTransaction(msg.sender, txIndex, _to, _value, _data);
    }

    /**
     * @notice Confirm a transaction
     * @param _txIndex The index of the transaction to confirm
     */
    function confirmTransaction(uint256 _txIndex)
        public
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
        notConfirmed(_txIndex)
        twoHoursPassed
    {
        // TODO: Implement transaction confirmation logic
        // This function should:
        // 1. Increment the confirmation count -
        Transaction storage t = transactions[_txIndex];
        t.numConfirmations++; 

        // 2. Mark the transaction as confirmed by the sender
        isConfirmed[_txIndex][msg.sender] = true;
        lastActionTime[msg.sender] = block.timestamp;

        // 3. Emit the appropriate event
        emit ConfirmTransaction(msg.sender, _txIndex);
    }

    /**
     * @notice Execute a confirmed transaction
     * @param _txIndex The index of the transaction to execute
     */
    function executeTransaction(uint256 _txIndex)
        public
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
    {
        Transaction storage transaction = transactions[_txIndex];

        require(
            transaction.numConfirmations >= numConfirmationsRequired,
            "cannot execute tx"
        );

        transaction.executed = true;

        (bool success, ) = transaction.to.call{value: transaction.value}(
            transaction.data
        );
        require(success, "tx failed");

        emit ExecuteTransaction(msg.sender, _txIndex);
    }

    /**
     * @notice Revoke confirmation for a transaction
     * @param _txIndex The index of the transaction to revoke confirmation for
     */
    function revokeConfirmation(uint256 _txIndex)
        public
        onlyOwner
        txExists(_txIndex)
        notExecuted(_txIndex)
        twoHoursPassed
    {
        // TODO: Implement confirmation revocation logic
        // This function should:
        // 1. Check that the sender has confirmed this transaction
        Transaction storage t = transactions[_txIndex];
        require(isConfirmed[_txIndex][msg.sender], "tx not confirmed");

        // 2. Decrement the confirmation count
        t.numConfirmations--; // if i have an array and i want to use less gas, how can get into place in the array in solidity

        // 3. Mark the transaction as not confirmed by the sender
        isConfirmed[_txIndex][msg.sender] = false;
        lastActionTime[msg.sender] = block.timestamp;

        // 4. Emit the appropriate event
        emit RevokeConfirmation(msg.sender, _txIndex);
    }

    /*//////////////////////////////////////////////////////////////
                            VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Get all owners
     * @return Array of owner addresses
     */
    function getOwners() public view returns (address[] memory) {
        return owners;
    }

    /**
     * @notice Get the total number of transactions
     * @return The total number of transactions
     */
    function getTransactionCount() public view returns (uint256) {
        return transactions.length;
    }

    /**
     * @notice Get transaction details
     * @param _txIndex The index of the transaction
     * @return to The destination address
     * @return value The amount of ETH to send
     * @return data The data payload
     * @return executed Whether the transaction has been executed
     * @return numConfirmations The number of confirmations received
     */
    function getTransaction(uint256 _txIndex)
        public
        view
        returns (
            address to,
            uint256 value,
            bytes memory data,
            bool executed,
            uint256 numConfirmations
        )
    {
        Transaction storage transaction = transactions[_txIndex];

        return (
            transaction.to,
            transaction.value,
            transaction.data,
            transaction.executed,
            transaction.numConfirmations
        );
    }
}
