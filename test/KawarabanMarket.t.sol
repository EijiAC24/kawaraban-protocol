// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/KawarabanMarket.sol";

contract MockUSDC {
    string public name = "USD Coin";
    uint8 public decimals = 6;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "Insufficient balance");
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");
        balanceOf[from] -= amount;
        allowance[from][msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract KawarabanMarketTest is Test {
    event IntelPosted(uint256 indexed intelId, address indexed publisher, uint256 maxPrice, uint256 decayPeriod);
    event AccessPurchased(uint256 indexed intelId, address indexed buyer, uint256 pricePaid, uint256 timeElapsed);

    KawarabanMarket market;
    MockUSDC usdc;

    address publisher = makeAddr("publisher");
    address buyer = makeAddr("buyer");

    bytes32 constant HASH = keccak256("breaking news: ETH hits 10k");
    string constant URI = "ipfs://QmTest123";
    uint256 constant MAX_PRICE = 5_000000; // 5 USDC
    uint256 constant DECAY_PERIOD = 86400; // 24 hours

    function setUp() public {
        usdc = new MockUSDC();
        market = new KawarabanMarket(address(usdc));

        // Fund buyer with 100 USDC
        usdc.mint(buyer, 100_000000);
    }

    // ========== Post Intel Tests ==========

    function test_postIntel() public {
        vm.prank(publisher);
        uint256 id = market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        assertEq(id, 0);
        assertEq(market.nextIntelId(), 1);

        KawarabanMarket.Intel memory intel = market.getIntel(0);
        assertEq(intel.publisher, publisher);
        assertEq(intel.contentHash, HASH);
        assertEq(keccak256(bytes(intel.contentURI)), keccak256(bytes(URI)));
        assertEq(intel.maxPrice, MAX_PRICE);
        assertEq(intel.decayPeriod, DECAY_PERIOD);
        assertEq(intel.totalRevenue, 0);
        assertEq(intel.purchaseCount, 0);
    }

    function test_postIntel_emitsEvent() public {
        vm.prank(publisher);
        vm.expectEmit(true, true, false, true);
        emit IntelPosted(0, publisher, MAX_PRICE, DECAY_PERIOD);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);
    }

    function test_postIntel_incrementsId() public {
        vm.startPrank(publisher);
        uint256 id0 = market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);
        uint256 id1 = market.postIntel(HASH, URI, 2_000000, 3600);
        vm.stopPrank();

        assertEq(id0, 0);
        assertEq(id1, 1);
        assertEq(market.nextIntelId(), 2);
    }

    function test_postIntel_revertZeroPrice() public {
        vm.prank(publisher);
        vm.expectRevert("maxPrice must be > 0");
        market.postIntel(HASH, URI, 0, DECAY_PERIOD);
    }

    function test_postIntel_revertZeroDecay() public {
        vm.prank(publisher);
        vm.expectRevert("decayPeriod must be > 0");
        market.postIntel(HASH, URI, MAX_PRICE, 0);
    }

    // ========== Price Decay Tests ==========

    function test_getPrice_atStart() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        uint256 price = market.getPrice(0);
        assertEq(price, MAX_PRICE);
    }

    function test_getPrice_halfDecay() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.warp(block.timestamp + DECAY_PERIOD / 2);
        uint256 price = market.getPrice(0);
        assertEq(price, MAX_PRICE / 2); // 2.5 USDC
    }

    function test_getPrice_quarterDecay() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.warp(block.timestamp + DECAY_PERIOD / 4);
        uint256 price = market.getPrice(0);
        assertEq(price, MAX_PRICE * 3 / 4); // 3.75 USDC
    }

    function test_getPrice_fullDecay() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.warp(block.timestamp + DECAY_PERIOD);
        uint256 price = market.getPrice(0);
        assertEq(price, 0);
    }

    function test_getPrice_pastDecay() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.warp(block.timestamp + DECAY_PERIOD * 2);
        uint256 price = market.getPrice(0);
        assertEq(price, 0);
    }

    function test_getPrice_revertNonExistent() public {
        vm.expectRevert("Intel does not exist");
        market.getPrice(999);
    }

    // ========== Purchase Access Tests ==========

    function test_purchaseAccess_fullPrice() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.startPrank(buyer);
        usdc.approve(address(market), MAX_PRICE);
        market.purchaseAccess(0);
        vm.stopPrank();

        assertTrue(market.hasAccess(0, buyer));
        assertEq(usdc.balanceOf(buyer), 100_000000 - MAX_PRICE);
        assertEq(usdc.balanceOf(publisher), MAX_PRICE);

        KawarabanMarket.Intel memory intel = market.getIntel(0);
        assertEq(intel.totalRevenue, MAX_PRICE);
        assertEq(intel.purchaseCount, 1);
    }

    function test_purchaseAccess_decayedPrice() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        // Warp 50%
        vm.warp(block.timestamp + DECAY_PERIOD / 2);
        uint256 expectedPrice = MAX_PRICE / 2;

        vm.startPrank(buyer);
        usdc.approve(address(market), expectedPrice);
        market.purchaseAccess(0);
        vm.stopPrank();

        assertTrue(market.hasAccess(0, buyer));
        assertEq(usdc.balanceOf(buyer), 100_000000 - expectedPrice);
        assertEq(usdc.balanceOf(publisher), expectedPrice);
    }

    function test_purchaseAccess_freeAfterDecay() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.warp(block.timestamp + DECAY_PERIOD);

        vm.prank(buyer);
        market.purchaseAccess(0); // No approval needed, price is 0

        assertTrue(market.hasAccess(0, buyer));
        assertEq(usdc.balanceOf(buyer), 100_000000); // No USDC spent
        assertEq(usdc.balanceOf(publisher), 0);
    }

    function test_purchaseAccess_emitsEvent() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.startPrank(buyer);
        usdc.approve(address(market), MAX_PRICE);

        vm.expectEmit(true, true, false, true);
        emit AccessPurchased(0, buyer, MAX_PRICE, 0);
        market.purchaseAccess(0);
        vm.stopPrank();
    }

    // ========== Edge Cases ==========

    function test_purchaseAccess_revertNonExistent() public {
        vm.prank(buyer);
        vm.expectRevert("Intel does not exist");
        market.purchaseAccess(999);
    }

    function test_purchaseAccess_revertDuplicate() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.startPrank(buyer);
        usdc.approve(address(market), MAX_PRICE * 2);
        market.purchaseAccess(0);

        vm.expectRevert("Already has access");
        market.purchaseAccess(0);
        vm.stopPrank();
    }

    function test_purchaseAccess_revertInsufficientBalance() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        address poorBuyer = makeAddr("poorBuyer");
        usdc.mint(poorBuyer, 1_000000); // Only 1 USDC

        vm.startPrank(poorBuyer);
        usdc.approve(address(market), MAX_PRICE);
        vm.expectRevert("Insufficient balance");
        market.purchaseAccess(0);
        vm.stopPrank();
    }

    function test_purchaseAccess_revertInsufficientAllowance() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        vm.startPrank(buyer);
        usdc.approve(address(market), 1_000000); // Only 1 USDC approved
        vm.expectRevert("Insufficient allowance");
        market.purchaseAccess(0);
        vm.stopPrank();
    }

    // ========== Batch & View Tests ==========

    function test_batchGetPrices() public {
        vm.startPrank(publisher);
        market.postIntel(HASH, URI, 5_000000, 86400);  // 5 USDC, 24h
        market.postIntel(HASH, URI, 2_000000, 3600);   // 2 USDC, 1h
        market.postIntel(HASH, URI, 10_000000, 43200);  // 10 USDC, 12h
        vm.stopPrank();

        uint256[] memory ids = new uint256[](3);
        ids[0] = 0;
        ids[1] = 1;
        ids[2] = 2;

        uint256[] memory prices = market.batchGetPrices(ids);
        assertEq(prices[0], 5_000000);
        assertEq(prices[1], 2_000000);
        assertEq(prices[2], 10_000000);

        // Warp 1 hour
        vm.warp(block.timestamp + 3600);
        prices = market.batchGetPrices(ids);

        // Intel 0: 5_000000 * (86400-3600)/86400 = 4791666
        assertEq(prices[0], uint256(5_000000) * 82800 / 86400);
        // Intel 1: fully decayed
        assertEq(prices[1], 0);
        // Intel 2: 10_000000 * (43200-3600)/43200 = 9166666
        assertEq(prices[2], uint256(10_000000) * 39600 / 43200);
    }

    function test_getIntel_revertNonExistent() public {
        vm.expectRevert("Intel does not exist");
        market.getIntel(999);
    }

    function test_publisherHasNoAutoAccess() public {
        vm.prank(publisher);
        market.postIntel(HASH, URI, MAX_PRICE, DECAY_PERIOD);

        assertFalse(market.hasAccess(0, publisher));
    }
}
