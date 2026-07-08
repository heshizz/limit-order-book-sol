// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title IERC20Minimal
/// @notice The three token calls this book actually needs.
interface IERC20Minimal {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function transfer(address to, uint256 value) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

/// @title OrderMath
/// @notice Pure helpers shared by the order book.
library OrderMath {
    /// @notice Quote value of an order at the given price and amount.
    /// @dev Price is quote units per base unit; amount is base units.
    function notional(uint128 price, uint128 amount) internal pure returns (uint256) {
        return uint256(price) * uint256(amount);
    }

    /// @notice True when price sits inside the configured band.
    function isPriceInRange(uint128 price, uint128 minPrice, uint128 maxPrice) internal pure returns (bool) {
        return price >= minPrice && price <= maxPrice;
    }
}

/// @title LimitOrderBook
/// @notice Place and cancel escrowed limit orders for one token pair.
contract LimitOrderBook {
    using OrderMath for uint128;

    /// @notice Stored order state.
    struct Order {
        address maker;
        bool isBid;
        bool active;
        uint128 price;
        uint128 amount;
        uint64 createdAt;
    }

    uint128 public constant MIN_PRICE = 1;
    uint128 public constant MAX_PRICE = 1e18;
    uint128 public constant MAX_AMOUNT = 1e24;

    IERC20Minimal public immutable baseToken;
    IERC20Minimal public immutable quoteToken;
    address public owner;
    bool public paused;

    uint256 public nextOrderId = 1;
    mapping(uint256 => Order) private _orders;
    mapping(address => uint256[]) private _ordersByMaker;

    event OrderPlaced(uint256 indexed orderId, address indexed maker, bool isBid, uint128 price, uint128 amount);
    event OrderCancelled(uint256 indexed orderId, address indexed maker, uint128 refunded);
    event PausedSet(bool paused);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error ZeroAmount();
    error PriceOutOfRange(uint128 price);
    error AmountTooLarge(uint128 amount);
    error UnknownOrder(uint256 orderId);
    error OrderInactive(uint256 orderId);
    error NotMaker(uint256 orderId, address caller);
    error EscrowTransferFailed();
    error NotOwner();
    error ContractPaused();
    error ZeroAddress();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert ContractPaused();
        _;
    }

    /// @notice Wire the two tokens and set the deployer as owner.
    constructor(IERC20Minimal baseToken_, IERC20Minimal quoteToken_) {
        if (address(baseToken_) == address(0) || address(quoteToken_) == address(0)) revert ZeroAddress();
        baseToken = baseToken_;
        quoteToken = quoteToken_;
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    /// @notice Place a limit order and escrow the matching funds.
    /// @param isBid True for a bid paying quote, false for an ask posting base.
    /// @param price Quote units per base unit, bounded by MIN_PRICE and MAX_PRICE.
    /// @param amount Base units to trade, bounded by MAX_AMOUNT.
    /// @return orderId Identifier assigned to the new order.
    function place(bool isBid, uint128 price, uint128 amount)
        external
        whenNotPaused
        returns (uint256 orderId)
    {
        if (amount == 0) revert ZeroAmount();
        if (amount > MAX_AMOUNT) revert AmountTooLarge(amount);
        if (!price.isPriceInRange(MIN_PRICE, MAX_PRICE)) revert PriceOutOfRange(price);

        orderId = nextOrderId++;
        _orders[orderId] = Order({
            maker: msg.sender,
            isBid: isBid,
            active: true,
            price: price,
            amount: amount,
            createdAt: uint64(block.timestamp)
        });
        _ordersByMaker[msg.sender].push(orderId);

        if (isBid) {
            _pullEscrow(quoteToken, msg.sender, price.notional(amount));
        } else {
            _pullEscrow(baseToken, msg.sender, amount);
        }
        emit OrderPlaced(orderId, msg.sender, isBid, price, amount);
    }

    /// @notice Cancel one of your orders and reclaim the escrow.
    /// @return refunded Amount of the escrowed token sent back to the maker.
    function cancel(uint256 orderId) external returns (uint128 refunded) {
        Order storage order = _orders[orderId];
        if (order.maker == address(0)) revert UnknownOrder(orderId);
        if (!order.active) revert OrderInactive(orderId);
        if (order.maker != msg.sender) revert NotMaker(orderId, msg.sender);
        order.active = false;
        refunded = order.amount;
        _refund(order);
        emit OrderCancelled(orderId, msg.sender, refunded);
    }

    /// @notice Cancel several orders in one call; skips unknown or foreign ids.
    /// @return cancelledCount Number of orders actually closed.
    function batchCancel(uint256[] calldata orderIds) external returns (uint256 cancelledCount) {
        for (uint256 i = 0; i < orderIds.length; i++) {
            uint256 orderId = orderIds[i];
            Order storage order = _orders[orderId];
            if (order.maker != msg.sender || !order.active) continue;
            order.active = false;
            _refund(order);
            emit OrderCancelled(orderId, msg.sender, order.amount);
            cancelledCount++;
        }
    }

    /// @notice Read the stored fields of an order.
    function getOrder(uint256 orderId) external view returns (Order memory) {
        if (_orders[orderId].maker == address(0)) revert UnknownOrder(orderId);
        return _orders[orderId];
    }

    /// @notice All order ids ever created by a maker, active or not.
    function getOrdersByMaker(address maker) external view returns (uint256[] memory) {
        return _ordersByMaker[maker];
    }

    /// @notice Escrow a caller would lock for the given side, price, and amount.
    function escrowRequired(bool isBid, uint128 price, uint128 amount) external pure returns (uint256) {
        return isBid ? price.notional(amount) : uint256(amount);
    }

    /// @notice Pause or resume order placement. Cancels stay open on purpose.
    function setPaused(bool paused_) external onlyOwner {
        paused = paused_;
        emit PausedSet(paused_);
    }

    /// @notice Hand ownership to a new address.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        address previous = owner;
        owner = newOwner;
        emit OwnershipTransferred(previous, newOwner);
    }

    function _pullEscrow(IERC20Minimal token, address from, uint256 value) private {
        bool ok = token.transferFrom(from, address(this), value);
        if (!ok) revert EscrowTransferFailed();
    }

    function _refund(Order storage order) private {
        IERC20Minimal token = order.isBid ? quoteToken : baseToken;
        uint256 value = order.isBid ? order.price.notional(order.amount) : uint256(order.amount);
        bool ok = token.transfer(order.maker, value);
        if (!ok) revert EscrowTransferFailed();
    }
}
