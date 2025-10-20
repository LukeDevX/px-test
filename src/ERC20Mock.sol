// SPDX-License-Identifier: MIT
pragma solidity 0.8.17;

import "../lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";

contract ERC20Mock is ERC20 {
    uint8 private _customDecimals;

    constructor(string memory name, string memory symbol, uint8 decimals_) ERC20(name, symbol) {
        _customDecimals = decimals_;
    }

    function mint(address account, uint256 amount) external {
        _mint(account, amount);
    }

    function decimals() public view virtual override returns (uint8) {
        return _customDecimals;
    }

    function transfer(address recipient, uint256 amount) public virtual override returns (bool) {
        uint256 senderBalance = balanceOf(msg.sender);
        if (senderBalance < amount) {
            return false; // 余额不足，返回 false 而不是 revert
        }
        _transfer(msg.sender, recipient, amount);
        return true;
    }

    function transferFrom(address sender, address recipient, uint256 amount) public virtual override returns (bool) {
        uint256 currentAllowance = allowance(sender, _msgSender());
        if (currentAllowance < amount) {
            return false; // 不抛错，直接返回false表示失败
        }

        _transfer(sender, recipient, amount);
        _approve(sender, _msgSender(), currentAllowance - amount);

        return true;
    }
}
