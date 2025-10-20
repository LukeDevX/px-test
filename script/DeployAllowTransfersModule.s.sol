// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";

import {IModularCompliance} from "src/token/compliance/modular/IModularCompliance.sol";
import {AllowTransfersModule} from "src/token/compliance/modular/modules/AllowTransfersModule.sol";

contract DeployAllowTransfersModule is Script {
    function run() external {
        address complianceAddr = address(0x987D40Ed8F0D5143156B93630d7404fEcc4b2c64);

        bool allowValue = false;

        vm.startBroadcast();

        console.log("deployer:", msg.sender);
        console.log("ModularCompliance:", complianceAddr);

        // 1) Deployment module implementation
        AllowTransfersModule module_ = new AllowTransfersModule();
        console.log("AllowTransfersModule deployed:", address(module_));

        // 2) Binding to a Compliance Aggregator
        IModularCompliance mc = IModularCompliance(complianceAddr);
        mc.addModule(address(module_));
        console.log("module added to compliance");

        // 3) Setting the switch
        bytes memory cd = abi.encodeWithSelector(AllowTransfersModule.setTransfersAllowed.selector, allowValue);
        mc.callModuleFunction(cd, address(module_));
        console.log("setTransfersAllowed(%s) applied", allowValue);

        vm.stopBroadcast();
    }
}
