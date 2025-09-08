import { readFileSync } from "node:fs";
import {
  makeContractDeploy,
  broadcastTransaction,
  AnchorMode,
  TxBroadcastResultOk,
  TxBroadcastResultRejected,
} from "@stacks/transactions";
import { StacksTestnet } from "@stacks/network";
import * as dotenv from "dotenv";

dotenv.config();

const NETWORK = new StacksTestnet();
const CONTRACT_NAME = "dao-lite";
const CODE = readFileSync("contracts/dao-lite.clar").toString();

async function main() {
  const privateKey = process.env.DEPLOYER_KEY as string;
  if (!privateKey) throw new Error("Missing DEPLOYER_KEY in .env");

  const tx = await makeContractDeploy({
    contractName: CONTRACT_NAME,
    codeBody: CODE,
    senderKey: privateKey,
    network: NETWORK,
    fee: 1000n,
    anchorMode: AnchorMode.Any,
  });

  const res = await broadcastTransaction(tx, NETWORK);
  if ((res as TxBroadcastResultRejected).error) {
    console.error(res);
    process.exit(1);
  }
  console.log("Deployed:", (res as TxBroadcastResultOk).txid);
}

main().catch((e) => { console.error(e); process.exit(1); });
