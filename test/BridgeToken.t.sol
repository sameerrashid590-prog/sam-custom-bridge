
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/BridgeToken.sol";

contract BridgeTokenTest is Test {

    BridgeToken public l1;
    BridgeToken public l2;

    address public alice = makeAddr("alice");
    address public relayer = makeAddr("relayer");

    uint256 public constant AMOUNT = 100 ether;

    event TokensBurned(
        address indexed user,
        uint256 amount,
        bytes32 indexed transferId
    );

    function setUp() public {

        vm.prank(alice);
        l1 = new BridgeToken(1000, relayer);

        l2 = new BridgeToken(0, relayer);
    }

    function testInitialSupply() public {

        assertEq(l1.balanceOf(alice), 1000 ether);
        assertEq(l1.totalSupply(), 1000 ether);
        assertEq(l2.totalSupply(), 0);
    }

    function testBurn() public {

        bytes32 transferId = keccak256(
            abi.encode(block.chainid, address(l1), uint256(1))
        );

        vm.expectEmit(true, true, false, true, address(l1));
        emit TokensBurned(alice, AMOUNT, transferId);

        vm.prank(alice);
        l1.burn(AMOUNT);

        assertEq(l1.balanceOf(alice), 900 ether);
        assertEq(l1.totalSupply(), 900 ether);
        assertEq(l1.burnNonce(), 1);
    }

    function testUnauthorizedMint() public {

        vm.expectRevert("Only relayer");

        vm.prank(alice);
        l2.mint(alice, AMOUNT, bytes32(uint256(1)));
    }

    function testDuplicateMint() public {

        bytes32 transferId = bytes32(uint256(1));

        vm.prank(relayer);
        l2.mint(alice, AMOUNT, transferId);

        vm.expectRevert("Already processed");

        vm.prank(relayer);
        l2.mint(alice, AMOUNT, transferId);

        assertEq(l2.balanceOf(alice), AMOUNT);
    }

    function testZeroBurn() public {

        vm.expectRevert("Invalid amount");

        vm.prank(alice);
        l1.burn(0);
    }

    function testZeroMint() public {

        vm.expectRevert("Invalid amount");

        vm.prank(relayer);
        l2.mint(alice, 0, bytes32(uint256(1)));
    }

    function testInsufficientBalance() public {

        vm.expectRevert();

        vm.prank(alice);
        l1.burn(2000 ether);
    }

    function testCrossChainRoundTrip() public {

        // L1 to L2

        vm.prank(alice);
        l1.burn(AMOUNT);

        bytes32 transferId1 = keccak256(
            abi.encode(
                block.chainid,
                address(l1),
                l1.burnNonce()
            )
        );

        vm.prank(relayer);
        l2.mint(alice, AMOUNT, transferId1);

        assertEq(l1.balanceOf(alice), 900 ether);
        assertEq(l2.balanceOf(alice), 100 ether);

        assertEq(
            l1.totalSupply() + l2.totalSupply(),
            1000 ether
        );

        // L2 to L1

        vm.prank(alice);
        l2.burn(AMOUNT);

        bytes32 transferId2 = keccak256(
            abi.encode(
                block.chainid,
                address(l2),
                l2.burnNonce()
            )
        );

        vm.prank(relayer);
        l1.mint(alice, AMOUNT, transferId2);

        assertEq(l1.balanceOf(alice), 1000 ether);
        assertEq(l2.balanceOf(alice), 0);

        assertEq(
            l1.totalSupply() + l2.totalSupply(),
            1000 ether
        );

        assertTrue(transferId1 != transferId2);
    }
}
