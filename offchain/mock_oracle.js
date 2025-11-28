require("dotenv").config();
const { ethers } = require("ethers");

async function main() {
  const rpcUrl = process.env.RPC_URL || "http://127.0.0.1:8545";
  const privateKey = process.env.PRIVATE_KEY;
  const contractAddress = process.env.CONTRACT_ADDRESS;

  if (!privateKey || !contractAddress) {
    console.error("Missing PRIVATE_KEY or CONTRACT_ADDRESS in .env");
    process.exit(1);
  }

  const provider = new ethers.JsonRpcProvider(rpcUrl);
  const wallet = new ethers.Wallet(privateKey, provider);

  const abi = [
    "event PaymentInitiated(uint256 indexed paymentId, address indexed sender, address indexed token, uint256 amount, bytes32 corridorId, bytes32 fiatCurrency, address payoutAgent, uint64 createdAt, uint64 expiresAt)",
    "function markCompleted(uint256 paymentId, string offchainRef) external",
  ];

  const contract = new ethers.Contract(contractAddress, abi, wallet);

  console.log("Mock oracle listening for PaymentInitiated events...");
  console.log("RPC_URL:", rpcUrl);
  console.log("Oracle address:", await wallet.getAddress());
  console.log("Contract address:", contractAddress);

  contract.on("PaymentInitiated", async (
    paymentId,
    sender,
    token,
    amount,
    corridorId,
    fiatCurrency,
    payoutAgent,
    createdAt,
    expiresAt
  ) => {
    console.log("--------------------------------------------------");
    console.log("New PaymentInitiated event:");
    console.log("paymentId:", paymentId.toString());
    console.log("sender:", sender);
    console.log("token:", token);
    console.log("amount:", amount.toString());
    console.log("corridorId:", ethers.decodeBytes32String(corridorId));
    console.log("fiatCurrency:", ethers.decodeBytes32String(fiatCurrency));
    console.log("payoutAgent:", payoutAgent);
    console.log("createdAt:", createdAt.toString());
    console.log("expiresAt:", expiresAt.toString());

    // Simulate off-chain payout (mock)
    console.log("Simulating off-chain fiat payout via mock API...");
    await new Promise((resolve) => setTimeout(resolve, 2000));
    const offchainRef = `MOCK-PAYOUT-${Date.now()}`;
    console.log("Off-chain payout simulated, ref:", offchainRef);

    // Call markCompleted on-chain
    try {
      const tx = await contract.markCompleted(paymentId, offchainRef);
      console.log("markCompleted tx sent:", tx.hash);
      await tx.wait();
      console.log("Payment completed on-chain for paymentId:", paymentId.toString());
    } catch (err) {
      console.error("Error calling markCompleted:", err);
    }
  });
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
