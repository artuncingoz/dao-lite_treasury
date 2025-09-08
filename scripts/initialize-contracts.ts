import {
  makeContractCall,
  AnchorMode,
  broadcastTransaction,
  TxBroadcastResultOk,
  TxBroadcastResultRejected,
} from "@stacks/transactions";
import { StacksTestnet, StacksMainnet } from "@stacks/network";
import { standardPrincipalCV, listCV, uintCV } from "@stacks/transactions";
import * as dotenv from "dotenv";

dotenv.config();

const NETWORK = process.env.NETWORK === "mainnet" ? new StacksMainnet() : new StacksTestnet();
const DEPLOYER = process.env.DEPLOYER_ADDRESS!; // ST... (no contract suffix)
const CONTRACT_NAME = "dao-lite";
const SENDER_KEY = process.env.DEPLOYER_KEY!;

async function main() {
  const owners = [DEPLOYER, process.env.OWNER1!, process.env.OWNER2!];
  const ownersCV = listCV(owners.map(standardPrincipalCV));

  const bootstrap = await makeContractCall({
    contractAddress: DEPLOYER,
    contractName: CONTRACT_NAME,
    functionName: "bootstrap",
    functionArgs: [ownersCV, uintCV(2), uintCV(1), uintCV(51), uintCV(10)],
    senderKey: SENDER_KEY,
    anchorMode: AnchorMode.Any,
    network: NETWORK,
    fee: 1000n,
  });
  let res = await broadcastTransaction(bootstrap, NETWORK);
  if ((res as TxBroadcastResultRejected).error) {
    console.error("bootstrap failed", res);
  } else {
    console.log("bootstrap tx:", (res as TxBroadcastResultOk).txid);
  }

  // Example: propose adding a member (confirm/execute with other owner keys)
  const newMember = process.env.INIT_MEMBER!;
  const propose = await makeContractCall({
    contractAddress: DEPLOYER,
    contractName: CONTRACT_NAME,
    functionName: "msig-propose-add-member",
    functionArgs: [standardPrincipalCV(newMember)],
    senderKey: SENDER_KEY,
    anchorMode: AnchorMode.Any,
    network: NETWORK,
    fee: 1000n,
  });
  res = await broadcastTransaction(propose, NETWORK);
  console.log("propose tx:", (res as TxBroadcastResultOk).txid);
}

main().catch((e) => { console.error(e); process.exit(1); });
