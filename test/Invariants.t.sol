// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";
import "../src/MyToken.sol";
import "./Handler.t.sol";

contract InvariantsTest is Test {
    MyToken token;
    Handler handler;

    address alice = address(0xA1);
    address bob = address(0xB2);
    address carol = address(0xC3);

    function setUp() public {
        token = new MyToken();
        handler = new Handler(token);

        targetContract(address(handler));
    }

    function invariant_TotalSupplyEqualsSumOfBalances() public view {
        uint256 sum =
            token.balanceOf(alice) +
            token.balanceOf(bob) +
            token.balanceOf(carol);

        assertEq(token.totalSupply(), sum);
    }

    function invariant_NoBalanceExceedsTotalSupply() public view {
        assertLe(token.balanceOf(alice), token.totalSupply());
        assertLe(token.balanceOf(bob), token.totalSupply());
        assertLe(token.balanceOf(carol), token.totalSupply());
    }
}