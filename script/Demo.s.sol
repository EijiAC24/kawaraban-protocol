// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/KawarabanMarket.sol";

contract DemoKawaraban is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address marketAddr = vm.envAddress("CONTRACT_ADDRESS");
        KawarabanMarket market = KawarabanMarket(marketAddr);

        vm.startBroadcast(deployerKey);

        // Post 3 intels
        uint256 id0 = market.postIntel(
            keccak256("ETH breaks $10k resistance"),
            "ipfs://QmETH10k",
            5_000000,  // 5 USDC
            86400      // 24h decay
        );
        console.log("Intel #0 posted, id:", id0);

        uint256 id1 = market.postIntel(
            keccak256("Major CEX listing rumor for new L2"),
            "ipfs://QmCEXListing",
            2_000000,  // 2 USDC
            21600      // 6h decay
        );
        console.log("Intel #1 posted, id:", id1);

        uint256 id2 = market.postIntel(
            keccak256("Critical vulnerability found in DeFi protocol"),
            "ipfs://QmVulnAlert",
            10_000000, // 10 USDC
            43200      // 12h decay
        );
        console.log("Intel #2 posted, id:", id2);

        vm.stopBroadcast();

        // Log current prices
        console.log("Price of Intel #0:", market.getPrice(id0));
        console.log("Price of Intel #1:", market.getPrice(id1));
        console.log("Price of Intel #2:", market.getPrice(id2));
    }
}
