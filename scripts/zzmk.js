class MkProbe {
    init() {}
    can_update(d) { return true }

    fill(n) {
        let i = 0;
        for (i = 0; i < n; i++) {
            storage.mapPut("m", "k" + i, "v");
        }
        return "ok";
    }

    mk() {
        let a = storage.mapKeys("m");
        return "" + a.length;
    }

    gmkc() {
        let a = storage.globalMapKeys(blockchain.contractName(), "m");
        return "" + a.length;
    }

    gmkl() {
        return "" + storage.globalMapLen(blockchain.contractName(), "m");
    }

    loop(n) {
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + i; }
        return "" + s;
    }
}
module.exports = MkProbe;
