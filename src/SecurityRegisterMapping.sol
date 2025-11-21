// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
// import {console} from "forge-std/console.sol";

contract SecurityRegisterMapping is Ownable {
    struct DepositCheckpoints {
        uint256 depositAmount;
        uint256 depositTime;
    }

    struct UserRegister {
        uint256 trustPoints;
        mapping(uint256 => DepositCheckpoints) depositCheckpoints;
        uint32 counter;
    }

    struct LevelParams {
        uint256 cooldownTime;
        uint256 maxDeposit;
        uint256 trustPointsThreshold;
    }

    uint256 public constant MAX_LEVEL = 10;
    uint256 public constant MAX_COOLDOWN = 10 days;

    uint256 public constant LVL1_DEFAULT_COOLDOWN = 2 days;
    uint256 public constant LVL1_DEFAULT_MAX_DEPOSIT = 1000 ether; // in USD
    uint256 public constant LVL1_DEFAULT_TRUST_POINTS_THRESHOLD = 0;
    uint256 public constant LVL2_DEFAULT_COOLDOWN = 1 days;
    uint256 public constant LVL2_DEFAULT_MAX_DEPOSIT = 5000 ether; // in USD
    uint256 public constant LVL2_DEFAULT_TRUST_POINTS_THRESHOLD = 100;
    uint256 public constant LVL3_DEFAULT_COOLDOWN = 12 hours;
    uint256 public constant LVL3_DEFAULT_MAX_DEPOSIT = 10000 ether; // in USD
    uint256 public constant LVL3_DEFAULT_TRUST_POINTS_THRESHOLD = 500;
    uint256 public constant DEFAULT_LEVELS = 3;

    mapping(address => UserRegister) userRegister;

    LevelParams[] levelParams;

    constructor() Ownable(msg.sender) {
        // Initialize level parameters via _setLevelParams
        uint256[] memory cooldownTimes = new uint256[](DEFAULT_LEVELS);
        uint256[] memory maxDeposits = new uint256[](DEFAULT_LEVELS);
        uint256[] memory trustPointsThresholds = new uint256[](DEFAULT_LEVELS);
        cooldownTimes[0] = LVL1_DEFAULT_COOLDOWN;
        cooldownTimes[1] = LVL2_DEFAULT_COOLDOWN;
        cooldownTimes[2] = LVL3_DEFAULT_COOLDOWN;
        maxDeposits[0] = LVL1_DEFAULT_MAX_DEPOSIT;
        maxDeposits[1] = LVL2_DEFAULT_MAX_DEPOSIT;
        maxDeposits[2] = LVL3_DEFAULT_MAX_DEPOSIT;
        trustPointsThresholds[0] = LVL1_DEFAULT_TRUST_POINTS_THRESHOLD;
        trustPointsThresholds[1] = LVL2_DEFAULT_TRUST_POINTS_THRESHOLD;
        trustPointsThresholds[2] = LVL3_DEFAULT_TRUST_POINTS_THRESHOLD;
        _setLevelParams(cooldownTimes, maxDeposits, trustPointsThresholds);
    }

    function _setLevelParams(
        uint256[] memory _cooldownTimes,
        uint256[] memory _maxDeposits,
        uint256[] memory _trustPointsThresholds
    ) private {
        LevelParams memory internalLevelParams;
        require(_cooldownTimes.length == _maxDeposits.length, "Arrays must be of equal length");
        for (uint256 i = 0; i < _cooldownTimes.length; i++) {
            uint256 previousCooldownTime = i == 0 ? MAX_COOLDOWN : _cooldownTimes[i - 1];
            require(_cooldownTimes[i] <= previousCooldownTime, "Cooldown times must be decreasing");
            uint256 previousMaxDeposit = i == 0 ? 0 : _maxDeposits[i - 1];
            require(_maxDeposits[i] >= previousMaxDeposit, "Max deposits must be increasing");
            uint256 previousTrustPointsThreshold = i == 0 ? 0 : _trustPointsThresholds[i - 1];
            require(
                _trustPointsThresholds[i] >= previousTrustPointsThreshold, "Trust points thresholds must be increasing"
            );
            internalLevelParams.cooldownTime = _cooldownTimes[i];
            internalLevelParams.maxDeposit = _maxDeposits[i];
            internalLevelParams.trustPointsThreshold = _trustPointsThresholds[i];
            levelParams.push(internalLevelParams);
        }
    }

    function registerDeposit(uint256 _amount) public {
        uint8 userLevel = getUserLevel(msg.sender);
        require(_amount < levelParams[userLevel].maxDeposit, "Deposit amount exceeds max deposit");
        DepositCheckpoints memory newCheckpoint =
            DepositCheckpoints({depositAmount: _amount, depositTime: block.timestamp});

        userRegister[msg.sender].depositCheckpoints[userRegister[msg.sender].counter] = newCheckpoint;
        userRegister[msg.sender].counter += 1;
    }

    function setLevelParams(
        uint256[] memory _cooldownTimes,
        uint256[] memory _maxDeposits,
        uint256[] memory _trustPointsThresholds
    ) public onlyOwner {
        _setLevelParams(_cooldownTimes, _maxDeposits, _trustPointsThresholds);
    }

    function increaseTrustPoints(address user, uint256 amount) public onlyOwner {
        // change to only keeper -> offchain action
        userRegister[user].trustPoints += amount;
    }

    function getUserLevel(address user) public view returns (uint8) {
        uint256 trustPoints = userRegister[user].trustPoints;
        for (uint8 i = 0; i < levelParams.length;) {
            if (trustPoints <= levelParams[i].trustPointsThreshold) {
                return i;
            }
            i++;
        }
        return uint8(levelParams.length);
    }

    function unregisterDeposit(uint256 _amount) public {
        mapping(uint256 => DepositCheckpoints) storage depositCheckpointsPtr =
            userRegister[msg.sender].depositCheckpoints;
        uint32 counter = userRegister[msg.sender].counter;
        require(_amount > 0, "Amount must be greater than 0");
        for (uint256 i = counter - 1; i >= 0; i--) {
            if (depositCheckpointsPtr[i].depositAmount >= _amount) {
                depositCheckpointsPtr[i].depositAmount -= _amount;
                if (depositCheckpointsPtr[i].depositAmount == 0) {
                    userRegister[msg.sender].counter--;
                    delete depositCheckpointsPtr[i];
                }
                _amount = 0;
                break;
            } else {
                _amount -= depositCheckpointsPtr[i].depositAmount;
                delete depositCheckpointsPtr[i];
                userRegister[msg.sender].counter--;
            }
        }
        require(_amount == 0, "Not enough funds to withdraw");
    }

    /**
     * @dev Used instead available liquidity
     * @param user User address
     */
    function getLiquidFunds(address user) public view returns (uint256) {
        uint256 totalDeposit = 0;
        uint8 userLevel = getUserLevel(user);
        uint32 counter = userRegister[user].counter;
        for (uint256 i = 0; i < counter; i++) {
            if (
                block.timestamp - userRegister[user].depositCheckpoints[i].depositTime
                    >= levelParams[userLevel].cooldownTime
            ) {
                totalDeposit += userRegister[user].depositCheckpoints[i].depositAmount;
            }
        }
        return totalDeposit;
    }

    function getUserDepositCheckpoints(address user) external view returns (DepositCheckpoints[] memory) {
        uint32 counter = userRegister[user].counter;
        DepositCheckpoints[] memory checkpoints = new DepositCheckpoints[](counter);
        for (uint256 i = 0; i < counter; i++) {
            checkpoints[i] = userRegister[user].depositCheckpoints[i];
        }
        return checkpoints;
    }
}
