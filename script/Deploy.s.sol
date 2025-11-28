// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/CrossBorderSettlement.sol";
import "../test/CrossBorderSettlement.t.sol"; // for MockERC20

/**
 * @notice Deploys:
 *  - MockERC20 (mUSDC)
 *  - CrossBorderSettlement
 *
 * Grants ORACLE_ROLE to the deployer for local testing.
 */
contract Deploy is Script {
    function run() external {
        uint256 deployerPrivKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerPrivKey);

        // 1. Deploy mock USDC
        MockERC20 token = new MockERC20();

        // 2. Deploy settlement contract
        CrossBorderSettlement settlement = new CrossBorderSettlement();

        // 3. Grant ORACLE_ROLE to deployer
        settlement.grantRole(
            settlement.ORACLE_ROLE(),
            vm.addr(deployerPrivKey)
        );

        vm.stopBroadcast();

        console.log("MockERC20 deployed at:", address(token));
        console.log("CrossBorderSettlement deployed at:", address(settlement));
    }
}
