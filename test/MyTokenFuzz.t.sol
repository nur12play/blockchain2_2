// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/MyToken.sol";

contract MyTokenFuzzTest is Test {
    MyToken token;

    address alice = address(1);
    address bob = address(2);

    function setUp() public {
        token = new MyToken();
        token.mint(alice, 1_000_000 ether);
    }

    function testFuzzTransfer(uint256 amount) public {
        vm.assume(amount <= token.balanceOf(alice));

        uint256 aliceBefore = token.balanceOf(alice);
        uint256 bobBefore = token.balanceOf(bob);

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(alice), aliceBefore - amount);
        assertEq(token.balanceOf(bob), bobBefore + amount);
        assertEq(token.totalSupply(), 1_000_000 ether);
    }
}