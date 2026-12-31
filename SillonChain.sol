// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// Lots de semences paysannes : niveaux 0 Déclaré, 1 Certifié, 2 Patrimonial
contract SillonChain is ERC721, Ownable {
    uint256 public constant MAX_LOTS = 4;
    uint256 public constant COOLDOWN = 5 minutes;
    uint256 public constant LOCK = 10 minutes;

    struct Lot { string name; string variety; uint32 grams; uint8 level; string docHash; string uri;
        uint64 createdAt; uint64 lastTransferAt; uint256[3] parents; }
    struct Swap { uint256 offered; uint256 wanted; address maker; uint256 nOffered; uint256 nWanted; bool open; }
    struct Upgrade { address farmer; uint256[3] ids; uint256[3] n; bool open; }

    mapping(uint256 => Lot) private _lots;
    mapping(uint256 => address[]) private _history;
    mapping(address => bool) public member;
    mapping(address => bool) public lab;
    mapping(address => uint256) public lastAction;
    mapping(uint256 => Swap) public swaps;
    mapping(uint256 => Upgrade) private _upgrades;
    uint256 public nextId = 1;
    uint256 public nextSwap = 1;
    uint256 public nextUpgrade = 1;
    bool private _swapping;

    error NotMember(); error NotLab(); error Cooldown(uint256 until); error Locked(uint256 until);
    error Limit(); error BadRequest();
    event SwapProposed(uint256 id, uint256 offered, uint256 wanted);
    event UpgradeRequested(uint256 id, address farmer);
    event Upgraded(uint256 newId, uint256[3] parents);

    constructor() ERC721("SillonChain", "SILLON") Ownable(msg.sender) {}

    function setMember(address a, bool ok) external onlyOwner { member[a] = ok; }
    function setLab(address a, bool ok) external onlyOwner { lab[a] = ok; }

    function _act(address u) private {
        uint256 until = lastAction[u] + COOLDOWN;
        if (block.timestamp < until) revert Cooldown(until);
        lastAction[u] = block.timestamp;
    }
    function _unlocked(uint256 id) private view {
        uint256 until = _lots[id].lastTransferAt + LOCK;
        if (block.timestamp < until) revert Locked(until);
    }

    function declareLot(string calldata name_, string calldata variety, uint32 grams, string calldata docHash, string calldata uri) external {
        if (!member[msg.sender]) revert NotMember();
        if (grams == 0 || bytes(docHash).length == 0) revert BadRequest();
        _act(msg.sender);
        uint256[3] memory none;
        _create(msg.sender, Lot(name_, variety, grams, 0, docHash, uri, uint64(block.timestamp), uint64(block.timestamp), none));
    }
    function _create(address to, Lot memory l) private returns (uint256 id) {
        id = nextId++;
        _lots[id] = l;
        _mint(to, id);
    }

    /// Point de passage unique : les règles valent aussi pour transferFrom
    function _update(address to, uint256 id, address auth) internal override returns (address from) {
        from = super._update(to, id, auth);
        if (to == address(0)) return from;
        if (!member[to]) revert NotMember();
        if (!_swapping && balanceOf(to) > MAX_LOTS) revert Limit();
        if (from != address(0)) {
            if (from == to) revert BadRequest();
            _unlocked(id);
            _act(from);
            _history[id].push(from);
            _lots[id].lastTransferAt = uint64(block.timestamp);
        }
    }

    function proposeSwap(uint256 offered, uint256 wanted) external {
        if (ownerOf(offered) != msg.sender || ownerOf(wanted) == msg.sender || _lots[offered].level != _lots[wanted].level) revert BadRequest();
        swaps[nextSwap] = Swap(offered, wanted, msg.sender, _history[offered].length, _history[wanted].length, true);
        emit SwapProposed(nextSwap++, offered, wanted);
    }
    function cancelSwap(uint256 sid) external {
        if (swaps[sid].maker != msg.sender) revert BadRequest();
        swaps[sid].open = false;
    }
    function acceptSwap(uint256 sid) external {
        Swap memory s = swaps[sid];
        if (!s.open || ownerOf(s.wanted) != msg.sender || ownerOf(s.offered) != s.maker
            || _history[s.offered].length != s.nOffered || _history[s.wanted].length != s.nWanted) revert BadRequest();
        swaps[sid].open = false;
        _swapping = true;
        _transfer(s.maker, msg.sender, s.offered);
        _transfer(msg.sender, s.maker, s.wanted);
        _swapping = false;
    }

    /// 3 lots de même niveau et variété -> 1 lot du niveau supérieur, validé par un labo
    function requestUpgrade(uint256[3] calldata ids) external {
        uint256[3] memory n;
        for (uint256 i; i < 3; i++) {
            Lot storage l = _lots[ids[i]];
            if (ownerOf(ids[i]) != msg.sender || l.level > 1 || l.level != _lots[ids[0]].level
                || keccak256(bytes(l.variety)) != keccak256(bytes(_lots[ids[0]].variety))) revert BadRequest();
            _unlocked(ids[i]);
            n[i] = _history[ids[i]].length;
        }
        if (ids[0] == ids[1] || ids[0] == ids[2] || ids[1] == ids[2]) revert BadRequest();
        _act(msg.sender);
        _upgrades[nextUpgrade] = Upgrade(msg.sender, ids, n, true);
        emit UpgradeRequested(nextUpgrade++, msg.sender);
    }
    function approveUpgrade(uint256 uid, string calldata docHash, string calldata uri) external {
        if (!lab[msg.sender]) revert NotLab();
        Upgrade memory u = _upgrades[uid];
        if (!u.open || u.farmer == msg.sender || bytes(docHash).length == 0) revert BadRequest();
        _upgrades[uid].open = false;
        Lot memory l = _lots[u.ids[0]];
        uint32 grams;
        for (uint256 i; i < 3; i++) {
            if (ownerOf(u.ids[i]) != u.farmer || _history[u.ids[i]].length != u.n[i]) revert BadRequest();
            grams += _lots[u.ids[i]].grams;
            _burn(u.ids[i]);
        }
        l.level++; l.grams = grams; l.docHash = docHash; l.uri = uri; l.parents = u.ids;
        l.createdAt = l.lastTransferAt = uint64(block.timestamp);
        emit Upgraded(_create(u.farmer, l), u.ids);
    }

    function getLot(uint256 id) external view returns (Lot memory, address[] memory) { return (_lots[id], _history[id]); }
    function getUpgrade(uint256 id) external view returns (Upgrade memory) { return _upgrades[id]; }
    function tokenURI(uint256 id) public view override returns (string memory) {
        _requireOwned(id);
        return _lots[id].uri;
    }
}
