// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/AMM.sol";
import "../src/LPToken.sol";
import "../src/MyToken.sol";

contract AMMTest is Test {
    AMM public amm;
    MyToken public tokenA;
    MyToken public tokenB;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    uint256 constant INITIAL_MINT = 1_000_000 ether;
    uint256 constant LIQUIDITY_A = 100_000 ether;
    uint256 constant LIQUIDITY_B = 100_000 ether;

    function setUp() public {
        tokenA = new MyToken();
        tokenB = new MyToken();
        amm = new AMM(address(tokenA), address(tokenB));

        // Минтим токены
        tokenA.mint(alice, INITIAL_MINT);
        tokenB.mint(alice, INITIAL_MINT);
        tokenA.mint(bob, INITIAL_MINT);
        tokenB.mint(bob, INITIAL_MINT);

        // Alice добавляет начальную ликвидность
        vm.startPrank(alice);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        amm.addLiquidity(LIQUIDITY_A, LIQUIDITY_B);
        vm.stopPrank();

        vm.startPrank(bob);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();
    }

    // ===== ADD LIQUIDITY =====

    function test_AddLiquidity_FirstProvider() public view {
        (uint256 rA, uint256 rB) = amm.getReserves();
        assertEq(rA, LIQUIDITY_A);
        assertEq(rB, LIQUIDITY_B);
        assertGt(amm.lpToken().balanceOf(alice), 0);
    }

    function test_AddLiquidity_SecondProvider() public {
        vm.prank(bob);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        assertGt(amm.lpToken().balanceOf(bob), 0);
        (uint256 rA, uint256 rB) = amm.getReserves();
        assertEq(rA, LIQUIDITY_A + 10_000 ether);
        assertEq(rB, LIQUIDITY_B + 10_000 ether);
    }

    function test_AddLiquidity_ZeroAmount_Reverts() public {
        vm.prank(bob);
        vm.expectRevert("Zero amount");
        amm.addLiquidity(0, 1000 ether);
    }

    // ===== REMOVE LIQUIDITY =====

    function test_RemoveLiquidity_Full() public {
        uint256 lpBalance = amm.lpToken().balanceOf(alice);
        uint256 tokenABefore = tokenA.balanceOf(alice);

        vm.prank(alice);
        amm.removeLiquidity(lpBalance);

        assertEq(amm.lpToken().balanceOf(alice), 0);
        assertGt(tokenA.balanceOf(alice), tokenABefore);
    }

    function test_RemoveLiquidity_Partial() public {
        uint256 lpBalance = amm.lpToken().balanceOf(alice);

        vm.prank(alice);
        amm.removeLiquidity(lpBalance / 2);

        assertGt(amm.lpToken().balanceOf(alice), 0);
        (uint256 rA,) = amm.getReserves();
        assertGt(rA, 0);
    }

    function test_RemoveLiquidity_ZeroAmount_Reverts() public {
        vm.prank(alice);
        vm.expectRevert("Zero LP amount");
        amm.removeLiquidity(0);
    }

    // ===== SWAP =====

    function test_Swap_TokenAForTokenB() public {
        uint256 amountIn = 1000 ether;
        uint256 bobTokenBBefore = tokenB.balanceOf(bob);

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenA), amountIn, 0);

        assertGt(amountOut, 0);
        assertEq(tokenB.balanceOf(bob), bobTokenBBefore + amountOut);
    }

    function test_Swap_TokenBForTokenA() public {
        uint256 amountIn = 1000 ether;
        uint256 bobTokenABefore = tokenA.balanceOf(bob);

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenB), amountIn, 0);

        assertGt(amountOut, 0);
        assertEq(tokenA.balanceOf(bob), bobTokenABefore + amountOut);
    }

    function test_Swap_Slippage_Reverts() public {
        vm.prank(bob);
        vm.expectRevert("Slippage: amount out too low");
        amm.swap(address(tokenA), 1000 ether, type(uint256).max);
    }

    function test_Swap_InvalidToken_Reverts() public {
        vm.prank(bob);
        vm.expectRevert("Invalid token");
        amm.swap(address(0x123), 1000 ether, 0);
    }

    function test_Swap_ZeroAmount_Reverts() public {
        vm.prank(bob);
        vm.expectRevert("Zero amount in");
        amm.swap(address(tokenA), 0, 0);
    }

    // ===== K INVARIANT =====

    function test_K_IncreasesAfterSwap() public {
        (uint256 rA_before, uint256 rB_before) = amm.getReserves();
        uint256 k_before = rA_before * rB_before;

        vm.prank(bob);
        amm.swap(address(tokenA), 1000 ether, 0);

        (uint256 rA_after, uint256 rB_after) = amm.getReserves();
        uint256 k_after = rA_after * rB_after;

        // k должен увеличиться или остаться из-за комиссии
        assertGe(k_after, k_before);
    }

    function test_GetAmountOut_Formula() public view {
        uint256 amountOut = amm.getAmountOut(1000 ether, 100_000 ether, 100_000 ether);
        // Ожидаем ~990 из-за 0.3% fee
        assertGt(amountOut, 980 ether);
        assertLt(amountOut, 1000 ether);
    }

    // ===== FUZZ =====

    function testFuzz_Swap(uint256 amountIn) public {
        amountIn = bound(amountIn, 1 ether, 10_000 ether);

        vm.prank(bob);
        uint256 amountOut = amm.swap(address(tokenA), amountIn, 0);

        assertGt(amountOut, 0);
        assertLt(amountOut, amountIn * 2); // sanity check
    }

    function testFuzz_AddRemoveLiquidity(uint256 amount) public {
        amount = bound(amount, 1 ether, 100_000 ether);

        vm.startPrank(bob);
        uint256 lpMinted = amm.addLiquidity(amount, amount);
        assertGt(lpMinted, 0);

        amm.removeLiquidity(lpMinted);
        assertEq(amm.lpToken().balanceOf(bob), 0);
        vm.stopPrank();
    }
}