// SPDX-License-Identifier: MIT
pragma solidity ^0.8.33;

import "forge-std/Test.sol";

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

interface IUniswapV2Router {
    function swapExactETHForTokens(
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external payable returns (uint256[] memory amounts);

    function getAmountsOut(
        uint256 amountIn,
        address[] calldata path
    ) external view returns (uint256[] memory amounts);
}

contract ForkTest is Test {
    IERC20 usdc = IERC20(0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48);
    
    IUniswapV2Router router = IUniswapV2Router(0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D);
    
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant USDC_ADDR = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;

    function setUp() public {
        vm.createSelectFork(vm.rpcUrl("mainnet"));
    }

    // Тест 1: читаем реальный USDC total supply
    function testReadUSDCTotalSupply() public view {
        uint256 supply = usdc.totalSupply();
        assertGt(supply, 0);
        console.log("USDC Total Supply:", supply);
    }

    // Тест 2: симулируем swap ETH -> USDC через Uniswap V2
    function testUniswapV2Swap() public {
        address[] memory path = new address[](2);
        path[0] = WETH;
        path[1] = USDC_ADDR;

        uint256 ethAmount = 1 ether;

        // Проверяем ожидаемый выход
        uint256[] memory amountsOut = router.getAmountsOut(ethAmount, path);
        console.log("Expected USDC out:", amountsOut[1]);
        assertGt(amountsOut[1], 0);

        // Даём адресу ETH и делаем swap
        vm.deal(address(this), ethAmount);

        uint256 usdcBefore = usdc.balanceOf(address(this));

        router.swapExactETHForTokens{value: ethAmount}(
            0,                  // amountOutMin (0 для теста)
            path,
            address(this),
            block.timestamp + 300
        );

        uint256 usdcAfter = usdc.balanceOf(address(this));
        assertGt(usdcAfter, usdcBefore);
        console.log("USDC received:", usdcAfter - usdcBefore);
    }
}