// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/KawarabanMarket.sol";

contract DeployKawaraban is Script {
    address constant BASE_SEPOLIA_USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerKey);
        KawarabanMarket market = new KawarabanMarket(BASE_SEPOLIA_USDC);
        vm.stopBroadcast();

        console.log("KawarabanMarket deployed at:", address(market));
    }
}
