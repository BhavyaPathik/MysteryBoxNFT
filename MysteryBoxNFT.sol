// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/*
  MysteryBoxNFT

  - No imports, no constructor.
  - Owner is set via state variable initializer (msg.sender at deployment).
  - Basic, explicit ERC-721 functionality (balanceOf, ownerOf, approve, transferFrom, safeTransferFrom stub).
  - Delayed reveal mechanism:
      * When minted, tokens point to an `unrevealedURI` (placeholder).
      * Owner later calls `reveal(string memory _baseURI)`:
          - sets baseURI
          - sets startingIndex derived from blockhash & block.timestamp
          - flips `revealed = true`
      * tokenURI uses startingIndex to produce a pseudo-random deterministic mapping
        from minted tokenId -> revealed metadata id (so off-chain metadata can be a
        sequential set of revealed assets).
  - Simple supply limit `maxSupply`.
  - Minting function `mint(uint256 quantity)` (payable pattern not included; you can add price logic).
  - Owner can set URIs and withdraw contract balance.
*/

contract MysteryBoxNFT {
    // ======== ERC-721 STORAGE ========
    string public name = "MysteryBox";
    string public symbol = "MBX";

    // token id -> owner
    mapping(uint256 => address) private _owners;
    // owner -> balance
    mapping(address => uint256) private _balances;
    // token id -> approved address
    mapping(uint256 => address) private _tokenApprovals;
    // owner -> operator -> approved
    mapping(address => mapping(address => bool)) private _operatorApprovals;

    // ======== MINT / SUPPLY ========
    uint256 public totalSupply = 0;
    uint256 public immutable maxSupply = 10000; // example limit; change if desired

    // ======== MYSTERY / REVEAL STATE ========
    // Placeholder URI returned before reveal
    string private unrevealedURI = "ipfs://Qm.../unrevealed.json"; // change via owner setter
    // Base URI for revealed metadata (e.g. ipfs://Qm.../metadata/)
    string private baseURI;
    bool public revealed = false;

    // startingIndex is used to rotate token ids when revealing so assignment is deterministic
    // but unpredictable before reveal.
    uint256 public startingIndex = 0;
    bool public startingIndexLocked = false;

    // Owner (set via state initializer — executed at deploy time; msg.sender = deployer)
    address public owner = msg.sender;

    // ======== EVENTS ========
    event Transfer(address indexed from, address indexed to, uint256 indexed tokenId);
    event Approval(address indexed owner_, address indexed approved, uint256 indexed tokenId);
    event ApprovalForAll(address indexed owner_, address indexed operator, bool approved);
    event Revealed(string baseURI, uint256 startingIndex);
    event UnrevealedURISet(string uri);
    event BaseURISet(string uri);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event Withdraw(address indexed to, uint256 amount);

    // ======== MODIFIERS ========
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier exists(uint256 tokenId) {
        require(_owners[tokenId] != address(0), "Token does not exist");
        _;
    }

    // ======== BASIC ERC-721 IMPLEMENTATION ========
    function balanceOf(address owner_) public view returns (uint256) {
        require(owner_ != address(0), "Zero address");
        return _balances[owner_];
    }

    function ownerOf(uint256 tokenId) public view exists(tokenId) returns (address) {
        return _owners[tokenId];
    }

    function _isApprovedOrOwner(address spender, uint256 tokenId) internal view exists(tokenId) returns (bool) {
        address tokenOwner = _owners[tokenId];
        return (spender == tokenOwner || getApproved(tokenId) == spender || isApprovedForAll(tokenOwner, spender));
    }

    function approve(address to, uint256 tokenId) public exists(tokenId) {
        address tokenOwner = _owners[tokenId];
        require(msg.sender == tokenOwner || isApprovedForAll(tokenOwner, msg.sender), "Not owner nor approved for all");
        _tokenApprovals[tokenId] = to;
        emit Approval(tokenOwner, to, tokenId);
    }

    function getApproved(uint256 tokenId) public view exists(tokenId) returns (address) {
        return _tokenApprovals[tokenId];
    }

    function setApprovalForAll(address operator, bool approved) public {
        _operatorApprovals[msg.sender][operator] = approved;
        emit ApprovalForAll(msg.sender, operator, approved);
    }

    function isApprovedForAll(address owner_, address operator) public view returns (bool) {
        return _operatorApprovals[owner_][operator];
    }

    function transferFrom(address from, address to, uint256 tokenId) public {
        require(_isApprovedOrOwner(msg.sender, tokenId), "Not authorized");
        require(_owners[tokenId] == from, "From not owner");
        require(to != address(0), "Invalid to");

        // clear approvals
        _tokenApprovals[tokenId] = address(0);

        // update balances & ownership
        _balances[from] -= 1;
        _balances[to] += 1;
        _owners[tokenId] = to;

        emit Transfer(from, to, tokenId);
    }

    // Very small safeTransferFrom stub: checks if `to` is contract with no ERC721Receiver handling.
    // For simplicity we do not implement checks for IERC721Receiver here.
    function safeTransferFrom(address from, address to, uint256 tokenId) public {
        transferFrom(from, to, tokenId);
        // NOTE: In production you should call onERC721Received on `to` if it's a contract and revert if not implemented.
    }

    // ======== MINTING ========
    // Mint `quantity` tokens to msg.sender; can be restricted/modified to enable sales.
    function mint(uint256 quantity) public {
        require(quantity > 0, "Quantity zero");
        require(totalSupply + quantity <= maxSupply, "Exceeds max supply");

        for (uint256 i = 0; i < quantity; i++) {
            uint256 newId = totalSupply + 1; // token IDs start at 1
            _owners[newId] = msg.sender;
            _balances[msg.sender] += 1;
            totalSupply += 1;
            emit Transfer(address(0), msg.sender, newId);
        }
    }

    // Owner mint to a target address (useful for giveaways). Accepts `to` and `quantity`.
    function ownerMint(address to, uint256 quantity) public onlyOwner {
        require(to != address(0), "Zero address");
        require(quantity > 0, "Quantity zero");
        require(totalSupply + quantity <= maxSupply, "Exceeds max supply");

        for (uint256 i = 0; i < quantity; i++) {
            uint256 newId = totalSupply + 1;
            _owners[newId] = to;
            _balances[to] += 1;
            totalSupply += 1;
            emit Transfer(address(0), to, newId);
        }
    }

    // ======== TOKEN URI / REVEAL LOGIC ========
    // Set the placeholder (unrevealed) URI. Owner-only.
    function setUnrevealedURI(string memory _unrevealedURI) public onlyOwner {
        unrevealedURI = _unrevealedURI;
        emit UnrevealedURISet(_unrevealedURI);
    }

    // Owner sets baseURI. Does not automatically reveal.
    function setBaseURI(string memory _baseURI) public onlyOwner {
        baseURI = _baseURI;
        emit BaseURISet(_baseURI);
    }

    // Reveal function: sets startingIndex using recent block data and flips revealed flag.
    // This is the "delayed content reveal" — before reveal, tokenURI returns unrevealedURI.
    function reveal(string memory _baseURI) public onlyOwner {
        require(!revealed, "Already revealed");
        // set baseURI
        baseURI = _baseURI;

        // compute a starting index pseudo-randomly but deterministically from on-chain state
        // Using a blockhash of a recent block and block.timestamp to increase unpredictability.
        // Note: miners could influence blockhash within limits — for high-value drops consider commit/reveal or VRF.
        uint256 entropy = uint256(keccak256(abi.encodePacked(blockhash(block.number - 1), block.timestamp, totalSupply, msg.sender)));
        startingIndex = entropy % maxSupply;
        if (startingIndex == 0) {
            // ensure non-zero rotation (optional)
            startingIndex = 1;
        }
        revealed = true;
        startingIndexLocked = true;

        emit Revealed(_baseURI, startingIndex);
    }

    // tokenURI: if not revealed return unrevealedURI; if revealed, return baseURI + shifted id
    function tokenURI(uint256 tokenId) public view exists(tokenId) returns (string memory) {
        if (!revealed) {
            return unrevealedURI;
        } else {
            // map tokenId -> revealedId using startingIndex rotation
            // token ids are 1..totalSupply
            // compute zero-based values for modular arithmetic:
            uint256 zeroBasedToken = tokenId - 1; // 0 .. maxSupply-1
            uint256 shifted = (zeroBasedToken + startingIndex) % maxSupply; // 0 .. maxSupply-1
            uint256 revealedId = shifted + 1; // back to 1..maxSupply

            // Build final URI: baseURI + revealedId (caller can store metadata like baseURI/1.json, baseURI/2.json, ...)
            return _strConcat(baseURI, _uint2str(revealedId));
        }
    }

    // ======== ADMIN / OWNER FUNCTIONS ========
    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "Zero address");
        address previous = owner;
        owner = newOwner;
        emit OwnershipTransferred(previous, newOwner);
    }

    // Withdraw ETH from contract
    function withdraw() public onlyOwner {
        uint256 bal = address(this).balance;
        require(bal > 0, "No balance");
        (bool ok, ) = owner.call{value: bal}("");
        require(ok, "Withdraw failed");
        emit Withdraw(owner, bal);
    }

    // Accept ETH in contract (if you want to use payable minting)
    receive() external payable {}
    fallback() external payable {}

    // ======== INTERNAL HELPERS ========
    // very small utility to concatenate two strings
    function _strConcat(string memory a, string memory b) internal pure returns (string memory) {
        return string(abi.encodePacked(a, b));
    }

    // convert uint to string
    function _uint2str(uint256 _i) internal pure returns (string memory str) {
        if (_i == 0) {
            return "0";
        }
        uint256 j = _i;
        uint256 len;
        while (j != 0) {
            len++;
            j /= 10;
        }
        bytes memory bstr = new bytes(len);
        uint256 k = len;
        j = _i;
        while (j != 0) {
            k = k - 1;
            uint8 temp = uint8(48 + j % 10);
            bstr[k] = bytes1(temp);
            j /= 10;
        }
        str = string(bstr);
    }

    // ======== READ-ONLY HELPERS ========
    // Return token ids owned by an address (gas-expensive if used on-chain; intended for off-chain calls)
    function tokensOfOwner(address owner_) public view returns (uint256[] memory) {
        uint256 count = _balances[owner_];
        uint256[] memory tokens = new uint256[](count);
        uint256 idx = 0;
        for (uint256 tid = 1; tid <= totalSupply; tid++) {
            if (_owners[tid] == owner_) {
                tokens[idx] = tid;
                idx++;
                if (idx == count) break;
            }
        }
        return tokens;
    }

    // ======== NOTES / WARNINGS ========
    // - This contract provides a straightforward "mystery box" experience:
    //     * Minters receive tokens that point to `unrevealedURI`.
    //     * Owner later calls reveal(baseURI) to set `baseURI` and `startingIndex`.
    //     * tokenURI returns baseURI + shiftedId so metadata assignment is shuffled by startingIndex.
    // - For true randomness use a verifiable randomness source (Chainlink VRF) or a commit/reveal scheme.
    // - For production, add ERC721Receiver checks on safeTransferFrom and consider
    //   gas optimizations, pausable, whitelist/mint price controls, events for mints, etc.
}
