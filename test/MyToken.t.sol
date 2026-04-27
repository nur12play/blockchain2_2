// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/MyToken.sol";

contract MyTokenTest is Test {
    MyToken token;

    address alice = address(1);
    address bob = address(2);
    address carol = address(3);

    function setUp() public {
        token = new MyToken();
        token.mint(alice, 1000);
    }

    function testMint() public view {
        assertEq(token.balanceOf(alice), 1000);
    }

    function testMintIncreasesTotalSupply() public {
        token.mint(bob, 500);
        assertEq(token.totalSupply(), 1500);
    }

    function testMintToZeroAddressFails() public {
        vm.expectRevert("Zero address");
        token.mint(address(0), 100);
    }

    function testTransfer() public {
        vm.prank(alice);
        token.transfer(bob, 100);

        assertEq(token.balanceOf(alice), 900);
        assertEq(token.balanceOf(bob), 100);
    }

    function testTransferFullBalance() public {
        vm.prank(alice);
        token.transfer(bob, 1000);

        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), 1000);
    }

    function testTransferZeroAmount() public {
        vm.prank(alice);
        token.transfer(bob, 0);

        assertEq(token.balanceOf(alice), 1000);
        assertEq(token.balanceOf(bob), 0);
    }

    function testTransferFail() public {
        vm.expectRevert("Not enough balance");
        vm.prank(bob);
        token.transfer(alice, 100);
    }

    function testTransferToZeroAddressFails() public {
        vm.expectRevert("Zero address");
        vm.prank(alice);
        token.transfer(address(0), 100);
    }

    function testApprove() public {
        vm.prank(alice);
        token.approve(bob, 200);

        assertEq(token.allowance(alice, bob), 200);
    }

    function testApproveOverwrite() public {
        vm.startPrank(alice);
        token.approve(bob, 200);
        token.approve(bob, 50);
        vm.stopPrank();

        assertEq(token.allowance(alice, bob), 50);
    }

    function testApproveZeroAddressFails() public {
        vm.expectRevert("Zero address");
        vm.prank(alice);
        token.approve(address(0), 100);
    }

    function testTransferFrom() public {
        vm.prank(alice);
        token.approve(bob, 200);

        vm.prank(bob);
        token.transferFrom(alice, bob, 100);

        assertEq(token.balanceOf(alice), 900);
        assertEq(token.balanceOf(bob), 100);
        assertEq(token.allowance(alice, bob), 100);
    }

    function testTransferFromUsesExactAllowance() public {
        vm.prank(alice);
        token.approve(bob, 100);

        vm.prank(bob);
        token.transferFrom(alice, bob, 100);

        assertEq(token.allowance(alice, bob), 0);
    }

    function testTransferFromFailsWithoutApproval() public {
        vm.expectRevert("Not allowed");
        vm.prank(bob);
        token.transferFrom(alice, bob, 100);
    }

    function testTransferFromFailsIfAllowanceTooLow() public {
        vm.prank(alice);
        token.approve(bob, 50);

        vm.expectRevert("Not allowed");
        vm.prank(bob);
        token.transferFrom(alice, bob, 100);
    }

    function testTransferFromFailsIfBalanceTooLow() public {
        vm.prank(alice);
        token.approve(bob, 2000);

        vm.expectRevert("Not enough balance");
        vm.prank(bob);
        token.transferFrom(alice, bob, 1500);
    }
}