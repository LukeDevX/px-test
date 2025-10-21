// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.17;

import "./AbstractModule.sol";

/**
 * @title AllowTransfersModule
 * @notice 允许/禁止交易的开关模块
 * @dev    可升级模块，按“合规合约地址”维度维护一个布尔开关：true=允许转账，false=禁止转账。
 *         - 默认允许（内部用 paused 来存储，默认为 false）。
 *         - 仅已绑定的合规合约可调用开关修改函数（通过 ModularCompliance.callModuleFunction）。
 *         - moduleCheck 中若处于暂停（paused==true）则返回 false 阻断交易。
 */
contract AllowTransfersModule is AbstractModule {
    // 每个合规合约的暂停状态：true 表示暂停（不允许转账）
    mapping(address => bool) private _paused;

    /**
     * @notice 设置是否允许转账（语义化接口）
     * @param _allowed true=允许，false=禁止
     * @dev    仅合规合约自身可通过 callModuleFunction 调用
     */
    function setTransfersAllowed(bool _allowed) external onlyComplianceCall {
        _paused[msg.sender] = !_allowed;
    }

    /**
     * @notice 暂停转账
     * @dev    仅合规合约调用
     */
    function pauseTransfers() external onlyComplianceCall {
        _paused[msg.sender] = true;
    }

    /**
     * @notice 取消暂停
     * @dev    仅合规合约调用
     */
    function unpauseTransfers() external onlyComplianceCall {
        _paused[msg.sender] = false;
    }

    /**
     * @notice 查询指定合规合约是否处于暂停
     */
    function isPaused(address _compliance) external view returns (bool) {
        return _paused[_compliance];
    }

    /**
     * @dev IModule: 转账后动作（本模块无需处理）
     */
    // solhint-disable-next-line no-empty-blocks
    function moduleTransferAction(address, address, uint256) external override onlyComplianceCall {}

    /**
     * @dev IModule: 铸造后动作（本模块无需处理）
     */
    // solhint-disable-next-line no-empty-blocks
    function moduleMintAction(address, uint256) external override onlyComplianceCall {}

    /**
     * @dev IModule: 销毁后动作（本模块无需处理）
     */
    // solhint-disable-next-line no-empty-blocks
    function moduleBurnAction(address, uint256) external override onlyComplianceCall {}

    /**
     * @dev IModule: 合规性检查。若处于暂停则拒绝交易。
     */
    function moduleCheck(address, address, uint256, address _compliance) external view override returns (bool) {
        return !_paused[_compliance];
    }

    /**
     * @dev IModule: 允许所有合规合约绑定
     */
    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    /**
     * @dev IModule: 即插即用
     */
    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    /**
     * @dev IModule: 模块名
     */
    function name() public pure returns (string memory _name) {
        return "AllowTransfersModule";
    }
}
