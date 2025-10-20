// SPDX-License-Identifier: GPL-3.0

/**
 *     NOTICE
 *
 *     The T-REX software is licensed under a proprietary license or the GPL v.3.
 *     If you choose to receive it under the GPL v.3 license, the following applies:
 *     T-REX is a suite of smart contracts implementing the ERC-3643 standard and
 *     developed by Tokeny to manage and transfer financial assets on EVM blockchains
 *
 *     Copyright (C) 2023, Tokeny sàrl.
 *
 *     This program is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     This program is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */
pragma solidity 0.8.17;

import "./AbstractModule.sol";

/**
 * @title AllowMintModule
 * @notice 控制是否允许“铸造（mint）”的模块（按合规合约维度）
 * @dev    仅影响 from=address(0) 的 canTransfer 检查；转账/销毁不受影响。
 */
contract AllowMintModule is AbstractModule {
    // 每个合规合约是否暂停铸造：true=暂停（不允许 mint）
    mapping(address => bool) private _mintPaused;

    // ======= 管理函数（仅合规合约经由 callModuleFunction 转发可调） =======

    function setMintAllowed(bool _allowed) external onlyComplianceCall {
        _mintPaused[msg.sender] = !_allowed;
    }

    function pauseMint() external onlyComplianceCall {
        _mintPaused[msg.sender] = true;
    }

    function unpauseMint() external onlyComplianceCall {
        _mintPaused[msg.sender] = false;
    }

    function isMintPaused(address _compliance) external view returns (bool) {
        return _mintPaused[_compliance];
    }

    // ======= IModule 回调（本模块无需在动作后维护状态） =======

    // solhint-disable-next-line no-empty-blocks
    function moduleTransferAction(address, address, uint256) external override onlyComplianceCall {}
    // solhint-disable-next-line no-empty-blocks
    function moduleMintAction(address, uint256) external override onlyComplianceCall {}
    // solhint-disable-next-line no-empty-blocks
    function moduleBurnAction(address, uint256) external override onlyComplianceCall {}

    // ======= 合规检查：当 from==address(0) 且已暂停铸造，则拒绝 =======
    function moduleCheck(address _from, address, uint256, address _compliance) external view override returns (bool) {
        if (_from == address(0) && _mintPaused[_compliance]) {
            return false; // 拒绝 mint
        }
        return true; // 其他情况不干预
    }

    // ======= 绑定/元信息 =======
    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    function name() public pure returns (string memory _name) {
        return "AllowMintModule";
    }
}
