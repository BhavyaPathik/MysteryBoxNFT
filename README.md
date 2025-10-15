# MysteryBoxNFT

A lightweight, gas-efficient **ERC-721-style NFT** contract with a **delayed content reveal** mechanism — perfect for “mystery box” drops, blind mints, and randomized NFT collections.

---

## ✨ Overview

This contract lets users mint NFTs that all point to a **single hidden placeholder URI** until the project owner reveals the collection.  
Upon reveal, a **random starting index** is computed on-chain to shuffle metadata mapping, ensuring each token’s content is unpredictable before reveal.

No imports.  
No constructor.  
Just pure Solidity.

---

## ⚙️ Key Features

- **🪄 Delayed Reveal System:**  
  NFTs initially display a hidden URI until the owner calls `reveal()`.

- **🎲 Randomized Metadata Order:**  
  On reveal, the contract computes a `startIndex` using recent block data, rotating metadata IDs to ensure randomness.

- **⚡ Optimized for Gas Efficiency:**  
  - No external libraries or dependencies  
  - No events, approvals, or safe transfer checks  
  - Minimal storage and logic

- **👑 Owner Controls:**  
  - `reveal(string newBaseURI)` to trigger reveal  
  - `setHiddenURI(string newURI)` to update placeholder metadata  
  - `transferOwnership(address newOwner)` to transfer admin rights  

---

## 🧱 Contract Summary

| Variable | Description |
|-----------|--------------|
| `name` / `symbol` | NFT collection identifiers |
| `owner` | Current contract owner |
| `totalSupply` | Number of tokens minted |
| `MAX_SUPPLY` | Maximum number of NFTs (default: 10,000) |
| `revealed` | Boolean flag indicating if the collection has been revealed |
| `baseURI` | Base metadata URI after reveal |
| `hiddenURI` | Placeholder URI before reveal |
| `startIndex` | Random index used to shuffle metadata |

---

## 🔩 Functions

### 🎟️ Minting
```solidity
function mint(uint256 quantity) external;
