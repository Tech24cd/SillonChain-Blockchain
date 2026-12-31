const { ethers } = require("hardhat");
async function main() {
  const c = await (await ethers.getContractFactory("SillonChain")).deploy();
  await c.waitForDeployment();
  console.log("Contrat :", await c.getAddress());
}
main().catch((e) => { console.error(e); process.exit(1); });
