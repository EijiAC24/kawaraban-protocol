// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function allowance(address owner, address spender) external view returns (uint256);
}

contract KawarabanMarket {
    struct Intel {
        address publisher;
        bytes32 contentHash;
        string  contentURI;
        uint256 maxPrice;
        uint256 decayPeriod;
        uint256 publishedAt;
        uint256 totalRevenue;
        uint16  purchaseCount;
    }

    IERC20 public immutable usdc;

    mapping(uint256 => Intel) public intels;
    mapping(uint256 => mapping(address => bool)) public hasAccess;
    uint256 public nextIntelId;

    event IntelPosted(uint256 indexed intelId, address indexed publisher, uint256 maxPrice, uint256 decayPeriod);
    event AccessPurchased(uint256 indexed intelId, address indexed buyer, uint256 pricePaid, uint256 timeElapsed);

    constructor(address _usdc) {
        usdc = IERC20(_usdc);
    }

    function postIntel(
        bytes32 contentHash,
        string calldata contentURI,
        uint256 maxPrice,
        uint256 decayPeriod
    ) external returns (uint256 intelId) {
        require(maxPrice > 0, "maxPrice must be > 0");
        require(decayPeriod > 0, "decayPeriod must be > 0");

        intelId = nextIntelId++;
        intels[intelId] = Intel({
            publisher: msg.sender,
            contentHash: contentHash,
            contentURI: contentURI,
            maxPrice: maxPrice,
            decayPeriod: decayPeriod,
            publishedAt: block.timestamp,
            totalRevenue: 0,
            purchaseCount: 0
        });

        emit IntelPosted(intelId, msg.sender, maxPrice, decayPeriod);
    }

    function getPrice(uint256 intelId) public view returns (uint256) {
        Intel storage intel = intels[intelId];
        require(intel.publisher != address(0), "Intel does not exist");

        uint256 elapsed = block.timestamp - intel.publishedAt;
        if (elapsed >= intel.decayPeriod) return 0;

        return intel.maxPrice * (intel.decayPeriod - elapsed) / intel.decayPeriod;
    }

    function purchaseAccess(uint256 intelId) external {
        Intel storage intel = intels[intelId];
        require(intel.publisher != address(0), "Intel does not exist");
        require(!hasAccess[intelId][msg.sender], "Already has access");

        uint256 price = getPrice(intelId);
        hasAccess[intelId][msg.sender] = true;

        if (price > 0) {
            require(usdc.transferFrom(msg.sender, intel.publisher, price), "USDC transfer failed");
        }

        intel.totalRevenue += price;
        intel.purchaseCount++;

        uint256 elapsed = block.timestamp - intel.publishedAt;
        emit AccessPurchased(intelId, msg.sender, price, elapsed);
    }

    function getIntel(uint256 intelId) external view returns (Intel memory) {
        require(intels[intelId].publisher != address(0), "Intel does not exist");
        return intels[intelId];
    }

    function batchGetPrices(uint256[] calldata intelIds) external view returns (uint256[] memory prices) {
        prices = new uint256[](intelIds.length);
        for (uint256 i = 0; i < intelIds.length; i++) {
            prices[i] = getPrice(intelIds[i]);
        }
    }
}
