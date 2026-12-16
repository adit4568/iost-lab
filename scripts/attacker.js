class Attacker {
    init() {}
    can_update(d) { return true }
    tryStealWithAuth(to, victim, amount) {
        blockchain.callWithAuth("token.iost", "transfer", ["iost", victim, to, amount, ""]);
        return "sent-auth"
    }
    tryStealNoAuth(to, victim, amount) {
        blockchain.call("token.iost", "transfer", ["iost", victim, to, amount, ""]);
        return "sent-plain"
    }
    loop() {
        let i = 0;
        while (true) { i = i + 1 }
        return i
    }
    deep(con, n) {
        if (n > 0) { blockchain.call(con, "deep", [con, n - 1]) }
        return n
    }
    bigalloc() {
        let s = "x";
        for (let i = 0; i < 26; i++) { s = s + s }
        return s.length
    }
    storeBig(size) {
        let s = "";
        for (let i = 0; i < size; i++) { s += "x" }
        storage.put("big", s);
        return s.length
    }
    rwdel() {
        storage.put("k", "v1");
        storage.del("k");
        const after = storage.get("k");
        return after
    }
    mapdel() {
        storage.mapPut("m", "a", "1");
        storage.mapDel("m", "a");
        return storage.mapGet("m", "a")
    }
}
module.exports = Attacker;
