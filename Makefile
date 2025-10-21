# Try to include variables from .env file (if it exists)
-include .env

# build target: compile smart contracts
build:; forge build

.PHONY: init 
init:
	forge install foundry-rs/forge-std@v1.11.0 transmissions11/solmate OpenZeppelin/openzeppelin-foundry-upgrades OpenZeppelin/openzeppelin-contracts-upgradeable@v4.8.3 OpenZeppelin/openzeppelin-contracts@v4.8.3 onchain-id/solidity@2.2.1 && forge remappings

# source .env

# test target: clean build and run all tests
.PHONY: test
test:
	forge clean && forge b && forge t

# cov_summary target: generate a concise coverage summary report, excluding mocks and script directories
.PHONY: cov_summary
cov_summary:
	forge clean && forge b && forge coverage --no-match-coverage "(mocks|script)" --report summary

# cov_report target: remove old reports, generate a new lcov coverage report, and convert it to an HTML report using genhtml
.PHONY: cov_report
cov_report:
	@if [ -d coverage ]; then rm -r coverage; fi  # remove old coverage directory if it exists
	@if [ -d report ]; then rm -r report; fi      # remove old report directory if it exists
	forge clean                                    # clean build outputs
	forge b                                        # rebuild
	forge coverage --no-match-coverage "(mocks|script)" --report lcov  # generate lcov coverage data
	genhtml lcov.info -o report --branch-coverage --ignore-errors inconsistent  # generate visual HTML report

# anvil_start target: start a local anvil node and fork from mainnet
.PHONY: anvil_start
anvil_start:
	@echo "Start running anvil node at PORT: ${ANVIL_PORT}"
	anvil --block-time 10 --fork-url $(ANVIL_ENDPOINT) --port $(ANVIL_PORT)

# anvil_fund target: allocate test ETH to a specified account
.PHONY: anvil_fund
anvil_fund:
	@echo "Setting balance to 10_000 ether for: $(DEPLOYER)"
	@curl http://localhost:8545 -X POST -H "Content-Type: application/json" \
		--data '{"method":"anvil_setBalance","params":["$(strip $(DEPLOYER))","0x021e19e0c9bab2400000"],"id":1,"jsonrpc":"2.0"}'
	echo "Current balance of $(DEPLOYER):"
	@cast balance $(DEPLOYER)


# Define directories and file sets
SRC_DIR := src              # contract source directory
FLATTEN_DIR := flatten      # output directory for flattened contracts
ABI_DIR := abis             # output directory for ABI files
OUT_DIR := out/             # forge build output directory
SOL_FILES := $(shell find $(SRC_DIR) -type f -name "*.sol")  # all .sol files
JSON_FILES := $(wildcard $(OUT_DIR)/**/*.json)  # all generated JSON files

# generate_docs target: generate documentation
.PHONY: generate_docs
generate_docs:
	@echo "Generating documents..."
	forge doc --build

# flatten target: flatten all contract files into a single file per contract
.PHONY: flatten
flatten: $(FLATTEN_DIR)

# Actual flattening process
$(FLATTEN_DIR):
	mkdir -p $(FLATTEN_DIR)
	@for file in $(SOL_FILES); do \
		echo "Flattening $$file..."; \
		forge flatten $$file --output $(FLATTEN_DIR)/$$(basename $$file); \
	done

# abi target: extract ABI and save it as JSON files
abi:
	@forge build --silent
	@mkdir -p $(ABI_DIR)
	@for f in $(SOL_FILES); do \
		contract_name=$$(basename $$f); \
		contract_name=$$(echo $$contract_name | cut -d. -f1); \
		json_file="$(OUT_DIR)/$$contract_name.sol/$$contract_name.json"; \
		if [ -f "$$json_file" ]; then \
			jq '.abi' "$$json_file" > "$(ABI_DIR)/$$contract_name.json"; \
		else \
			echo "abi not found for $$contract_name."; \
		fi; \
	done

# clean target: remove all build-generated directories
.PHONY: clean
clean:
	@rm -r broadcast   # remove deployment records
	@rm -r flatten     # remove flattened contract output
	@rm -r abis        # remove ABI files
	@rm -r report      # remove coverage reports


# All script files
SCRIPTS := $(shell find script -name "*.s.sol")

# Define a template command for batch deploying all scripts (function-like variable)
define deploy_scripts
	@echo "Starting batch deployment of $(SCRIPTS) to $(1)..."
	@if [ -z "$(SCRIPTS)" ]; then \
		echo "No .sol scripts found. Please check the directory and filenames."; \
		exit 1; \
	fi
	@for script in $(SCRIPTS); do \
		echo "Deploying $$script to $(1)..."; \
		forge script $$script \
			--force \
			--slow \
			--gas-estimate-multiplier 200 \
			--broadcast \
			--rpc-url $(2) \
			--private-key $(PRIVATE_KEY) \
			$(if $(3),--verify --etherscan-api-key $(3)); \
	done
endef


# deploy target: deploy to a specified network
.PHONY: deploy
deploy:
	@if [ -z "$(network)" ]; then \
		echo "❌ Please specify a network variable, e.g.: make deploy network=sepolia"; \
		exit 1; \
	fi; \
	if [ "$(network)" = "mainnet" ]; then \
		$(MAKE) deploy_mainnet; \
	elif [ "$(network)" = "bsc" ]; then \
		$(MAKE) deploy_bsc; \
	elif [ "$(network)" = "polygon" ]; then \
		$(MAKE) deploy_polygon; \
	elif [ "$(network)" = "arbitrum" ]; then \
		$(MAKE) deploy_arbitrum; \
	elif [ "$(network)" = "optimism" ]; then \
		$(MAKE) deploy_optimism; \
	elif [ "$(network)" = "sepolia" ]; then \
		$(MAKE) deploy_sepolia; \
	elif [ "$(network)" = "bsc_testnet" ]; then \
		$(MAKE) deploy_bsc_testnet; \
	elif [ "$(network)" = "local" ]; then \
		$(MAKE) deploy_local; \
	else \
		echo "Unsupported network=$(network). Supported values: mainnet, bsc, polygon, arbitrum, optimism, sepolia, bsc_testnet, localhost"; \
		exit 1; \
	fi
# ===================
# Add $(API_KEY) to enable VERIFY, omit it to skip verification
# Deploy contracts to various networks; verification runs only if the corresponding API key (third parameter) is set
# ===================
.PHONY: deploy_mainnet
deploy_mainnet:
	$(call deploy_scripts,Mainnet,$(MAINNET_RPC),$(SCAN_API_KEY))

.PHONY: deploy_bsc
deploy_bsc:
	$(call deploy_scripts,BSC,$(BSC_RPC),$(SCAN_API_KEY))

.PHONY: deploy_polygon
deploy_polygon:
	$(call deploy_scripts,Polygon,$(POLYGON_RPC),$(SCAN_API_KEY))

.PHONY: deploy_arbitrum
deploy_arbitrum:
	$(call deploy_scripts,Arbitrum,$(ARB_RPC),$(SCAN_API_KEY))

.PHONY: deploy_optimism
deploy_optimism:
	$(call deploy_scripts,Optimism,$(OP_RPC),$(SCAN_API_KEY))

.PHONY: deploy_sepolia
deploy_sepolia:
	$(call dekeyHasPurposeploy_scripts,Sepolia,$(SEPOLIA_RPC),$(SCAN_API_KEY))

.PHONY: deploy_bsc_testnet
deploy_bsc_testnet:
	$(call deploy_scripts,BSC_TESTNET,$(SCAN_API_KEY))

.PHONY: deploy_local
deploy_local:
	$(call deploy_scripts,localhost,http://localhost:8545)
	

# make add-claim-signer \
# IDENTITY=0x197Fe99FFa3F39aB97772DcdbFDa151F0dE352b5 \
# USER=0x8Aa9a6c60706f4aB54446b21C4aBc6cc449D10A7 \
# KEY_PURPOSE=3 \
# KEY_TYPE=1

# make add-claim-signer \
# IDENTITY= 0x9C246856af7010AEDCdeB3513dA69aBCcde50E7c \
# USER=0x8Aa9a6c60706f4aB54446b21C4aBc6cc449D10A7 \
# KEY_PURPOSE=3 \
# KEY_TYPE=1

.PHONY: add-claim-signer
add-claim-signer:
	@echo "➡️  Adding claim signer key..."
	cast send $(IDENTITY) \
		"addKey(bytes32,uint256,uint256)" \
		$$(cast --to-bytes32 $(USER)) $(KEY_PURPOSE) $(KEY_TYPE) \
		--private-key $(PRIVATE_KEY) \
		--rpc-url $(SEPOLIA_RPC)
	@echo "✅ Claim signer added: $(USER)"


.PHONY: register-and-mint
register-and-mint:
	@set -euo pipefail; \
	  test -n "$(strip $(RPC))" || { echo "❌ RPC not set"; exit 1; }; \
	  test -n "$(strip $(USER))" || { echo "❌ USER not set"; exit 1; }; \
	  test -n "$(strip $(IDFACTORY))" || { echo "❌ IDFACTORY not set"; exit 1; }; \
	  test -n "$(strip $(IR))" || { echo "❌ IR (IdentityRegistry) not set"; exit 1; }; \
	  test -n "$(strip $(TOKEN))" || { echo "❌ TOKEN not set"; exit 1; }; \
	  test -n "$(strip $(CLAIM_ISSUER))" || { echo "❌ CLAIM_ISSUER not set"; exit 1; }; \
	  ADMIN_PK="$${ADMIN_PK:-717a40260a8fbec9b2b9328982d3ecb128168a7b5fc68c56f0a1d41513851ca0}"; \
	  CLAIM_SIGNER_PK="$${CLAIM_SIGNER_PK:-$$ADMIN_PK}"; \
	  TOPIC="$${TOPIC:-1}"; SCHEME="$${SCHEME:-1}"; DATA="$${DATA:-a1}"; URI="$${URI:-ai}"; COUNTRY="$${COUNTRY:-156}"; \
	  echo "➡️  0) Environment ready: USER=$(USER)"; \
	  \
	  echo "➡️  1) Compute management keys (user/admin)..."; \
	  USER_KEY=$$(cast keccak $$(cast abi-encode "f(address)" $(USER))); \
	  ADMIN_ADDR=$$(cast wallet address --private-key $$ADMIN_PK); \
	  ADMIN_KEY=$$(cast keccak $$(cast abi-encode "f(address)" $$ADMIN_ADDR)); \
	  echo "    USER_KEY=$$USER_KEY"; echo "    ADMIN_ADDR=$$ADMIN_ADDR"; echo "    ADMIN_KEY=$$ADMIN_KEY"; \
	  \
	  echo "➡️  1.1) Check if Identity already exists..."; \
	  PRE_ID=$$(cast call $(IDFACTORY) "getIdentity(address)(address)" $(USER) --rpc-url $(RPC)); \
	  if [ "$$PRE_ID" = "0x0000000000000000000000000000000000000000" ]; then \
	    echo "➡️  1.2) Create new Identity (with user/admin management keys)..."; \
	    SALT="$${SALT:-$(USER)}"; \
	    KEYS_JSON="[$$(cast keccak "$$(cast abi-encode 'f(address)' "$$(cast wallet address --private-key $$ADMIN_PK)")")]"; \
	    cast send $(IDFACTORY) "createIdentityWithManagementKeys(address,string,bytes32[])(address)" \
	      $(USER) "$$SALT" "$$KEYS_JSON" --private-key $$ADMIN_PK --rpc-url $(RPC); \
	    sleep 2; \
	  else \
	    echo "    Already exists, skipping creation: $$PRE_ID"; \
	  fi; \
	  IDENTITY=$$(cast call $(IDFACTORY) "getIdentity(address)(address)" $(USER) --rpc-url $(RPC)); \
	  test "$$IDENTITY" != "0x0000000000000000000000000000000000000000" || { echo "❌ Failed to retrieve Identity"; exit 1; }; \
	  echo "    ✅ Identity: $$IDENTITY"; \
	  \
	  echo "➡️  2) Generate claim signature and write to Identity..."; \
  		DATA_HEX=$$(cast --from-utf8 "$$DATA"); [ -n "$$DATA_HEX" ] || DATA_HEX=0x; \
  		ENC=$$(cast abi-encode "f(address,uint256,bytes)" $$IDENTITY $$TOPIC $$DATA_HEX); \
  		DATAHASH=$$(cast keccak $$ENC); \
  		SIG=$$(cast wallet sign --private-key $$CLAIM_SIGNER_PK $$DATAHASH); \
  		cast send $$IDENTITY \
    	"addClaim(uint256,uint256,address,bytes,bytes,string)" \
    	$$TOPIC $$SCHEME $(CLAIM_ISSUER) $$SIG $$DATA_HEX "$$URI" \
   		--private-key $$ADMIN_PK --rpc-url $(RPC); \
	  \
	  echo "➡️  3) Register user ↔ identity in IdentityRegistry..."; \
		PRE_REG=$$(cast call $(IR) "identity(address)(address)" $(USER) --rpc-url $(RPC)); \
		if [ "$$PRE_REG" = "0x0000000000000000000000000000000000000000" ]; then \
		cast send $(IR) "registerIdentity(address,address,uint16)" $(USER) $$IDENTITY $$COUNTRY --private-key $$ADMIN_PK --rpc-url $(RPC); \
		else \
		echo "    Already registered in IR, skipping: $$PRE_REG"; \
		fi; \
	  \
	  echo "➡️  4) Mint 1e18 tokens to user..."; \
	  cast send $(TOKEN) "mint(address,uint256)" $(USER) 1000000 --private-key $$ADMIN_PK --rpc-url $(RPC); \
	  \
	  echo "➡️  5) Verify results..."; \
	  BAL=$$(cast call $(TOKEN) "balanceOf(address)(uint256)" $(USER) --rpc-url $(RPC)); \
	  echo "    ✅ balanceOf(user)=$$BAL"; \
	  echo "    🎉 Completed"


# make register-and-mint \
# 	RPC=$SEPOLIA_RPC  \
# 	USER=0x27539C0f943a9f04da4e1F6C72CdA39C6af5e20b \
# 	IDFACTORY=0x3b7e5dfca49ccdb35400d8d095f75da53d09005e \
# 	IR=0x197Fe99FFa3F39aB97772DcdbFDa151F0dE352b5 \
# 	TOKEN=0x208c3343CFE1A19E9BbB6cf4E0fF09eB67186F2a \
# 	CLAIM_ISSUER=0x196F3F1626BCF76B04e8824bE8F4cA1218eFC42e \
# 	DATA='a1' \
# 	URI='a1' 





