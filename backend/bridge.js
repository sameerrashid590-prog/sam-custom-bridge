
const { ethers } = require("ethers");
const path = require("path");
const fs = require("fs");

require("dotenv").config({
    path: path.join(__dirname, "../.env")
});

// Connect to both networks
const l1Provider = new ethers.JsonRpcProvider(
    process.env.L1_RPC_URL
);

const l2Provider = new ethers.JsonRpcProvider(
    process.env.L2_RPC_URL
);

// Backend wallet on both networks
const l1Wallet = new ethers.Wallet(
    process.env.RELAYER_PRIVATE_KEY,
    l1Provider
);

const l2Wallet = new ethers.Wallet(
    process.env.RELAYER_PRIVATE_KEY,
    l2Provider
);

// Required contract functions and events
const ABI = [
    "event TokensBurned(address indexed user, uint256 amount, bytes32 indexed transferId)",
    "function mint(address user, uint256 amount, bytes32 transferId)",
    "function processedTransfers(bytes32) view returns (bool)",
    "function relayer() view returns (address)"
];

// Connect deployed contracts
const l1 = new ethers.Contract(
    process.env.L1_CONTRACT_ADDRESS,
    ABI,
    l1Wallet
);

const l2 = new ethers.Contract(
    process.env.L2_CONTRACT_ADDRESS,
    ABI,
    l2Wallet
);

const CONFIRMATIONS = 5;
const BLOCK_RANGE = 10;

const stateFile = path.join(
    __dirname, "bridge-state.json"
);

let cursor;

const sleep = (ms) =>
    new Promise(resolve => setTimeout(resolve, ms));

// Read burn events and mint on destination
async function relay(source, destination, provider, key, label) {

    const latest = await provider.getBlockNumber();
    const safeBlock = latest - CONFIRMATIONS;

    const from = cursor[key];

    if (from > safeBlock) return false;

    const to = Math.min(
        from + BLOCK_RANGE - 1,
        safeBlock
    );

    const events = await source.queryFilter(
        source.filters.TokensBurned(),
        from,
        to
    );

    for (const event of events) {

        const { user, amount, transferId } = event.args;

        // Prevent processing the same burn twice
        if (await destination.processedTransfers(transferId)) {
            continue;
        }

        console.log(`\nBurn detected: ${label}`);
        console.log("User:", user);
        console.log("Amount:", ethers.formatEther(amount), "SAM");
        console.log("Transfer ID:", transferId);

        // Mint on the opposite blockchain
        const tx = await destination.mint(
            user,
            amount,
            transferId
        );

        console.log("Mint transaction:", tx.hash);

        await tx.wait();

        console.log("Transfer completed!");
    }

    // Remember the last processed block
    cursor[key] = to + 1;

    fs.writeFileSync(
        stateFile,
        JSON.stringify(cursor, null, 2)
    );

    return to < safeBlock;
}

async function main() {

    const network1 = await l1Provider.getNetwork();
    const network2 = await l2Provider.getNetwork();

    if (
        network1.chainId !== 11155111n ||
        network2.chainId !== 421614n
    ) {
        throw new Error("Incorrect network configuration");
    }

    if (
        (await l1.relayer()).toLowerCase() !==
        l1Wallet.address.toLowerCase() ||
        (await l2.relayer()).toLowerCase() !==
        l2Wallet.address.toLowerCase()
    ) {
        throw new Error("Incorrect relayer wallet");
    }

    const receipt1 = await l1Provider.getTransactionReceipt(
        process.env.L1_DEPLOY_TX
    );

    const receipt2 = await l2Provider.getTransactionReceipt(
        process.env.L2_DEPLOY_TX
    );

    cursor = fs.existsSync(stateFile)
        ? JSON.parse(fs.readFileSync(stateFile, "utf8"))
        : {
            l1: receipt1.blockNumber,
            l2: receipt2.blockNumber
        };

    console.log("SAM Custom Bridge Started");
    console.log("Relayer:", l1Wallet.address);
    console.log("Listening on Ethereum Sepolia");
    console.log("Listening on Arbitrum Sepolia");

    while (true) {

        let behind = false;

        try {
            behind = await relay(
                l1, l2, l1Provider, "l1", "L1 -> L2"
            );
        } catch (error) {
            console.error("L1 error:", error.shortMessage || error.message);
        }

        try {
            const more = await relay(
                l2, l1, l2Provider, "l2", "L2 -> L1"
            );

            behind = behind || more;
        } catch (error) {
            console.error("L2 error:", error.shortMessage || error.message);
        }

        await sleep(behind ? 500 : 5000);
    }
}

main().catch(console.error);
