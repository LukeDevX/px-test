// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import {console} from "forge-std/console.sol";
import {Script} from "forge-std/Script.sol";
import {IToken as KNSC} from "../src/token/token/IToken.sol";
import {IToken as KNSF} from "../src/token/token/IToken.sol";
import "../src/Teller.sol";
import "../src/ERC20Mock.sol";

contract DeployTeller is Script {
    KNSC public kns_token1;
    KNSF public kns_token2;
    Teller public teller;
    ERC20Mock public usdc;

    address owner;
    address signer;
    address multisig;
    address dev;
    address withdrawalAddress;

    function setUp() public {}

    function getChainID() public view returns (uint256) {
        uint256 id;
        assembly {
            id := chainid()
        }
        return id;
    }

    function run() public {
        vm.startBroadcast();
        uint256 chainId = getChainID();
        console.log("chain id: ", chainId);
        console.log("Deployer: ", msg.sender);

        // * 正式环境修改
        // owner = address(0xCd39E2F1398bf0f4fD28114369273B37B1917A6A);
        // signer = address(0x595933aa404b902d6615Ba6178e3867ff4518c87);
        // multisig = address(0xCd39E2F1398bf0f4fD28114369273B37B1917A6A);
        // dev = address(0xbEb5186470bbDA3630BD669b1b51CA8459027682);
        // withdrawalAddress = address(0x108aD40EDEa9a1001c3941f1ca336f99C393C56d);

        // * test环境修改
        owner = msg.sender;
        signer = msg.sender;
        multisig = msg.sender;
        dev = msg.sender;
        withdrawalAddress = msg.sender;

        // 1.部署token
        // kns_token1 = new KNSC(msg.sender);
        // kns_token2 = new KNSF(msg.sender);

        // Arbitrum usdc address: 0xaf88d065e77c8cC2239327C5EDb3A432268e5831
        // mock usdc address: 0x9A41AA109BE8c88B9Ad24C03828a4B1209d530BC
        usdc = ERC20Mock(0xaf88d065e77c8cC2239327C5EDb3A432268e5831);

        teller = new Teller(
            owner,
            address(0x208c3343CFE1A19E9BbB6cf4E0fF09eB67186F2a),
            address(0x208c3343CFE1A19E9BbB6cf4E0fF09eB67186F2a),
            address(usdc),
            signer,
            multisig,
            dev,
            withdrawalAddress
        );

        // kns_token1.mint(address(teller), 100_000e6);
        // kns_token2.mint(address(teller), 100_000e6);

        // 2. add whitelist
        // kns_token1.addToTransferWhitelist(address(teller));
        // kns_token2.addToTransferWhitelist(address(teller));

        // ---------------test---------------------
        // usdc.mint(msg.sender, 100_000e6);
        // usdc.mint(address(teller), 1_000_000e6);
        // kns_token1.approve(address(teller), 100_000e6);
        // usdc.approve(address(teller), 100_000e6);

        // teller.addToTellerWhitelisted(msg.sender);
        // // teller.addToTellerWhitelisted(address(0x27539C0f943a9f04da4e1F6C72CdA39C6af5e20b));

        // teller.startSubscriptionPhase();
        // teller.invest(address(kns_token1), 100_000e6);
        // teller.startLockupPhase();
        // teller.setStage(uint8(3));
        // teller.redeem(address(kns_token1), 1_000e6);

        // teller.withdrawUSDC(100_000e6);

        vm.stopBroadcast();
        console.log("Teller deployed at: ", address(teller));
    }
}
