// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {DoubleEndedQueue} from "@openzeppelin/contracts/utils/structs/DoubleEndedQueue.sol";
// import {console} from "forge-std/console.sol";

contract SecurityRegisterOptimizedOz is Ownable {
    using DoubleEndedQueue for DoubleEndedQueue.Bytes32Deque;

    struct DepositCheckpoints {
        uint208 depositAmount;
        uint48 depositTime;
    }

    struct UserRegister {
        DoubleEndedQueue.Bytes32Deque depositCheckpoints;
        uint16 trustPoints;
    }

    struct LevelParams {
        uint208 maxDeposit;
        uint32 cooldownTime;
        uint16 trustPointsThreshold;
    }

    uint208 public constant LVL1_DEFAULT_MAX_DEPOSIT = 1000 ether; // in USD
    uint208 public constant LVL2_DEFAULT_MAX_DEPOSIT = 5000 ether; // in USD
    uint208 public constant LVL3_DEFAULT_MAX_DEPOSIT = 10000 ether; // in USD
    uint32 public constant MAX_COOLDOWN = 10 days;
    uint32 public constant LVL1_DEFAULT_COOLDOWN = 2 days;
    uint32 public constant LVL2_DEFAULT_COOLDOWN = 1 days;
    uint32 public constant LVL3_DEFAULT_COOLDOWN = 12 hours;
    uint16 public constant MAX_CHECKPOINTS = 10000;
    uint16 public constant LVL1_DEFAULT_TRUST_POINTS_THRESHOLD = 0;
    uint16 public constant LVL2_DEFAULT_TRUST_POINTS_THRESHOLD = 100;
    uint16 public constant LVL3_DEFAULT_TRUST_POINTS_THRESHOLD = 500;
    uint8 public constant MAX_LEVEL = 10;
    uint8 public constant DEFAULT_LEVELS = 3;

    mapping(address => UserRegister) userRegister;

    LevelParams[] levelParams;

    constructor() Ownable(msg.sender) {
        // Initialize level parameters via _setLevelParams
        uint32[] memory cooldownTimes = new uint32[](DEFAULT_LEVELS);
        uint208[] memory maxDeposits = new uint208[](DEFAULT_LEVELS);
        uint16[] memory trustPointsThresholds = new uint16[](DEFAULT_LEVELS);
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
        uint32[] memory _cooldownTimes,
        uint208[] memory _maxDeposits,
        uint16[] memory _trustPointsThresholds
    ) private {
        LevelParams memory internalLevelParams;
        require(_cooldownTimes.length == _maxDeposits.length, "Arrays must be of equal length");
        require(_cooldownTimes.length == _trustPointsThresholds.length, "Arrays must be of equal length");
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

    function registerDeposit(uint208 _amount) public {
        uint8 userLevel = getUserLevel(msg.sender);
        require(_amount < levelParams[userLevel].maxDeposit, "Deposit amount exceeds max deposit");
        require(userRegister[msg.sender].depositCheckpoints.length() + 1 < MAX_CHECKPOINTS, "Max checkpoints reached");
        userRegister[msg.sender].depositCheckpoints.pushBack(
            bytes32(abi.encodePacked(_amount, uint48(block.timestamp)))
        );
    }

    function setLevelParams(
        uint32[] memory _cooldownTimes,
        uint208[] memory _maxDeposits,
        uint16[] memory _trustPointsThresholds
    ) public onlyOwner {
        _setLevelParams(_cooldownTimes, _maxDeposits, _trustPointsThresholds);
    }

    function increaseTrustPoints(address user, uint16 amount) public onlyOwner {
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

    function unregisterDeposit(uint208 _amount) public {
        DoubleEndedQueue.Bytes32Deque storage depositCheckpointsPtr = userRegister[msg.sender].depositCheckpoints;
        require(_amount > 0, "Amount must be greater than 0");
        uint256 i = 0;
        while (depositCheckpointsPtr.length() > 0) {
            DepositCheckpoints memory depositCheckpoint =
                getDepositCheckpointFromBytes32(depositCheckpointsPtr.at(depositCheckpointsPtr.length() - 1));

            if (depositCheckpoint.depositAmount > _amount) {
                depositCheckpoint.depositAmount -= _amount;
                depositCheckpointsPtr.popBack();
                depositCheckpointsPtr.pushBack(
                    bytes32(abi.encodePacked(depositCheckpoint.depositAmount, depositCheckpoint.depositTime))
                );
                _amount = 0;
                depositCheckpoint = getDepositCheckpointFromBytes32(depositCheckpointsPtr.at(i));
                break;
            } else {
                _amount -= depositCheckpoint.depositAmount;
                depositCheckpointsPtr.popBack();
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
        uint256 userDepositCheckpointsLength = userRegister[user].depositCheckpoints.length();

        for (uint256 i = 0; i < userDepositCheckpointsLength; i++) {
            DepositCheckpoints memory _depositCheckpoint =
                getDepositCheckpointFromBytes32(userRegister[user].depositCheckpoints.at(i));
            if (block.timestamp - _depositCheckpoint.depositTime >= levelParams[userLevel].cooldownTime) {
                totalDeposit += _depositCheckpoint.depositAmount;
            }
        }
        return totalDeposit;
    }

    function getUserDepositCheckpoints(address user)
        external
        view
        returns (DepositCheckpoints[] memory _depositCheckpoints)
    {
        uint256 userDepositCheckpointsLength = userRegister[user].depositCheckpoints.length();
        _depositCheckpoints = new DepositCheckpoints[](userDepositCheckpointsLength);

        for (uint256 i = 0; i < userDepositCheckpointsLength; i++) {
            _depositCheckpoints[i] = getDepositCheckpointFromBytes32(userRegister[user].depositCheckpoints.at(i));
        }
    }

    function getDepositCheckpointFromBytes32(bytes32 _checkpoint)
        public
        pure
        returns (DepositCheckpoints memory _depositCheckpoints)
    {
        _depositCheckpoints.depositAmount = uint208(
            (uint256(_checkpoint) & 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF000000000000) >> 6 * 8
        );
        _depositCheckpoints.depositTime = uint48(uint256(_checkpoint) & 0xFFFFFFFFFFFF);
    }
}
