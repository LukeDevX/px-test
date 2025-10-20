// SPDX-License-Identifier: MIT
pragma solidity 0.8.17;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {IToken as KNSToken} from "../src/token/token/IToken.sol";

// import "../src/KNSToken.sol";

/**
 * @title Teller
 * @author Luke
 * @notice This contract enables a staged investment process using USDC and KNSToken.
 *         Investors can participate in subscription, locking, and redemption phases.
 * @dev Manages investment logic with role-based access control for multisig and signer.
 */
contract Teller is AccessControl, Ownable {
    /// @notice Mapping from token address to supported ERC20 token
    mapping(address => bool) public allowedTokens;

    /// @notice USDC token used for investment and redemption
    IERC20 public usdc;

    /// @notice Current stage of the contract
    /// @dev 0 = Presale, 1 = Subscription, 2 = Lockup, 3 = Redemption
    uint8 public stage;

    /// @notice NAV (Net Asset Value): The amount of USDC corresponding to each token (with 1e6 precision)
    uint256 public nav = 1_000_000;

    /// @notice Duration of the lockup period (fixed at 180 days)
    uint256 public constant LOCK_PERIOD = 180 days;

    /// @notice Role identifier for the signer
    bytes32 public constant SIGNER_ROLE = keccak256("SIGNER_ROLE");

    /// @notice Role identifier for the multisig
    bytes32 public constant MULTISIG_ROLE = keccak256("MULTISIG_ROLE");

    /// @notice Total number of NAV updates performed
    uint256 public navUpdateCount;

    /// @notice Total amount of USDC raised through investments
    uint256 public totalRaised;

    /// @notice Timestamp when lockup period began
    uint256 public lockStartTime;

    /// @notice Whitelisted addresses allowed to invest and redeem
    mapping(address => bool) public tellerWhitelist;

    /// @notice Tracks whether an address has made its first investment
    mapping(address => bool) public hasInvested;

    /// @notice Minimum first-time investment amount in USDC (6 decimals)
    uint256 public minInvest = 1 * 1e6;

    /// @notice Fixed address that receives withdrawals
    address public immutable withdrawalAddress;

    // ----------------------- Events -----------------------

    /// @notice Emitted when NAV is updated via setNav
    event NAVUpdated(uint256 oldNav, uint256 newNav);

    /// @notice Emitted when a user invests USDC and receives KNSToken
    event Invest(address indexed sender, address token, uint256 usdcAmount, uint256 tokenAmount);

    /// @notice Emitted when a user redeems KNSToken for USDC (with NAV gain)
    event Redeem(address indexed sender, address token, uint256 tokenAmount, uint256 usdcAmount);

    /// @notice Emitted when the contract stage changes
    event StageUpdated(uint8 fromStage, uint8 toStage);

    /// @notice Emitted when USDC is withdrawn from contract
    event WithdrawUSDC(address to, uint256 amount);

    /// @notice Emitted when KNSToken is withdrawn from contract
    event WithdrawKNS(address to, address token, uint256 amount);

    /// @notice Emitted when signer performs emergency NAV update
    event EmergencyNAVUpdated(uint256 oldNav, uint256 newNav, address triggeredBy);

    /// @notice Emitted when allowed token status is updated
    event AllowedTokenUpdated(address indexed token, bool oldStatus, bool newStatus);

    /// @notice Emitted when the whitelist status of a user is updated
    event TellerWhitelistUpdated(address indexed user, bool oldStatus, bool newStatus);

    /// @notice Emitted when the minimum first-time investment amount is updated
    event MinInvestUpdated(uint256 oldMinInvest, uint256 newMinInvest);

    // ----------------------- Errors -----------------------

    /// @dev Thrown when a zero address is provided
    error ZeroAddress();

    /// @dev Thrown when a non-authorized user calls a restricted function
    error Unauthorized();

    /// @dev Thrown when function is called in an invalid stage
    error InvalidStage();

    /// @dev Thrown when NAV input is invalid (zero or unchanged)
    error InvalidNav();

    /// @dev Thrown when caller is not in the whitelist
    error NotInWhitelist();

    /// @dev Thrown when amount is zero
    error InvalidAmount();

    /// @dev Thrown when token transfer fails
    error TransferFailed();

    /// @dev Thrown when lock-up period hasn't ended yet
    error LockPeriodNotOver();

    /// @dev Thrown when contract has insufficient balance
    error InsufficientBalance();

    /// @dev /// @dev Thrown when a token is not whitelisted for investment
    error TokenNotAllowed();

    // ----------------------- Constructor -----------------------

    /**
     * @notice Initializes the Teller contract with key roles and token addresses.
     * @param initialOwner The initial contract owner
     * @param _knsAddress1 Address of KNSToken1 contract
     * @param _knsAddress2 Address of KNSToken2 contract
     * @param _usdcAddress Address of USDC token contract
     * @param _signer Address with permission to manage whitelist and emergency NAV
     * @param _multisig Address allowed to perform stage transitions and fund withdrawal
     * @param _devAddress Address with permission to manage whitelist and emergency NAV
     * @param _withdrawalAddress Fixed address that receives all withdrawals
     */
    constructor(
        address initialOwner,
        address _knsAddress1,
        address _knsAddress2,
        address _usdcAddress,
        address _signer,
        address _multisig,
        address _devAddress,
        address _withdrawalAddress
    ) {
        if (_knsAddress1 == address(0)) revert ZeroAddress();
        if (_knsAddress2 == address(0)) revert ZeroAddress();
        if (_usdcAddress == address(0)) revert ZeroAddress();
        if (_signer == address(0)) revert ZeroAddress();
        if (_multisig == address(0)) revert ZeroAddress();
        if (_devAddress == address(0)) revert ZeroAddress();
        if (_withdrawalAddress == address(0)) revert ZeroAddress();

        allowedTokens[_knsAddress1] = true;
        allowedTokens[_knsAddress2] = true;
        usdc = IERC20(_usdcAddress);
        stage = 0;
        withdrawalAddress = _withdrawalAddress;

        _grantRole(DEFAULT_ADMIN_ROLE, initialOwner);
        _grantRole(SIGNER_ROLE, _signer);
        _grantRole(SIGNER_ROLE, _devAddress);
        _grantRole(MULTISIG_ROLE, _multisig);
    }

    // ----------------------- Modifiers -----------------------

    /// @dev Restricts function to only be called by multisig
    modifier onlyMultisig() {
        if (!hasRole(MULTISIG_ROLE, msg.sender)) revert Unauthorized();
        _;
    }

    /// @dev Restricts function to only be called by signer
    modifier onlySigner() {
        if (!hasRole(SIGNER_ROLE, msg.sender)) revert Unauthorized();
        _;
    }

    /// @dev Restricts function to only be called by whitelisted users
    modifier onlyTellerWhitelisted() {
        if (!tellerWhitelist[msg.sender]) revert NotInWhitelist();
        _;
    }

    /**
     * @notice Set the current stage of the contract
     * @dev Only callable by a signer. Valid stages are:
     *      0 = Presale, 1 = Subscription, 2 = Lockup, 3 = Redemption
     * @param _stage New stage to set (must be between 0 and 3)
     */
    function setStage(uint8 _stage) external onlySigner {
        if (_stage > 3) revert InvalidStage();

        uint8 oldStage = stage;
        stage = _stage;
        emit StageUpdated(oldStage, stage);
    }

    /**
     * @notice Disables a token from being used for investment
     * @dev Only callable by an address with the SIGNER_ROLE
     * @param token The address of the token to be disabled
     */
    function removeAllowedToken(address token) external onlySigner {
        if (token == address(0)) revert ZeroAddress();
        require(allowedTokens[token], "Token not currently allowed");
        bool oldStatus = allowedTokens[token];
        allowedTokens[token] = false;
        emit AllowedTokenUpdated(token, oldStatus, allowedTokens[token]);
    }

    /**
     * @notice Enables a token to be used for investment
     * @dev Only callable by an address with the SIGNER_ROLE
     * @param token The address of the token to be enabled
     */
    function addAllowedToken(address token) external onlySigner {
        if (token == address(0)) revert ZeroAddress();
        require(!allowedTokens[token], "Token already allowed");
        bool oldStatus = allowedTokens[token];
        allowedTokens[token] = true;
        emit AllowedTokenUpdated(token, oldStatus, allowedTokens[token]);
    }

    /**
     * @notice Adds an address to the whitelist
     * @param user Address to whitelist
     */
    function addToTellerWhitelisted(address user) external onlySigner {
        bool oldStatus = tellerWhitelist[user];
        tellerWhitelist[user] = true;
        emit TellerWhitelistUpdated(user, oldStatus, tellerWhitelist[user]);
    }

    /**
     * @notice Removes an address from the whitelist
     * @param user Address to remove
     */
    function removeFromTellerWhitelisted(address user) external onlySigner {
        bool oldStatus = tellerWhitelist[user];
        tellerWhitelist[user] = false;
        emit TellerWhitelistUpdated(user, oldStatus, tellerWhitelist[user]);
    }

    /**
     * @notice Updates the NAV value
     * @param _nav The new NAV value
     */
    function setNav(uint256 _nav) external onlyMultisig {
        if (_nav == 0 || _nav == nav) revert InvalidNav();

        uint256 oldNav = nav;
        nav = _nav;
        navUpdateCount++;

        emit NAVUpdated(oldNav, _nav);
    }

    /**
     * @notice Emergency NAV update by signer
     * @param _nav The new NAV value
     */
    function emergencySetNav(uint256 _nav) external onlySigner {
        if (_nav == 0 || _nav == nav) revert InvalidNav();

        uint256 oldNav = nav;
        nav = _nav;
        navUpdateCount++;

        emit EmergencyNAVUpdated(oldNav, _nav, msg.sender);
    }

    /**
     * @notice Sets the minimum first-time investment amount (in USDC, with 6 decimals)
     * @dev Only callable by a signer. This minimum applies only to the first investment
     *      a user makes. Later investments can be of any size (must still be integer USDC).
     * @param _minInvest The minimum USDC amount required for the first investment (1e6 precision)
     */
    function setMinInvest(uint256 _minInvest) external onlySigner {
        if (_minInvest == 0) revert InvalidAmount();

        uint256 oldMinInvest = minInvest;
        minInvest = _minInvest;

        emit MinInvestUpdated(oldMinInvest, minInvest);
    }

    // ----------------------- Stage Transitions -----------------------

    /**
     * @notice Advances contract to Subscription phase (1)
     */
    function startSubscriptionPhase() external onlyMultisig {
        if (stage != 0) revert InvalidStage();
        stage = 1;

        emit StageUpdated(0, stage);
    }

    /**
     * @notice Advances contract to Lockup phase (2)
     * @dev Records the start time for lockup
     */
    function startLockupPhase() external onlyMultisig {
        if (stage != 1) revert InvalidStage();
        stage = 2;
        lockStartTime = block.timestamp;

        emit StageUpdated(1, stage);
    }

    /**
     * @notice Advances contract to Redemption phase (3)
     * @dev Can only be called after lock period ends
     */
    function startRedemptionPhase() external onlyMultisig {
        if (stage != 2) revert InvalidStage();
        if (block.timestamp < lockStartTime + LOCK_PERIOD) revert LockPeriodNotOver();

        stage = 3;
        emit StageUpdated(2, stage);
    }

    // ----------------------- User Functions -----------------------
    /**
     * @notice Allows whitelisted users to invest USDC and receive KNSTokens
     * @param token The address of the KNSToken to mint
     * @param usdcAmount The amount of USDC the user wants to invest
     * @dev Only callable during stage 1. Requires token to be in allowedTokens.
     *      Transfers USDC from user to contract and mints equivalent KNSTokens to user.
     *      usdcAmount must be an integer number of USDC (i.e., multiple of 1e6).
     *      First investment must be >= minInvest; later investments have no min limit.
     */
    function invest(address token, uint256 usdcAmount) external onlyTellerWhitelisted {
        if (usdcAmount == 0 || usdcAmount % 1e6 != 0) revert InvalidAmount();
        if (stage != 1) revert InvalidStage();
        if (!allowedTokens[token]) revert TokenNotAllowed();
        if (!hasInvested[msg.sender] && usdcAmount < minInvest) revert InvalidAmount();
        if (!usdc.transferFrom(msg.sender, address(this), usdcAmount)) revert TransferFailed();
        if (!hasInvested[msg.sender]) hasInvested[msg.sender] = true;

        totalRaised += usdcAmount;
        uint256 tokenAmount = Math.mulDiv(usdcAmount, 1e6, nav);

        if (KNSToken(token).balanceOf(address(this)) < tokenAmount) revert InsufficientBalance();

        KNSToken(token).transfer(msg.sender, tokenAmount);

        emit Invest(msg.sender, token, usdcAmount, tokenAmount);
    }

    /**
     * @notice Allows the signer to invest on behalf of a user (directly transfers KNSTokens to the user)
     * @dev Only callable by an address with the SIGNER_ROLE.
     *      Transfers the specified amount of KNSTokens from the contract to the user
     *      and updates the total raised amount in USDC equivalent based on the current NAV.
     * @param user The address of the user receiving the investment
     * @param token The address of the KNSToken contract
     * @param tokenAmount The amount of KNSTokens to transfer to the user
     */
    function signerInvestToUser(address user, address token, uint256 tokenAmount) external onlySigner {
        if (user == address(0)) revert ZeroAddress();
        if (!allowedTokens[token]) revert TokenNotAllowed();
        if (!tellerWhitelist[user]) revert NotInWhitelist();
        if (stage != 1) revert InvalidStage();
        if (KNSToken(token).balanceOf(address(this)) < tokenAmount) revert InsufficientBalance();

        // Calculate equivalent USDC amount based on NAV
        uint256 usdcAmount = Math.mulDiv(tokenAmount, nav, 1e6);

        // Transfer KNSTokens from contract to user
        KNSToken(token).transfer(user, tokenAmount);

        totalRaised += usdcAmount;
        hasInvested[user] = true;

        emit Invest(user, token, 0, tokenAmount);
    }

    /**
     * @notice Allows whitelisted users to redeem KNSToken for USDC (plus NAV)
     * @param token The address of the KNSToken to burn
     * @param tokenAmount The amount of KNSToken the user wants to burn
     * @dev Only callable during stage 3. Requires token to be in allowedTokens.
     *      Burns user's KNSToken and sends corresponding USDC (including NAV gain).
     */
    function redeem(address token, uint256 tokenAmount) external onlyTellerWhitelisted {
        if (tokenAmount == 0) revert InvalidAmount();
        if (stage != 3) revert InvalidStage();
        if (!allowedTokens[token]) revert TokenNotAllowed();
        if (IERC20(token).balanceOf(msg.sender) < tokenAmount) revert InsufficientBalance();

        // KNSToken(token).burnFrom(msg.sender, tokenAmount);

        uint256 usdcAmount = Math.mulDiv(tokenAmount, nav, 1e6);

        if (!usdc.transfer(msg.sender, usdcAmount)) revert TransferFailed();

        emit Redeem(msg.sender, token, tokenAmount, usdcAmount);
    }

    /**
     * @notice Allows the signer to redeem KNSTokens on behalf of a user (burns user's tokens directly)
     * @dev Only callable by an address with the SIGNER_ROLE.
     *      Burns the specified amount of KNSTokens from the user's balance
     * @param user The address of the user whose tokens will be redeemed
     * @param token The address of the KNSToken contract
     * @param tokenAmount The amount of KNSTokens to burn
     */
    function signerRedeemToUser(address user, address token, uint256 tokenAmount) external onlySigner {
        if (user == address(0)) revert ZeroAddress();
        if (!allowedTokens[token]) revert TokenNotAllowed();
        if (!tellerWhitelist[user]) revert NotInWhitelist();
        if (stage != 3) revert InvalidStage();
        if (tokenAmount == 0) revert InvalidAmount();
        if (IERC20(token).balanceOf(user) < tokenAmount) revert InsufficientBalance();

        // Burn user's KNSTokens
        // KNSToken(token).burnFrom(user, tokenAmount);

        emit Redeem(user, token, tokenAmount, 0);
    }

    // ----------------------- Withdrawals -----------------------

    /**
     * @notice Withdraws USDC to the fixed withdrawal address
     * @param amount Amount of USDC to withdraw
     */
    function withdrawUSDC(uint256 amount) external onlyMultisig {
        if (amount > usdc.balanceOf(address(this))) revert InsufficientBalance();

        usdc.transfer(withdrawalAddress, amount);
        emit WithdrawUSDC(withdrawalAddress, amount);
    }

    /**
     * @notice Withdraws KNSToken to the fixed withdrawal address
     * @param amount Amount of KNSToken to withdraw
     */
    function withdrawKNS(address token, uint256 amount) external onlyMultisig {
        if (amount > KNSToken(token).balanceOf(address(this))) revert InsufficientBalance();

        KNSToken(token).transfer(withdrawalAddress, amount);
        emit WithdrawKNS(withdrawalAddress, token, amount);
    }

    /**
     * @notice Checks if a given token is allowed for investment and redemption
     * @param token Address of the ERC20 token
     * @return True if the token is allowed, false otherwise
     */
    function isTokenAllowed(address token) external view returns (bool) {
        return allowedTokens[token];
    }
}
