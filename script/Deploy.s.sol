// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.17;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {TREXImplementationAuthority} from "src/token/proxy/authority/TREXImplementationAuthority.sol";
import {ITREXImplementationAuthority} from "src/token/proxy/authority/ITREXImplementationAuthority.sol";
import {IAFactory} from "src/token/proxy/authority/IAFactory.sol";
import {IdFactory} from "@onchain-id/solidity/contracts/factory/IdFactory.sol";
import {Identity} from "@onchain-id/solidity/contracts/Identity.sol";
import {ImplementationAuthority as OIDImplementationAuthority} from
    "@onchain-id/solidity/contracts/proxy/ImplementationAuthority.sol";
import {TREXFactory} from "src/token/factory/TREXFactory.sol";
import {ITREXFactory} from "src/token/factory/ITREXFactory.sol";
import {Token} from "src/token/token/Token.sol";
import {IdentityRegistry} from "src/token/registry/implementation/IdentityRegistry.sol";
import {IdentityRegistryStorage} from "src/token/registry/implementation/IdentityRegistryStorage.sol";
import {ClaimTopicsRegistry} from "src/token/registry/implementation/ClaimTopicsRegistry.sol";
import {TrustedIssuersRegistry} from "src/token/registry/implementation/TrustedIssuersRegistry.sol";
import {ModularCompliance} from "src/token/compliance/modular/ModularCompliance.sol";

contract Deploy is Script {
    function run() public {
        vm.startBroadcast();

        address deployer = msg.sender;
        uint256 chainId;
        assembly {
            chainId := chainid()
        }
        console.log("chain id:", chainId);
        console.log("deployer:", deployer);

        // (1) Deploy implementation contracts (logic contracts). These are NOT proxies.
        Token tokenImpl = new Token();
        ClaimTopicsRegistry ctrImpl = new ClaimTopicsRegistry();
        IdentityRegistry irImpl = new IdentityRegistry();
        IdentityRegistryStorage irsImpl = new IdentityRegistryStorage();
        TrustedIssuersRegistry tirImpl = new TrustedIssuersRegistry();
        ModularCompliance mcImpl = new ModularCompliance();

        console.log("logic Token:", address(tokenImpl));
        console.log("logic CTR:", address(ctrImpl));
        console.log("logic IR:", address(irImpl));
        console.log("logic IRS:", address(irsImpl));
        console.log("logic TIR:", address(tirImpl));
        console.log("logic MC:", address(mcImpl));

        // (2) Create the main TREX Implementation Authority (IA).
        //      true => this IA is the reference (root) IA. Other two params left as zero addresses.
        TREXImplementationAuthority ia = new TREXImplementationAuthority(true, address(0), address(0));
        console.log("main IA:", address(ia));

        // (3) Register the current TREX version on IA with all module implementations.
        ITREXImplementationAuthority.TREXContracts memory trex = ITREXImplementationAuthority.TREXContracts({
            tokenImplementation: address(tokenImpl),
            ctrImplementation: address(ctrImpl),
            irImplementation: address(irImpl),
            irsImplementation: address(irsImpl),
            tirImplementation: address(tirImpl),
            mcImplementation: address(mcImpl)
        });

        // Version triple (major.minor.patch).
        ITREXImplementationAuthority.Version memory ver =
            ITREXImplementationAuthority.Version({major: 1, minor: 0, patch: 0});

        // Add & activate this version so factories will use it moving forward.
        ia.addAndUseTREXVersion(ver, trex);
        console.log("IA version set:", ver.major, ver.minor, ver.patch);

        // (4) Set up OnchainID stack: deploy Identity implementation and its ImplementationAuthority.
        Identity oidImpl = new Identity(deployer, true);
        console.log("logic OID Identity:", address(oidImpl));
        OIDImplementationAuthority oidIA = new OIDImplementationAuthority(address(oidImpl));
        console.log("OID ImplementationAuthority:", address(oidIA));

        // (5) Deploy IdFactory using OnchainID IA; TREXFactory will use this to auto-create ONCHAINIDs.
        IdFactory idFactory = new IdFactory(address(oidIA));
        console.log("IdFactory:", address(idFactory));

        // (6) Deploy TREXFactory with the main IA + IdFactory.
        TREXFactory factory = new TREXFactory(address(ia), address(idFactory));
        console.log("TREXFactory:", address(factory));

        // (7) Wire permissions/links among factories and IA.
        idFactory.addTokenFactory(address(factory));
        ia.setTREXFactory(address(factory));
        IAFactory iaFactory = new IAFactory(address(factory));
        ia.setIAFactory(address(iaFactory));
        console.log("IAFactory:", address(iaFactory));

        ITREXFactory.TokenDetails memory td;
        td.owner = deployer;
        td.name = "PX1020T";
        td.symbol = "PX";
        td.decimals = 6;
        td.irs = address(0);
        td.ONCHAINID = address(0);

        ITREXFactory.ClaimDetails memory cd;

        // (9) Deploy the TREX suite. `salt` ties the group of proxies; reuse salt to query addresses.
        string memory salt = "PX-1";
        factory.deployTREXSuite(salt, td, cd);

        // Retrieve the freshly deployed token proxy address for confirmation.
        address deployedToken = factory.getToken(salt);
        console.log("TREX suite deployed. token:", deployedToken);

        vm.stopBroadcast();
    }
}
