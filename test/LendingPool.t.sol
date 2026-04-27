// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/LendingPool.sol";
import "../src/MyToken.sol";

contract LendingPoolTest is Test {
    LendingPool public pool;
    MyToken public token;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address liquidator = makeAddr("liquidator");

    uint256 constant MINT_AMOUNT = 1_000_000 ether;
    uint256 constant DEPOSIT_AMOUNT = 10_000 ether;

    function setUp() public {
        token = new MyToken();
        pool = new LendingPool(address(token));

        token.mint(alice, MINT_AMOUNT);
        token.mint(bob, MINT_AMOUNT);
        token.mint(liquidator, MINT_AMOUNT);

        vm.prank(alice);
        token.approve(address(pool), type(uint256).max);

        vm.prank(bob);
        token.approve(address(pool), type(uint256).max);

        vm.prank(liquidator);
        token.approve(address(pool), type(uint256).max);
    }

    // ===== DEPOSIT =====

    function test_Deposit_Success() public {
        vm.prank(alice);
        pool.deposit(DEPOSIT_AMOUNT);

        (uint256 deposited,,) = pool.positions(alice);
        assertEq(deposited, DEPOSIT_AMOUNT);
    }

    function test_Deposit_ZeroAmount_Reverts() public {
        vm.prank(alice);
        vm.expectRevert("Zero amount");
        pool.deposit(0);
    }

    // ===== BORROW =====

    function test_Borrow_WithinLTV() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);

        uint256 maxBorrow = (DEPOSIT_AMOUNT * 75) / 100;
        pool.borrow(maxBorrow);

        assertEq(token.balanceOf(alice), MINT_AMOUNT - DEPOSIT_AMOUNT + maxBorrow);
        vm.stopPrank();
    }

    function test_Borrow_ExceedsLTV_Reverts() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);

        uint256 tooMuch = (DEPOSIT_AMOUNT * 76) / 100;
        vm.expectRevert("Exceeds LTV");
        pool.borrow(tooMuch);
        vm.stopPrank();
    }

    function test_Borrow_NoCollateral_Reverts() public {
        vm.prank(alice);
        vm.expectRevert("No collateral");
        pool.borrow(1000 ether);
    }

    function test_Borrow_ZeroAmount_Reverts() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        vm.expectRevert("Zero amount");
        pool.borrow(0);
        vm.stopPrank();
    }

    // ===== REPAY =====

    function test_Repay_Full() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(5000 ether);
        pool.repay(5000 ether);

        uint256 debt = pool._currentDebt(alice);
        assertEq(debt, 0);
        vm.stopPrank();
    }

    function test_Repay_Partial() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(5000 ether);
        pool.repay(2000 ether);

        uint256 debt = pool._currentDebt(alice);
        assertEq(debt, 3000 ether);
        vm.stopPrank();
    }

    function test_Repay_NoDebt_Reverts() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        vm.expectRevert("No debt");
        pool.repay(1000 ether);
        vm.stopPrank();
    }

    // ===== WITHDRAW =====

    function test_Withdraw_NoDebt() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.withdraw(DEPOSIT_AMOUNT);

        (uint256 deposited,,) = pool.positions(alice);
        assertEq(deposited, 0);
        vm.stopPrank();
    }

    function test_Withdraw_WithDebt_HealthFactorOk() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(1000 ether); // небольшой долг
        pool.withdraw(1000 ether); // немного выводим
        vm.stopPrank();
    }

    function test_Withdraw_WithDebt_TooMuch_Reverts() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(7000 ether); // 70% LTV

        vm.expectRevert("Health factor too low");
        pool.withdraw(9000 ether); // нельзя вывести почти всё
        vm.stopPrank();
    }

    // ===== INTEREST =====

    function test_Interest_AccruedOverTime() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(5000 ether);
        vm.stopPrank();

        uint256 debtBefore = pool._currentDebt(alice);

        // Прматываем 1 год вперёд
        vm.warp(block.timestamp + 365 days);

        uint256 debtAfter = pool._currentDebt(alice);
        assertGt(debtAfter, debtBefore);

        // ~10% годовых = 500 ether процентов
        assertApproxEqAbs(debtAfter, 5500 ether, 10 ether);
    }

    // ===== LIQUIDATION =====

    function test_Liquidation_Success() public {
        // Alice депозит и займ на 75% LTV
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(7000 ether);
        vm.stopPrank();

        // Прматываем время — проценты увеличивают долг выше 80%
        vm.warp(block.timestamp + 730 days); // 2 года = ~20% процентов

        uint256 debtAfter = pool._currentDebt(alice);
        uint256 currentLTV = (debtAfter * 100) / DEPOSIT_AMOUNT;
        assertGe(currentLTV, 80);

        // Ликвидатор ликвидирует
        uint256 liquidatorBalanceBefore = token.balanceOf(liquidator);

        vm.prank(liquidator);
        pool.liquidate(alice);

        // Ликвидатор получил бонус
        assertGt(token.balanceOf(liquidator), liquidatorBalanceBefore);

        // Долг Alice обнулён
        assertEq(pool._currentDebt(alice), 0);
    }

    function test_Liquidation_HealthyPosition_Reverts() public {
        vm.startPrank(alice);
        pool.deposit(DEPOSIT_AMOUNT);
        pool.borrow(1000 ether);
        vm.stopPrank();

        vm.prank(liquidator);
        vm.expectRevert("Not liquidatable");
        pool.liquidate(alice);
    }
}