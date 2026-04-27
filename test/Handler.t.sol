// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/MyToken.sol";

contract Handler is Test {
    MyToken public token;

    address public alice = address(0xA1);
    address public bob = address(0xB2);
    address public carol = address(0xC3);

    address[] public users;

    constructor(MyToken _token) {
        token = _token;

        users.push(alice);
        users.push(bob);
        users.push(carol);

        token.mint(alice, 1000 ether);
        token.mint(bob, 1000 ether);
        token.mint(carol, 1000 ether);
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 amount) public {
        address from = users[fromSeed % users.length];
        address to = users[toSeed % users.length];

        vm.assume(to != address(0));
        vm.assume(from != to);

        uint256 balance = token.balanceOf(from);
        amount = bound(amount, 0, balance);

        vm.prank(from);
        token.transfer(to, amount);
    }

    function mint(uint256 userSeed, uint256 amount) public {
        address user = users[userSeed % users.length];
        amount = bound(amount, 0, 100 ether);
        token.mint(user, amount);
    }
}