// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {ClaimIssuer} from "lib/solidity/contracts/ClaimIssuer.sol";
import {ITrustedIssuersRegistry} from "src/token/registry/interface/ITrustedIssuersRegistry.sol";
import {IClaimIssuer as OID_IClaimIssuer} from "@onchain-id/solidity/contracts/interface/IClaimIssuer.sol";

contract DeployClaimIssuer is Script {
    function run() external {
        // 1: Load config
        address signer = msg.sender;
        address tirAddr = address(0xc032E1B413eA65560A363F2cEF7D2EdF187BA1b5);
        uint256 topic = 1;
        vm.startBroadcast();

        address deployer = msg.sender;
        console.log("deployer:", deployer);
        console.log("signer (purpose=3):", signer);
        console.log("TIR:", tirAddr);
        console.log("topic:", topic);

        // 2.Deploy ClaimIssuer contract
        ClaimIssuer issuer = new ClaimIssuer(deployer);
        console.log("ClaimIssuer deployed:", address(issuer));

        // 3. Add claim signing key
        bytes32 keyId = keccak256(abi.encode(signer));
        issuer.addKey(keyId, 3, 1);
        console.log("added claim signer key (purpose=3) for:", signer);

        // 4: Register issuer in TIR, Build topics array for registration
        uint256[] memory topics = new uint256[](1);
        topics[0] = 1;

        // Bind to TIR contract and register issuer
        ITrustedIssuersRegistry tir = ITrustedIssuersRegistry(tirAddr);
        tir.addTrustedIssuer(OID_IClaimIssuer(address(issuer)), topics);
        console.log("registered issuer in TIR with topic:", topic);

        vm.stopBroadcast();
    }
}
