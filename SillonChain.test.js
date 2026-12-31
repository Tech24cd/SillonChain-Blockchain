const { expect } = require("chai");
const { ethers } = require("hardhat");
const { loadFixture, time } = require("@nomicfoundation/hardhat-network-helpers");

describe("SillonChain", () => {
  async function setup() {
    const [admin, a, b, lab, x] = await ethers.getSigners();
    const c = await (await ethers.getContractFactory("SillonChain")).deploy();
    for (const u of [a, b]) await c.setMember(u.address, true);
    await c.setLab(lab.address, true);
    const declare = (u, v = "Blé") => c.connect(u).declareLot("Lot", v, 100, "QmDoc", "ipfs://meta");
    const mint = async (u, v) => { await time.increase(301); await declare(u, v); };
    return { c, a, b, lab, x, declare, mint };
  }
  const wait = () => time.increase(601);

  it("réserve les droits d'administration, de déclaration et de labo", async () => {
    const { c, a, x, declare } = await loadFixture(setup);
    await expect(c.connect(x).setMember(x.address, true)).to.be.revertedWithCustomError(c, "OwnableUnauthorizedAccount");
    await expect(declare(x)).to.be.revertedWithCustomError(c, "NotMember");
    await expect(c.connect(a).approveUpgrade(1, "h", "u")).to.be.revertedWithCustomError(c, "NotLab");
  });
  it("enregistre les métadonnées", async () => {
    const { c, a, declare } = await loadFixture(setup);
    await declare(a);
    const [lot, owners] = await c.getLot(1);
    expect([lot.variety, lot.docHash, lot.level]).to.deep.equal(["Blé", "QmDoc", 0n]);
    expect(owners).to.have.length(0);
    expect(await c.tokenURI(1)).to.equal("ipfs://meta");
  });
  it("impose le cooldown", async () => {
    const { c, a, declare } = await loadFixture(setup);
    await declare(a);
    await expect(declare(a)).to.be.revertedWithCustomError(c, "Cooldown");
    await time.increase(300);
    await declare(a);
  });
  it("verrouille puis transfère, avec historique", async () => {
    const { c, a, b, x, declare } = await loadFixture(setup);
    await declare(a);
    const give = (to) => c.connect(a).transferFrom(a.address, to.address, 1);
    await expect(give(b)).to.be.revertedWithCustomError(c, "Locked");
    await wait();
    await expect(give(x)).to.be.revertedWithCustomError(c, "NotMember");
    await give(b);
    expect((await c.getLot(1))[1]).to.deep.equal([a.address]);
  });
  it("limite à 4 lots, mais permet un troc 4 contre 4", async () => {
    const { c, a, b, mint, declare } = await loadFixture(setup);
    for (let i = 0; i < 4; i++) { await mint(a); await mint(b); }
    await time.increase(301);
    await expect(declare(a)).to.be.revertedWithCustomError(c, "Limit");
    await wait();
    await c.connect(a).proposeSwap(1, 2);
    await c.connect(b).acceptSwap(1);
    expect(await c.ownerOf(1)).to.equal(b.address);
    expect(await c.ownerOf(2)).to.equal(a.address);
    await expect(c.connect(b).acceptSwap(1)).to.be.revertedWithCustomError(c, "BadRequest");
  });
  it("annule un troc", async () => {
    const { c, a, b, declare } = await loadFixture(setup);
    await declare(a); await declare(b);
    await c.connect(a).proposeSwap(1, 2);
    await expect(c.connect(b).cancelSwap(1)).to.be.revertedWithCustomError(c, "BadRequest");
    await c.connect(a).cancelSwap(1);
    await expect(c.connect(b).acceptSwap(1)).to.be.revertedWithCustomError(c, "BadRequest");
  });
  it("convertit 3 lots en 1 certifié", async () => {
    const { c, a, lab, mint } = await loadFixture(setup);
    for (let i = 0; i < 3; i++) await mint(a);
    await wait();
    await expect(c.connect(a).requestUpgrade([1, 1, 2])).to.be.revertedWithCustomError(c, "BadRequest");
    await c.connect(a).requestUpgrade([1, 2, 3]);
    await c.connect(lab).approveUpgrade(1, "QmCert", "ipfs://cert");
    const [lot] = await c.getLot(4);
    expect([lot.level, lot.grams]).to.deep.equal([1n, 300n]);
    expect(await c.balanceOf(a.address)).to.equal(1n);
  });
  it("refuse de mélanger les variétés", async () => {
    const { c, a, mint } = await loadFixture(setup);
    await mint(a); await mint(a); await mint(a, "Maïs");
    await wait();
    await expect(c.connect(a).requestUpgrade([1, 2, 3])).to.be.revertedWithCustomError(c, "BadRequest");
  });
});
