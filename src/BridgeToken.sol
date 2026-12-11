
 // SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract BridgeToken is ERC20 {

    address public immutable relayer;

    uint256 public burnNonce;

    mapping(bytes32 => bool) public processedTransfers;

    event TokensBurned(
        address indexed user,
        uint256 amount,
        bytes32 indexed transferId
    );

    constructor(
        uint256 initialSupply,
        address _relayer
    ) ERC20("Sam Bridge Token", "SAM") {

        require(_relayer != address(0), "Invalid relayer");

        relayer = _relayer;

        _mint(msg.sender, initialSupply * 10**18);
    }

    function burn(uint256 amount) external {

        require(amount > 0, "Invalid amount");

        _burn(msg.sender, amount);

        burnNonce++;

        bytes32 transferId = keccak256(
            abi.encode(
                block.chainid,
                address(this),
                burnNonce
            )
        );

        emit TokensBurned(
            msg.sender,
            amount,
            transferId
        );
    }

    function mint(
        address user,
        uint256 amount,
        bytes32 transferId
    ) external {

        require(msg.sender == relayer, "Only relayer");

        require(amount > 0, "Invalid amount");

        require(
            !processedTransfers[transferId],
            "Already processed"
        );

        processedTransfers[transferId] = true;

        _mint(user, amount);
    }
}
