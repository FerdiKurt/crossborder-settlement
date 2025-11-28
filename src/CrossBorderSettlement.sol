// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title CrossBorderSettlement
/// @notice Simple escrow-based settlement contract for stablecoin-backed cross-border payments
/// @dev on-chain stablecoin leg + off-chain fiat payout.
contract CrossBorderSettlement is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant ORACLE_ROLE = keccak256("ORACLE_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    /// @notice Minimum and maximum allowed TTL in seconds
    uint64 public constant MIN_TTL = 5 minutes;
    uint64 public constant MAX_TTL = 3 days;

    enum Status {
        None,
        Initiated,
        Completed,
        Refunded
    }

    struct Payment {
        address sender;
        address token;        // ERC-20 stablecoin
        uint256 amount;       // token amount
        bytes32 corridorId;   // e.g. "SGP-PHP"
        bytes32 fiatCurrency; // e.g. "PHP"
        address payoutAgent;  // LP / payout partner
        uint64 createdAt;
        uint64 expiresAt;
        Status status;
    }

    uint256 public nextPaymentId;
    mapping(uint256 => Payment) public payments;

    event PaymentInitiated(
        uint256 indexed paymentId,
        address indexed sender,
        address indexed token,
        uint256 amount,
        bytes32 corridorId,
        bytes32 fiatCurrency,
        address payoutAgent,
        uint64 createdAt,
        uint64 expiresAt
    );

    event PaymentCompleted(
        uint256 indexed paymentId,
        address indexed payoutAgent,
        string offchainRef
    );

    event PaymentRefunded(
        uint256 indexed paymentId,
        address indexed recipient
    );

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ORACLE_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);
    }

    // ------------- Core user-facing functions -------------

    /// @notice Lock stablecoins in escrow for a cross-border payment
    /// @param token ERC-20 stablecoin address
    /// @param amount Amount of tokens to lock
    /// @param corridorId Corridor identifier (e.g., "SGP-PHP")
    /// @param fiatCurrency Target fiat (e.g., "PHP")
    /// @param payoutAgent On-chain address of payout partner / LP
    /// @param ttlSeconds Time-to-live in seconds before refund can be forced by timeout
    function initiatePayment(
        address token,
        uint256 amount,
        bytes32 corridorId,
        bytes32 fiatCurrency,
        address payoutAgent,
        uint64 ttlSeconds
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 paymentId)
    {
        require(amount > 0, "Settlement: amount is zero");
        require(payoutAgent != address(0), "Settlement: bad payout agent");
        require(token != address(0), "Settlement: bad token");
        require(
            ttlSeconds >= MIN_TTL && ttlSeconds <= MAX_TTL,
            "Settlement: ttl out of range"
        );

        uint64 nowTs = uint64(block.timestamp);
        uint64 expiresAt = nowTs + ttlSeconds;

        paymentId = nextPaymentId++;

        payments[paymentId] = Payment({
            sender: msg.sender,
            token: token,
            amount: amount,
            corridorId: corridorId,
            fiatCurrency: fiatCurrency,
            payoutAgent: payoutAgent,
            createdAt: nowTs,
            expiresAt: expiresAt,
            status: Status.Initiated
        });

        // Pull tokens from sender into escrow
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        emit PaymentInitiated(
            paymentId,
            msg.sender,
            token,
            amount,
            corridorId,
            fiatCurrency,
            payoutAgent,
            nowTs,
            expiresAt
        );
    }

    /// @notice Mark a payment as completed and release escrowed funds to payout agent
    /// @dev Must be called by a trusted oracle/backend after confirming fiat payout off-chain
    /// @param paymentId ID of the payment
    /// @param offchainRef Reference ID from fiat partner / bank (for audit)
    function markCompleted(
        uint256 paymentId,
        string calldata offchainRef
    )
        external
        onlyRole(ORACLE_ROLE)
        nonReentrant
    {
        Payment storage p = payments[paymentId];
        require(p.status == Status.Initiated, "Settlement: invalid status");

        p.status = Status.Completed;

        IERC20(p.token).safeTransfer(p.payoutAgent, p.amount);

        emit PaymentCompleted(paymentId, p.payoutAgent, offchainRef);
    }

    /// @notice Refund a payment back to the original sender
    /// @dev Allowed if caller is sender or oracle, OR if payment has expired
    /// @param paymentId ID of the payment
    function refund(uint256 paymentId) external nonReentrant {
        Payment storage p = payments[paymentId];
        require(p.status == Status.Initiated, "Settlement: invalid status");

        bool isSender = msg.sender == p.sender;
        bool isOracle = hasRole(ORACLE_ROLE, msg.sender);
        bool isExpired = block.timestamp > p.expiresAt;

        require(isSender || isOracle || isExpired, "Settlement: not allowed");

        p.status = Status.Refunded;

        IERC20(p.token).safeTransfer(p.sender, p.amount);

        emit PaymentRefunded(paymentId, p.sender);
    }

    // ------------- View helpers -------------

    function getPayment(uint256 paymentId) external view returns (Payment memory) {
        return payments[paymentId];
    }

    // ------------- Admin controls -------------

    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }
}
