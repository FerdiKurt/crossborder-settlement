// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/CrossBorderSettlement.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockERC20 is ERC20 {
    constructor() ERC20("Mock USD Coin", "mUSDC") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract CrossBorderSettlementTest is Test {
    CrossBorderSettlement settlement;
    MockERC20 token;

    address sender = address(0x1);
    address oracle = address(0x2);
    address payoutAgent = address(0x3);

    uint256 constant INITIAL_BALANCE = 1_000_000e6; // 6 decimals like USDC

    function setUp() public {
        settlement = new CrossBorderSettlement();
        token = new MockERC20();

        // Grant oracle role
        settlement.grantRole(settlement.ORACLE_ROLE(), oracle);

        // Mint tokens to sender and approve settlement contract
        token.mint(sender, INITIAL_BALANCE);

        vm.prank(sender);
        token.approve(address(settlement), type(uint256).max);
    }

    function testInitiateLocksFundsAndStoresState() public {
        uint256 amount = 100e6;
        uint64 ttl = 1 days;

        vm.prank(sender);
        uint256 paymentId = settlement.initiatePayment(
            address(token),
            amount,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            ttl
        );

        // Check token balances
        assertEq(token.balanceOf(sender), INITIAL_BALANCE - amount, "sender bal");
        assertEq(token.balanceOf(address(settlement)), amount, "escrow bal");

        // Check stored payment
        CrossBorderSettlement.Payment memory p = settlement.getPayment(paymentId);
        assertEq(p.sender, sender);
        assertEq(p.token, address(token));
        assertEq(p.amount, amount);
        assertEq(p.payoutAgent, payoutAgent);
        assertEq(uint256(p.status), uint256(CrossBorderSettlement.Status.Initiated));
        assertGt(p.expiresAt, p.createdAt);
    }

    function testOnlyOracleCanMarkCompleted() public {
        uint256 amount = 200e6;
        uint64 ttl = 1 days;

        vm.prank(sender);
        uint256 paymentId = settlement.initiatePayment(
            address(token),
            amount,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            ttl
        );

        // Non-oracle should revert
        vm.prank(sender);
        vm.expectRevert(); // AccessControl revert
        settlement.markCompleted(paymentId, "OFFCHAIN-REF-1");

        // Oracle can complete
        vm.prank(oracle);
        settlement.markCompleted(paymentId, "OFFCHAIN-REF-1");

        // Funds moved to payout agent
        assertEq(token.balanceOf(payoutAgent), amount, "payout agent bal");
        assertEq(token.balanceOf(address(settlement)), 0, "escrow empty");

        CrossBorderSettlement.Payment memory p = settlement.getPayment(paymentId);
        assertEq(uint256(p.status), uint256(CrossBorderSettlement.Status.Completed));
    }

    function testRefundBySenderBeforeExpiry() public {
        uint256 amount = 150e6;
        uint64 ttl = 1 days;

        vm.prank(sender);
        uint256 paymentId = settlement.initiatePayment(
            address(token),
            amount,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            ttl
        );

        // Sender calls refund before expiry
        vm.prank(sender);
        settlement.refund(paymentId);

        // Funds returned to sender
        assertEq(token.balanceOf(sender), INITIAL_BALANCE, "sender refunded");
        assertEq(token.balanceOf(address(settlement)), 0, "escrow empty");

        CrossBorderSettlement.Payment memory p = settlement.getPayment(paymentId);
        assertEq(uint256(p.status), uint256(CrossBorderSettlement.Status.Refunded));
    }

    function testRefundAfterExpiryByAnyone() public {
        uint256 amount = 120e6;
        uint64 ttl = 1 days;

        vm.prank(sender);
        uint256 paymentId = settlement.initiatePayment(
            address(token),
            amount,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            ttl
        );

        // Warp past expiry and have a random address trigger refund
        vm.warp(block.timestamp + 2 days);
        address random = address(0xBEEF);

        vm.prank(random);
        settlement.refund(paymentId);

        assertEq(token.balanceOf(sender), INITIAL_BALANCE, "sender refunded");
        assertEq(token.balanceOf(address(settlement)), 0);

        CrossBorderSettlement.Payment memory p = settlement.getPayment(paymentId);
        assertEq(uint256(p.status), uint256(CrossBorderSettlement.Status.Refunded));
    }

    function testCannotRefundAfterCompleted() public {
        uint256 amount = 90e6;
        uint64 ttl = 1 days;

        vm.prank(sender);
        uint256 paymentId = settlement.initiatePayment(
            address(token),
            amount,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            ttl
        );

        vm.prank(oracle);
        settlement.markCompleted(paymentId, "OFFCHAIN-REF-2");

        // Attempt refund should revert
        vm.prank(sender);
        vm.expectRevert(bytes("Settlement: invalid status"));
        settlement.refund(paymentId);
    }

    error EnforcedPause(); // matches OZ Pausable error
    function testPausePreventsNewPayments() public {
        // Pause by PAUSER_ROLE (deployer)
        vm.prank(address(this));
        settlement.pause();

        vm.prank(sender);
        vm.expectRevert(EnforcedPause.selector);
        settlement.initiatePayment(
            address(token),
            100e6,
            bytes32("SGP-PHP"),
            bytes32("PHP"),
            payoutAgent,
            1 days
        );
    }
}
