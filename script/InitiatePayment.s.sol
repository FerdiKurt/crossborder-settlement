// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/CrossBorderSettlement.sol";

interface IERC20Mintable {
    function mint(address to, uint256 amount) external;
    function approve(address spender, uint256 amount) external returns (bool);
}

/**
 * @notice Initiates a payment on the settlement contract so that
 *         the off-chain oracle can detect and complete it.
 *
 * Env vars used:
 *  - PRIVATE_KEY      : sender's private key (also can be oracle for demo)
 *  - CONTRACT_ADDRESS : CrossBorderSettlement contract address
 *  - TOKEN_ADDRESS    : MockERC20 token address
 */
contract InitiatePayment is Script {
    function run() external {
        uint256 senderPrivKey = vm.envUint("PRIVATE_KEY");
        address settlementAddr = vm.envAddress("CONTRACT_ADDRESS");
        address tokenAddr = vm.envAddress("TOKEN_ADDRESS");

        vm.startBroadcast(senderPrivKey);

        CrossBorderSettlement settlement = CrossBorderSettlement(settlementAddr);
        IERC20Mintable token = IERC20Mintable(tokenAddr);

        address sender = vm.addr(senderPrivKey);

        // 1. Mint tokens to sender (demo)
        token.mint(sender, 1000e6);

        // 2. Approve settlement contract to pull tokens
        token.approve(address(settlement), type(uint256).max);

        // 3. Initiate cross-border payment
        uint256 paymentId = settlement.initiatePayment(
            tokenAddr,
            100e6,                 // 100 mUSDC
            bytes32("SGP-PHP"),    // corridor
            bytes32("PHP"),        // fiat currency
            sender,                // payoutAgent (for demo, same as sender)
            1 days                 // TTL
        );

        console.log("Payment initiated, ID:", paymentId);
        console.log("Sender:", sender);
        console.log("Waiting for off-chain oracle to complete...");

        vm.stopBroadcast();
    }
}
