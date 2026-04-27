// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract LendingPool {
    IERC20 public token;

    uint256 public constant LTV = 75;           // 75% Loan-to-Value
    uint256 public constant INTEREST_RATE = 10; // 10% годовых (линейная модель)
    uint256 public constant LIQUIDATION_THRESHOLD = 80; // ликвидация при > 80% LTV
    uint256 public constant LIQUIDATION_BONUS = 5;      // 5% бонус ликвидатору

    struct Position {
        uint256 deposited;
        uint256 borrowed;
        uint256 borrowTimestamp;
    }

    mapping(address => Position) public positions;

    event Deposited(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Liquidated(address indexed user, address indexed liquidator, uint256 amount);

    constructor(address _token) {
        token = IERC20(_token);
    }

    function deposit(uint256 amount) external {
        require(amount > 0, "Zero amount");
        token.transferFrom(msg.sender, address(this), amount);
        positions[msg.sender].deposited += amount;
        emit Deposited(msg.sender, amount);
    }

    function borrow(uint256 amount) external {
        require(amount > 0, "Zero amount");
        Position storage pos = positions[msg.sender];
        require(pos.deposited > 0, "No collateral");

        uint256 maxBorrow = (pos.deposited * LTV) / 100;
        uint256 currentDebt = _currentDebt(msg.sender);
        require(currentDebt + amount <= maxBorrow, "Exceeds LTV");

        // Обновляем долг с накопленными процентами
        pos.borrowed = currentDebt + amount;
        pos.borrowTimestamp = block.timestamp;

        token.transfer(msg.sender, amount);
        emit Borrowed(msg.sender, amount);
    }

    function repay(uint256 amount) external {
        require(amount > 0, "Zero amount");
        Position storage pos = positions[msg.sender];

        uint256 debt = _currentDebt(msg.sender);
        require(debt > 0, "No debt");

        uint256 repayAmount = amount > debt ? debt : amount;

        token.transferFrom(msg.sender, address(this), repayAmount);

        pos.borrowed = debt - repayAmount;
        pos.borrowTimestamp = block.timestamp;

        emit Repaid(msg.sender, repayAmount);
    }

    function withdraw(uint256 amount) external {
        require(amount > 0, "Zero amount");
        Position storage pos = positions[msg.sender];
        require(pos.deposited >= amount, "Not enough deposited");

        // Проверяем health factor после вывода
        uint256 newDeposited = pos.deposited - amount;
        uint256 debt = _currentDebt(msg.sender);

        if (debt > 0) {
            uint256 newMaxBorrow = (newDeposited * LTV) / 100;
            require(debt <= newMaxBorrow, "Health factor too low");
        }

        pos.deposited -= amount;
        token.transfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function liquidate(address user) external {
        require(user != msg.sender, "Cannot liquidate yourself");

        uint256 debt = _currentDebt(user);
        require(debt > 0, "No debt");

        Position storage pos = positions[user];

        // Ликвидация если LTV превышен
        uint256 currentLTV = (debt * 100) / pos.deposited;
        require(currentLTV >= LIQUIDATION_THRESHOLD, "Not liquidatable");

        uint256 collateralToSeize = debt + (debt * LIQUIDATION_BONUS) / 100;
        if (collateralToSeize > pos.deposited) {
            collateralToSeize = pos.deposited;
        }

        token.transferFrom(msg.sender, address(this), debt);

        pos.borrowed = 0;
        pos.borrowTimestamp = 0;
        pos.deposited -= collateralToSeize;

        token.transfer(msg.sender, collateralToSeize);

        emit Liquidated(user, msg.sender, debt);
    }

    function healthFactor(address user) external view returns (uint256) {
        Position memory pos = positions[user];
        uint256 debt = _currentDebt(user);
        if (debt == 0) return type(uint256).max;
        return (pos.deposited * LTV) / (debt * 100);
    }

    function _currentDebt(address user) public view returns (uint256) {
        Position memory pos = positions[user];
        if (pos.borrowed == 0) return 0;

        uint256 elapsed = block.timestamp - pos.borrowTimestamp;
        uint256 interest = (pos.borrowed * INTEREST_RATE * elapsed) / (365 days * 100);
        return pos.borrowed + interest;
    }
}